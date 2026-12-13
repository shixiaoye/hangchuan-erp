import '../../common/api/client.dart';
import '../../common/api/api_response.dart' show ApiResponse, PageResult;

/// 意向管理 API（→ Go Business Service）
class IntentApi {
  static final _api = ApiClient();

  /// 意向列表（按客户筛选）
  static Future<ApiResponse<List<dynamic>>> list({int? customerId}) {
    return _api.get<List<dynamic>>('/api/business/intents', queryParameters: {
      if (customerId != null) 'customerId': customerId.toString(),
    });
  }

  /// 分页意向列表（支持状态筛选、关键字搜索）
  static Future<ApiResponse<PageResult>> listPage({
    int pageNum = 1,
    int pageSize = 20,
    String? status,
    String? keyword,
  }) {
    return _api.post<PageResult>(
      '/api/business/intents/list',
      data: {
        'pageNum': pageNum,
        'pageSize': pageSize,
        if (status != null) 'status': status,
        if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
      },
      fromJsonT: (json) => PageResult.fromJson(json as Map<String, dynamic>, (e) => e as Map<String, dynamic>),
    );
  }

  /// 意向详情（单条）
  static Future<ApiResponse<Map<String, dynamic>>> detail(int id) {
    return _api.get<Map<String, dynamic>>('/api/business/intents/$id');
  }

  /// 创建意向
  static Future<ApiResponse<Map<String, dynamic>>> create(Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/api/business/intents', data: data);
  }

  /// 更新意向
  static Future<ApiResponse<void>> update(int id, Map<String, dynamic> data) {
    return _api.put('/api/business/intents/$id', data: data);
  }

  /// 待补合同的意向单数量（红点）
  static Future<ApiResponse<int>> pendingCount() {
    return _api.get<int>('/api/business/intents/pending-count');
  }
}
