import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private let channelName = "com.docvault/default_handler"
  private var methodChannel: FlutterMethodChannel?
  private var pendingDocumentPath: String?
  private var dartReady = false

  func configureDefaultHandlerChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    methodChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "getInitialDocumentPath":
        self.dartReady = true
        let path = self.pendingDocumentPath
        self.pendingDocumentPath = nil
        result(path)
      case "openDefaultAppSettings":
        // Sandboxed macOS apps guide the user to Finder -> Get Info -> Open with -> Change All.
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  override func application(_ application: NSApplication, open urls: [URL]) {
    guard let url = urls.first else { return }
    let filePath = url.path
    if dartReady, let channel = methodChannel {
      channel.invokeMethod("onDocumentOpened", arguments: filePath)
    } else {
      pendingDocumentPath = filePath
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
