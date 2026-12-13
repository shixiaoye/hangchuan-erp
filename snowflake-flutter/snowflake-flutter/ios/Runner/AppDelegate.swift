import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 注意：不要在此处（didFinishLaunchingWithOptions 内）发起局域网 HTTP 请求。
    // iOS 26 上全新安装的 App 本地网络授权未决时，此类请求会让主线程阻塞在
    // 授权检查上，导致 Flutter 引擎无法初始化、启动屏白屏。
    // 本地网络授权由 Dart 侧（main.dart _triggerNetworkAuthorization / 登录页 API 请求）自然触发。
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
