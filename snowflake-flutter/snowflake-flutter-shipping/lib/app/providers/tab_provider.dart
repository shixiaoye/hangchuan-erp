import 'package:flutter/foundation.dart';

/// 底部 Tab 切换刷新通知。
///
/// StatefulShellRoute.indexedStack 会缓存各 Tab 页面，切换回来时不会重新
/// 走 initState；由 MainShell 在点击 Tab 时触发，各 Tab 页面监听后重新拉取数据。
class TabRefreshNotifier extends ChangeNotifier {
  int _refreshIndex = 0;

  int get refreshIndex => _refreshIndex;

  /// 触发刷新通知
  void triggerRefresh() {
    _refreshIndex++;
    notifyListeners();
  }
}
