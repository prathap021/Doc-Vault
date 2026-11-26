package com.example.doc_viewer_app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "com.docvault/default_handler"
    }

    private var methodChannel: MethodChannel? = null
    private val ioExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    /**
     * Dart signals it is listening by calling getInitialDocumentPath. Until
     * then, invoking onDocumentOpened would be dropped, so documents wait here.
     */
    private var dartReady = false
    private var pendingCopies = 0
    private var pendingDocumentPath: String? = null
    private var pendingInitialResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (DefaultProbeProvider.isProbeIntent(this, intent)) {
            // Launched by the "Open with" sheet for a default-app probe. When
            // another Doc Vault screen sits underneath, return to it.
            if (!isTaskRoot) finish()
            return
        }
        handleViewIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        // A probe coming back means the user picked Doc Vault in the sheet.
        // Dart re-reads default status on resume, so there is nothing to open.
        if (DefaultProbeProvider.isProbeIntent(this, intent)) return
        handleViewIntent(intent)
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        methodChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialDocumentPath" -> {
                    dartReady = true
                    if (pendingCopies > 0) {
                        // Still copying a large file: answer when it lands.
                        pendingInitialResult?.success(null)
                        pendingInitialResult = result
                    } else {
                        result.success(takePendingPath())
                    }
                }
                "openDefaultAppSettings" -> result.success(openDefaultViewerSettings())
                "queryDefaultApps" -> {
                    val mimeTypes = call.argument<List<String>>("mimeTypes").orEmpty()
                    result.success(mimeTypes.associateWith { describeDefault(it) })
                }
                "setAsDefault" -> {
                    val mimeTypes = call.argument<List<String>>("mimeTypes").orEmpty()
                    result.success(setAsDefault(mimeTypes))
                }
                else -> result.notImplemented()
            }
        }
    }

    // Incoming documents

    private fun handleViewIntent(intent: Intent?) {
        if (intent == null || intent.action != Intent.ACTION_VIEW) return
        val uri = intent.data ?: return
        pendingCopies++
        // Copy off the main thread: large documents would otherwise freeze the
        // UI (and risk an ANR) while streaming from the content provider.
        ioExecutor.execute {
            val localPath = copyUriToCache(uri)
            runOnUiThread { onDocumentReady(localPath) }
        }
    }

    private fun onDocumentReady(localPath: String?) {
        pendingCopies--
        if (localPath != null) {
            if (dartReady && pendingInitialResult == null) {
                methodChannel?.invokeMethod("onDocumentOpened", localPath)
            } else {
                pendingDocumentPath = localPath
            }
        }
        if (pendingCopies == 0) {
            pendingInitialResult?.let {
                pendingInitialResult = null
                it.success(takePendingPath())
            }
        }
    }

    private fun takePendingPath(): String? {
        val path = pendingDocumentPath
        pendingDocumentPath = null
        return path
    }

    private fun copyUriToCache(uri: Uri): String? {
        if (uri.scheme == "file") {
            return uri.path
        }
        return try {
            val fileName = resolveFileName(uri)
            // One folder per document keeps the original file name, which
            // Dart shows as the document title.
            val incomingDir = File(
                File(cacheDir, "incoming_docs"),
                System.nanoTime().toString(36),
            ).apply { mkdirs() }
            val targetFile = File(incomingDir, fileName)
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(targetFile).use { output ->
                    input.copyTo(output)
                }
            } ?: return null
            targetFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun resolveFileName(uri: Uri): String {
        var name: String? = null
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) {
                            name = cursor.getString(idx)
                        }
                    }
                }
        } catch (_: Exception) {
            // Some providers reject queries; fall back to the MIME type below.
        }
        if (!name.isNullOrBlank()) {
            return File(name!!).name
        }
        val mime = contentResolver.getType(uri)
        val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)
        return if (!ext.isNullOrBlank()) "document.$ext" else "document"
    }

    // Default-app status & setup

    private fun probeIntent(mimeType: String): Intent =
        Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(DefaultProbeProvider.uriFor(this@MainActivity, mimeType), mimeType)
            addCategory(Intent.CATEGORY_DEFAULT)
        }

    /**
     * resolveActivity returns the preferred handler, or the system chooser
     * when there is none. Comparing against the real handler list tells the
     * two apart without hard-coding chooser package names, which vary by
     * Android version and vendor.
     */
    @Suppress("DEPRECATION")
    private fun describeDefault(mimeType: String): Map<String, Any?> {
        val pm = packageManager
        val intent = probeIntent(mimeType)
        val resolved = pm.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY)
            ?: return mapOf("status" to "none")
        val handlers = pm.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
        val target = resolved.activityInfo
        val isRealHandler = handlers.any {
            it.activityInfo.packageName == target.packageName && it.activityInfo.name == target.name
        }
        return when {
            !isRealHandler -> mapOf("status" to "none")
            target.packageName == packageName -> mapOf("status" to "self")
            else -> mapOf(
                "status" to "other",
                "appName" to resolved.loadLabel(pm).toString(),
                "packageName" to target.packageName,
            )
        }
    }

    /**
     * Handles the first type in [mimeTypes] that Doc Vault does not open yet.
     * Android needs one explicit confirmation per type, so Dart calls this
     * again after the app resumes to continue with the next one.
     */
    private fun setAsDefault(mimeTypes: List<String>): String {
        val target = mimeTypes.firstOrNull { describeDefault(it)["status"] != "self" }
            ?: return "alreadyDefault"
        val info = describeDefault(target)
        if (info["status"] == "other") {
            // A preferred app wins over the sheet, so the user must clear it
            // first: App info > Open by default > Clear defaults.
            val pkg = info["packageName"] as String
            val settings = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", pkg, null),
            )
            return if (launch(settings)) "otherAppSettingsOpened" else "manual"
        }
        // CLEAR_TOP + SINGLE_TOP: when the user picks Doc Vault, route the
        // probe back to this activity instead of stacking a second instance.
        val sheet = probeIntent(target).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP,
        )
        return if (launch(sheet)) "chooserShown" else "manual"
    }

    private fun launch(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }

    private fun openDefaultViewerSettings(): Boolean {
        val primary = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
        }
        if (launch(primary.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))) return true
        val fallback = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", packageName, null),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return launch(fallback)
    }
}
