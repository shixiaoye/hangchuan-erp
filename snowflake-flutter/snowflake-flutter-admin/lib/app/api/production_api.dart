import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 生产进度 API（→ Go Production Service，管理端只读概览）
class ProductionApi {
  static final _api = ApiClient();

  /// 生产订单统计
  /// 返回: {pendingProductionCount, inProgressCount, completedCount, total}
  static Future<ApiResponse<Map<String, dynamic>>> statistics() {
    return _api.get<Map<String, dynamic>>('/api/production/orders/statistics');
  }

  /// 生产中订单列表
  static Future<ApiResponse<List<dynamic>>> inProgress() {
    return _api.get<List<dynamic>>('/api/production/orders/inProgress');
  }

  /// 生产订单列表（分页）
  static Future<ApiResponse<Map<String, dynamic>>> list({
    int pageNum = 1,
    int pageSize = 20,
    String? status,
  }) {
    return _api.get<Map<String, dynamic>>(
      '/api/production/orders',
      queryParameters: {
        'pageNum': pageNum.toString(),
        'pageSize': pageSize.toString(),
        if (status != null && status.isNotEmpty) 'status': status,
      },
    );
  }
}
