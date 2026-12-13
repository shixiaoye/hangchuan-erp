import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    NSLog("[FLUTTER_DEBUG] didFinishLaunching begin")
    let result = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    NSLog("[FLUTTER_DEBUG] didFinishLaunching end result=\(result)")
    return result
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    NSLog("[FLUTTER_DEBUG] engine init begin")
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    NSLog("[FLUTTER_DEBUG] engine init end")
  }
}
