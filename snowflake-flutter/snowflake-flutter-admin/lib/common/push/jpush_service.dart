import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:jpush_flutter/jpush_flutter.dart';
import 'package:jpush_flutter/jpush_interface.dart';

/// 极光推送（JPush）封装服务
///
/// 职责：
/// 1. 初始化极光 SDK（setup + 申请通知权限）
/// 2. 登录后按服务端用户ID绑定别名 alias=user_{userId}
/// 3. 登出时清空别名
///
/// 服务端按 alias=user_{userId} 定向推送，见 notification 服务的 /api/notification/push
class JpushService {
  JpushService._();

  /// AppKey（与 Android manifestPlaceholders 的 JPUSH_APPKEY 保持一致）
  /// AppKey 由构建参数注入：--dart-define=JPUSH_APP_KEY=xxx
  /// 未配置时跳过推送初始化，不影响其余功能。
  static const String _appKey = String.fromEnvironment('JPUSH_APP_KEY', defaultValue: '');

  /// 渠道标识
  static const String _channel = 'developer-default';

  static final JPushFlutterInterface _jpush = JPush.newJPush();
  static bool _inited = false;

  /// 收到推送时的回调集合（App 内实时刷新未读角标/消息列表用），支持多个订阅者
  static final List<VoidCallback> _receiveCallbacks = [];

  /// 注册收到推送回调（主界面/消息页 initState 时注册，dispose 时注销）
  static void addReceiveCallback(VoidCallback cb) {
    if (!_receiveCallbacks.contains(cb)) {
      _receiveCallbacks.add(cb);
    }
  }

  /// 注销收到推送回调
  static void removeReceiveCallback(VoidCallback cb) {
    _receiveCallbacks.remove(cb);
  }

  static void _notifyReceived() {
    for (final cb in List.of(_receiveCallbacks)) {
      try {
        cb();
      } catch (e) {
        _logPrint('receive callback error: $e');
      }
    }
  }

  /// SDK 初始化（App 启动时调用一次）
  static Future<void> init() async {
    if (_inited || _appKey.isEmpty) return;

    // 注册事件监听（建议在 setup 之前）
    _jpush.addEventHandler(
      onReceiveNotification: (event) async {
        // 客户端收到通知（已展示到通知栏）：通知 App 内刷新角标/列表
        _logEvent('onReceiveNotification', event);
        _notifyReceived();
      },
      onOpenNotification: (event) async {
        // 用户点击通知（可在此根据 extras 跳转到对应业务页）：刷新角标
        _logEvent('onOpenNotification', event);
        _notifyReceived();
      },
      onReceiveMessage: (event) async {
        // 收到自定义透传消息
        _logEvent('onReceiveMessage', event);
        _notifyReceived();
      },
      onReceiveNotificationAuthorization: (event) async {
        _logEvent('onReceiveNotificationAuthorization', event);
      },
    );

    // 初始化极光
    _jpush.setup(
      appKey: _appKey,
      channel: _channel,
      production: false, // 开发证书（未上架）；上线需改为 true
      debug: true, // 开发阶段开启日志；上线改为 false
    );

    // iOS 申请通知权限（Android 由 SDK 在 setup 后自动请求）
    if (Platform.isIOS) {
      _jpush.applyPushAuthority();
    }

    _inited = true;
  }

  /// 绑定别名：登录成功/会话恢复时调用
  /// [userId] 为服务端用户ID，alias 规则与 Go 端 user_{id} 保持一致
  static Future<void> bindAlias(int userId) async {
    try {
      await _jpush.setAlias('user_$userId');
    } catch (e) {
      // 别名绑定失败不应阻断业务，记录即可
      _logPrint('bindAlias error: $e');
    }
  }

  /// 清除别名：登出时调用，避免推送残留到已退出账号
  static Future<void> clearAlias() async {
    try {
      await _jpush.deleteAlias();
    } catch (e) {
      _logPrint('clearAlias error: $e');
    }
  }

  /// 获取当前设备 registrationId（排查用）
  static Future<String> getRegistrationId() async {
    try {
      return await _jpush.getRegistrationID();
    } catch (e) {
      return '';
    }
  }

  static void _logEvent(String name, Map<String, dynamic> event) {
    _logPrint('[$name] $event');
  }

  static void _logPrint(String msg) {
    debugPrint('| JPUSH | $msg');
  }
}
