import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 客户管理 API（→ Go Business Service）
class CustomerApi {
  static final _api = ApiClient();

  /// 客户列表（分页+搜索）
  static Future<ApiResponse<Map<String, dynamic>>> list({
    int pageNum = 1,
    int pageSize = 10,
    String? keyword,
  }) {
    return _api.get<Map<String, dynamic>>('/api/business/customers', queryParameters: {
      'pageNum': pageNum.toString(),
      'pageSize': pageSize.toString(),
      if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
    });
  }

  /// 客户详情
  static Future<ApiResponse<Map<String, dynamic>>> detail(int id) {
    return _api.get<Map<String, dynamic>>('/api/business/customers/$id');
  }

  /// 创建客户
  static Future<ApiResponse<Map<String, dynamic>>> create(Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/api/business/customers', data: data);
  }

  /// 更新客户
  static Future<ApiResponse<void>> update(int id, Map<String, dynamic> data) {
    return _api.put('/api/business/customers/$id', data: data);
  }

  /// 删除客户
  static Future<ApiResponse<void>> delete(int id) {
    return _api.delete('/api/business/customers/$id');
  }

  /// 重点企业列表
  static Future<ApiResponse<List<dynamic>>> keyCompanies() {
    return _api.get<List<dynamic>>('/api/business/customers/key-companies');
  }

  /// 所有客户列表（用于下拉选择）
  static Future<ApiResponse<List<dynamic>>> all() {
    return _api.get<List<dynamic>>('/api/business/customers/all');
  }
}
