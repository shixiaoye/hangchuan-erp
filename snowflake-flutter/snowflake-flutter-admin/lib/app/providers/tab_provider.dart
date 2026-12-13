import 'package:flutter/material.dart';

/// Tab 切换刷新通知器
/// 当 Dock tab 切换时触发，各页面监听后重新加载数据
class TabRefreshNotifier extends ChangeNotifier {
  int _refreshIndex = 0;

  int get refreshIndex => _refreshIndex;

  /// 触发刷新通知
  void triggerRefresh() {
    _refreshIndex++;
    notifyListeners();
  }
}
