import 'package:flutter/foundation.dart';

/// Tab 页刷新通知
/// 底部 Tab 切换后通知目标页重新拉取数据
/// （indexedStack 保留各 Tab 页面状态，切换回来不会自动重新加载，需要手动触发）
class TabRefresh {
  TabRefresh._();

  static final Map<int, VoidCallback> _callbacks = {};

  /// 注册某 Tab 页的刷新回调（initState 中调用）
  static void register(int index, VoidCallback callback) {
    _callbacks[index] = callback;
  }

  /// 注销（dispose 中调用）
  static void unregister(int index) {
    _callbacks.remove(index);
  }

  /// 通知某 Tab 页刷新
  static void notify(int index) {
    _callbacks[index]?.call();
  }
}
