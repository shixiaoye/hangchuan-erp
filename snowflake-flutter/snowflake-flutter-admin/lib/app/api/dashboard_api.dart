import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 仪表盘 API（→ Go Business Service）
class DashboardApi {
  static final _api = ApiClient();

  /// 获取仪表盘统计数据
  static Future<ApiResponse<Map<String, dynamic>>> stats() {
    return _api.get<Map<String, dynamic>>('/api/business/dashboard/stats');
  }

  /// 今日任务（completedCount / totalCount）
  static Future<ApiResponse<Map<String, dynamic>>> dayTask() {
    return _api.get<Map<String, dynamic>>('/api/business/dashboard/day-task');
  }

  /// 本月业绩概览（successCount/pendingCount/failedCount/totalAmount）
  static Future<ApiResponse<Map<String, dynamic>>> monPerformance() {
    return _api.get<Map<String, dynamic>>('/api/business/dashboard/mon-performance');
  }

  /// 业绩统计详情
  static Future<ApiResponse<Map<String, dynamic>>> performance() {
    return _api.get<Map<String, dynamic>>('/api/business/dashboard/performance');
  }
}
