import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Puts an image from the image viewer on the pasteboard as an image.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ZulipClipboard") {
      let channel = FlutterMethodChannel(name: "zulip/clipboard", binaryMessenger: registrar.messenger())
      // The composer offers to paste an image only while the pasteboard holds one.
      NotificationCenter.default.addObserver(
        forName: UIPasteboard.changedNotification, object: nil, queue: .main
      ) { _ in channel.invokeMethod("clipChanged", arguments: nil) }
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "copyImage":
          guard let args = call.arguments as? [String: Any],
            let data = (args["bytes"] as? FlutterStandardTypedData)?.data,
            let image = UIImage(data: data)
          else {
            result(FlutterError(code: "copy_failed", message: nil, details: nil))
            return
          }
          UIPasteboard.general.image = image
          result(nil)
        case "writeRich":
          // A message copied: its Markdown as text, its formatting as HTML (lib/ui/rich_clipboard.dart).
          let args = call.arguments as? [String: Any]
          let text = args?["text"] as? String ?? ""
          let html = args?["html"] as? String ?? ""
          UIPasteboard.general.setItems(
            [["public.utf8-plain-text": text, "public.html": Data(html.utf8)]], options: [:])
          result(nil)
        case "readHtml":
          // Rich text to paste, as HTML; nil when the pasteboard holds none.
          if let data = UIPasteboard.general.data(forPasteboardType: "public.html") {
            result(String(data: data, encoding: .utf8))
          } else {
            result(nil)
          }
        case "hasFile":
          result(UIPasteboard.general.hasImages)
        case "readFile":
          guard let data = UIPasteboard.general.image?.pngData() else {
            result(nil)
            return
          }
          result(["bytes": FlutterStandardTypedData(bytes: data), "mime": "image/png", "name": ""])
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}
