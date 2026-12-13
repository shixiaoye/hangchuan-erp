import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 跟进记录 API（→ Go Business Service）
class FollowUpApi {
  static final _api = ApiClient();

  /// 跟进列表（按客户筛选，分页，关键字搜索，状态筛选，按负责人筛选）
  static Future<ApiResponse<Map<String, dynamic>>> list({
    int? customerId,
    int pageNum = 1,
    int pageSize = 20,
    String? keyword,
    int? status,
    int? ownerUserId,
  }) {
    return _api.get<Map<String, dynamic>>(
      '/api/business/follow-ups',
      queryParameters: {
        if (customerId != null) 'customerId': customerId.toString(),
        'pageNum': pageNum.toString(),
        'pageSize': pageSize.toString(),
        if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
        if (status != null) 'status': status.toString(),
        if (ownerUserId != null) 'ownerUserId': ownerUserId.toString(),
      },
    );
  }

  /// 创建跟进
  static Future<ApiResponse<Map<String, dynamic>>> create(Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/api/business/follow-ups', data: data);
  }

  /// 今日跟进列表
  static Future<ApiResponse<List<dynamic>>> todayList() {
    return _api.get<List<dynamic>>('/api/business/follow-ups/today');
  }

  /// 跟进状态统计
  static Future<ApiResponse<Map<String, dynamic>>> statusCount() {
    return _api.get<Map<String, dynamic>>('/api/business/follow-ups/status-count');
  }

  // ========== 跟进详情 ==========

  /// 跟进详情（含时间线、客户名称）
  static Future<ApiResponse<Map<String, dynamic>>> detail(int id) {
    return _api.get<Map<String, dynamic>>('/api/business/follow-ups/$id');
  }

  /// 已指派用户 ID 列表
  static Future<ApiResponse<List<dynamic>>> getUsers(int id) {
    return _api.get<List<dynamic>>('/api/business/follow-ups/$id/users');
  }

  /// 保存指派
  static Future<ApiResponse<Map<String, dynamic>>> assignUsers(
      Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/api/business/follow-ups/assign',
        data: data);
  }

  /// 修改报价
  static Future<ApiResponse<Map<String, dynamic>>> updateAmount(
      Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/api/business/follow-ups/amount',
        data: data);
  }

  /// 报价修改历史
  static Future<ApiResponse<List<dynamic>>> getAmountHistory(int id) {
    return _api.get<List<dynamic>>(
        '/api/business/follow-ups/$id/amount-history');
  }

  /// 转移跟进负责人（管理端：把跟进转给其他业务员）
  static Future<ApiResponse<Map<String, dynamic>>> transfer(
      int id, int userId) {
    return _api.put<Map<String, dynamic>>(
        '/api/business/follow-ups/$id/transfer',
        data: {'userId': userId});
  }
}
