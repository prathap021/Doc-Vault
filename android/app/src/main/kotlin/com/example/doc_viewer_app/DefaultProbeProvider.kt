package com.example.doc_viewer_app

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileNotFoundException

/**
 * Serves a tiny sample document per MIME type.
 *
 * Android gives apps no API to become the default handler for a file type.
 * The supported path is the system "Open with" sheet, which offers "Always"
 * only for a real document intent. Doc Vault fires ACTION_VIEW at one of these
 * sample URIs so the sheet appears; when the user picks Doc Vault + Always,
 * that choice becomes the default for the MIME type.
 *
 * URIs look like content://<pkg>.defaultprobe/<url-encoded mime>/<name>.
 */
class DefaultProbeProvider : ContentProvider() {
    companion object {
        private const val AUTHORITY_SUFFIX = ".defaultprobe"
        private const val SAMPLE_BASENAME = "Doc Vault sample"

        fun authority(context: Context): String = context.packageName + AUTHORITY_SUFFIX

        fun uriFor(context: Context, mimeType: String): Uri {
            val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mimeType) ?: "bin"
            return Uri.Builder()
                .scheme("content")
                .authority(authority(context))
                .appendPath(mimeType)
                .appendPath("$SAMPLE_BASENAME.$ext")
                .build()
        }

        /** True when [intent] is our own probe coming back from the system sheet. */
        fun isProbeIntent(context: Context, intent: Intent?): Boolean =
            intent?.action == Intent.ACTION_VIEW && intent.data?.authority == authority(context)

        private fun mimeTypeOf(uri: Uri): String? = uri.pathSegments.firstOrNull()

        /** Small but valid content so another app picked by mistake shows something sane. */
        private fun sampleBytes(mimeType: String?): ByteArray = when (mimeType) {
            "application/pdf" -> minimalPdf()
            "text/plain" -> "Doc Vault\n".toByteArray()
            "text/csv" -> "Doc Vault\n".toByteArray()
            else -> ByteArray(0)
        }

        private fun minimalPdf(): ByteArray {
            val content = "BT /F1 24 Tf 72 720 Td (Doc Vault) Tj ET"
            val objects = listOf(
                "<< /Type /Catalog /Pages 2 0 R >>",
                "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
                "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] " +
                    "/Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
                "<< /Length ${content.length} >>\nstream\n$content\nendstream",
                "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
            )
            val sb = StringBuilder("%PDF-1.4\n")
            val offsets = mutableListOf<Int>()
            objects.forEachIndexed { i, body ->
                offsets.add(sb.length)
                sb.append("${i + 1} 0 obj\n$body\nendobj\n")
            }
            val xrefOffset = sb.length
            sb.append("xref\n0 ${objects.size + 1}\n0000000000 65535 f \n")
            offsets.forEach { sb.append(String.format("%010d 00000 n \n", it)) }
            sb.append("trailer\n<< /Size ${objects.size + 1} /Root 1 0 R >>\n")
            sb.append("startxref\n$xrefOffset\n%%EOF\n")
            return sb.toString().toByteArray(Charsets.US_ASCII)
        }
    }

    override fun onCreate(): Boolean = true

    override fun getType(uri: Uri): String? = mimeTypeOf(uri)

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        val columns = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val size = sampleBytes(mimeTypeOf(uri)).size.toLong()
        val row = columns.map { column ->
            when (column) {
                OpenableColumns.DISPLAY_NAME -> uri.lastPathSegment
                OpenableColumns.SIZE -> size
                else -> null
            }
        }
        return MatrixCursor(columns, 1).apply { addRow(row) }
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val ctx = context ?: throw FileNotFoundException("No context")
        val name = uri.lastPathSegment ?: throw FileNotFoundException(uri.toString())
        val dir = File(ctx.cacheDir, "default_probe").apply { mkdirs() }
        // Keep the name, drop any path tricks.
        val file = File(dir, File(name).name)
        file.writeBytes(sampleBytes(mimeTypeOf(uri)))
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = 0

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
}
