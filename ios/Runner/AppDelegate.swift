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
    encryptDocuments(engineBridge.applicationRegistrar.messenger())
  }

  /// `AppleCipher` in document_cipher.dart, away from the main thread, as files
  /// can be large
  private func encryptDocuments(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "trippy/document_cipher", binaryMessenger: messenger,
      codec: FlutterStandardMethodCodec.sharedInstance(),
      taskQueue: messenger.makeBackgroundTaskQueue?())
    channel.setMethodCallHandler { call, result in
      guard let sent = call.arguments as? [String: Any],
        let data = (sent["data"] as? FlutterStandardTypedData)?.data,
        let key = (sent["key"] as? FlutterStandardTypedData)?.data, key.count == 32,
        let about = (sent["about"] as? FlutterStandardTypedData)?.data
      else {
        result(FlutterError(code: "arguments", message: nil, details: nil))
        return
      }
      switch call.method {
      case "seal":
        do {
          result(
            FlutterStandardTypedData(
              bytes: try DocumentCipher.seal(data, key: key, about: about)))
        } catch {
          result(FlutterError(code: "seal", message: nil, details: nil))
        }
      case "open":
        result(
          DocumentCipher.open(data, key: key, about: about).map {
            FlutterStandardTypedData(bytes: $0)
          })
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
