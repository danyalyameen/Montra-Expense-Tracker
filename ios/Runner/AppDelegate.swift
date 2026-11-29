import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Lets bill reminders show while the app is open.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    RegionHintsChannel.register(messenger: engineBridge.applicationRegistrar.messenger())
  }
}

/// Country hints used to pick the user's default currency.
///
/// iOS no longer exposes the SIM country (CTCarrier is deprecated), but the
/// Region setting is independent of the phone language, so it is reliable.
enum RegionHintsChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "app/region", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "getRegionHints" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let region: String?
      if #available(iOS 16, *) {
        region = Locale.current.region?.identifier
      } else {
        region = Locale.current.regionCode
      }
      result(["regionSetting": region])
    }
  }
}
