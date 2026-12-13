import 'package:flutter/foundation.dart';

import '../api/notification_api.dart';
import 'auth_provider.dart';

/// 系统消息全局未读状态
/// 供右侧悬浮按钮、系统消息页、「我的」页等共用，保证未读红点数一致
class NotificationProvider extends ChangeNotifier {
  int _unreadCount = 0;

  int get unreadCount => _unreadCount;

  /// 拉取当前用户未读消息数
  Future<void> refresh({AuthProvider? auth}) async {
    final uid = auth?.user?.id;
    final res = await NotificationApi.unreadCount(receiverId: uid);
    if (res.isSuccess && res.data != null) {
      _unreadCount = (res.data!['unreadCount'] as num?)?.toInt() ?? 0;
      notifyListeners();
    }
  }

  /// 全部标记已读后，未读数清零
  Future<void> markAllRead({int? receiverId}) async {
    final res = await NotificationApi.markAllRead(receiverId: receiverId);
    if (res.isSuccess) {
      _unreadCount = 0;
      notifyListeners();
    }
  }

  /// 本地将未读数整体刷新（删除或标记已读后调用）
  void setUnread(int count) {
    _unreadCount = count < 0 ? 0 : count;
    notifyListeners();
  }

  /// 未读数减一（单条消息标记已读或删除时）
  void decrementUnread() {
    if (_unreadCount > 0) {
      _unreadCount--;
      notifyListeners();
    }
  }
}
