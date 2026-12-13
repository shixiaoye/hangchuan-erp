import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 系统消息 API（→ Go Notification Service）
class NotificationApi {
  static final _api = ApiClient();

  /// 消息列表（分页，按 receiverId + 端域过滤当前用户的消息）
  static Future<ApiResponse<Map<String, dynamic>>> list({
    int pageNum = 1,
    int pageSize = 20,
    int? receiverId,
    String app = 'user', // 端域：仓库端属 user 域（仓库管理员 sys_user 登录），避免与供应商端 receiverId 撞号
  }) {
    return _api.get<Map<String, dynamic>>('/api/notification/list', queryParameters: {
      'pageNum': pageNum.toString(),
      'pageSize': pageSize.toString(),
      if (receiverId != null) 'receiverId': receiverId.toString(),
      'app': app,
    });
  }

  /// 未读消息数（当前用户）
  static Future<ApiResponse<Map<String, dynamic>>> unreadCount({int? receiverId, String app = 'user'}) {
    return _api.get<Map<String, dynamic>>('/api/notification/unread-count', queryParameters: {
      if (receiverId != null) 'receiverId': receiverId.toString(),
      'app': app,
    });
  }

  /// 标记单条消息为已读
  static Future<ApiResponse<void>> markRead(int id) {
    return _api.put('/api/notification/$id/read');
  }

  /// 全部标记已读（当前用户未读消息，按端域过滤）
  static Future<ApiResponse<void>> markAllRead({int? receiverId, String app = 'user'}) {
    return _api.put('/api/notification/read-all', queryParameters: {
      if (receiverId != null) 'receiverId': receiverId.toString(),
      'app': app,
    });
  }

  /// 删除单条消息
  static Future<ApiResponse<void>> delete(int id) {
    return _api.delete('/api/notification/$id');
  }
}
