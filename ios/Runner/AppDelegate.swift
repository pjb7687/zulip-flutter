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
