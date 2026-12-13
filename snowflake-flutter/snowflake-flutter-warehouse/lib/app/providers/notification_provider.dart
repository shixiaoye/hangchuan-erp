import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../common/utils/storage.dart';
import '../api/notification_api.dart';

/// 系统消息全局未读状态
/// 供右侧悬浮按钮、系统消息页、「我的」页等共用，保证未读红点数一致
class NotificationProvider extends ChangeNotifier {
  int _unreadCount = 0;

  int get unreadCount => _unreadCount;

  /// 从登录缓存中取当前用户 ID
  /// 优先读登录时缓存的 user_id；兼容旧数据（登录接口返回的 JSON 里的 userId）
  int? get _currentUserId {
    final cached = Storage.getString('user_id');
    if (cached != null && cached.isNotEmpty) {
      return int.tryParse(cached);
    }
    final info = Storage.userInfo;
    if (info == null || info.isEmpty) return null;
    try {
      final map = jsonDecode(info) as Map<String, dynamic>;
      return (map['userId'] as num?)?.toInt();
    } catch (_) {
      return null;
    }
  }

  /// 拉取当前用户未读消息数
  Future<void> refresh({int? receiverId}) async {
    final uid = receiverId ?? _currentUserId;
    final res = await NotificationApi.unreadCount(receiverId: uid);
    if (res.isSuccess && res.data != null) {
      _unreadCount = (res.data!['unreadCount'] as num?)?.toInt() ?? 0;
      notifyListeners();
    }
  }

  /// 全部标记已读后，未读数清零
  Future<void> markAllRead({int? receiverId}) async {
    final uid = receiverId ?? _currentUserId;
    final res = await NotificationApi.markAllRead(receiverId: uid);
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
