import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  static weak var shared: AppDelegate?

  private let channelName = "com.docvault/default_handler"
  private var methodChannel: FlutterMethodChannel?
  private var pendingDocumentPath: String?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    AppDelegate.shared = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DefaultDocumentHandler") {
      let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
      methodChannel = channel
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else {
          result(nil)
          return
        }
        switch call.method {
        case "getInitialDocumentPath":
          let path = self.pendingDocumentPath
          self.pendingDocumentPath = nil
          result(path)
        case "openDefaultAppSettings":
          if let url = URL(string: UIApplication.openSettingsURLString) {
            DispatchQueue.main.async {
              UIApplication.shared.open(url, options: [:]) { success in
                result(success)
              }
            }
          } else {
            result(false)
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  func handleIncomingURL(_ url: URL) {
    guard let localPath = copyIncomingURLToTemp(url) else { return }
    if let channel = methodChannel {
      channel.invokeMethod("onDocumentOpened", arguments: localPath)
    } else {
      pendingDocumentPath = localPath
    }
  }

  private func copyIncomingURLToTemp(_ url: URL) -> String? {
    let accessed = url.startAccessingSecurityScopedResource()
    defer {
      if accessed {
        url.stopAccessingSecurityScopedResource()
      }
    }

    let fm = FileManager.default
    let incomingDir = fm.temporaryDirectory.appendingPathComponent("incoming_docs", isDirectory: true)
    try? fm.createDirectory(at: incomingDir, withIntermediateDirectories: true)
    let destURL = incomingDir.appendingPathComponent("\(Int(Date().timeIntervalSince1970))_\(url.lastPathComponent)")
    do {
      if fm.fileExists(atPath: destURL.path) {
        try fm.removeItem(at: destURL)
      }
      try fm.copyItem(at: url, to: destURL)
      return destURL.path
    } catch {
      return url.isFileURL ? url.path : nil
    }
  }
}
