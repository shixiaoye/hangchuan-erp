import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 跟进记录 API（→ Go Business Service）
class FollowUpApi {
  static final _api = ApiClient();

  /// 跟进列表（按客户筛选，分页，关键字搜索，状态筛选）
  static Future<ApiResponse<Map<String, dynamic>>> list({
    int? customerId,
    int pageNum = 1,
    int pageSize = 20,
    String? keyword,
    int? status,
  }) {
    return _api.get<Map<String, dynamic>>(
      '/api/business/follow-ups',
      queryParameters: {
        if (customerId != null) 'customerId': customerId.toString(),
        'pageNum': pageNum.toString(),
        'pageSize': pageSize.toString(),
        if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
        if (status != null) 'status': status.toString(),
      },
    );
  }

  /// 创建跟进
  static Future<ApiResponse<Map<String, dynamic>>> create(Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/api/business/follow-ups', data: data);
  }

  /// 向跟进主记录追加一条沟通记录（不新建跟进）
  static Future<ApiResponse<Map<String, dynamic>>> addContent(
      int followId, Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>(
        '/api/business/follow-ups/$followId/contents',
        data: data);
  }

  /// 修改跟进主记录（标题/联系人/电话/报价/状态/下次跟进时间）
  static Future<ApiResponse<Map<String, dynamic>>> update(
      int followId, Map<String, dynamic> data) {
    return _api.put<Map<String, dynamic>>(
        '/api/business/follow-ups/$followId',
        data: data);
  }

  /// 删除跟进（软删除）
  static Future<ApiResponse<Map<String, dynamic>>> delete(int followId) {
    return _api.delete<Map<String, dynamic>>(
        '/api/business/follow-ups/$followId');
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

  /// 转移负责人（后端会同时把新负责人加入指派列表）
  static Future<ApiResponse<Map<String, dynamic>>> transferOwner(
      int followId, int userId) {
    return _api.put<Map<String, dynamic>>(
        '/api/business/follow-ups/$followId/transfer',
        data: {'userId': userId});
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
}
