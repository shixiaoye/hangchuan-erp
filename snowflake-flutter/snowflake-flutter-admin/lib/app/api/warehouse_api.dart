import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 仓库物料 API（→ Go Warehouse Service，管理端只读概览）
class WarehouseApi {
  static final _api = ApiClient();

  /// 库存统计
  /// 返回: {materialTypeCount, totalMaterials, totalQuantity, warningCount, ...}
  static Future<ApiResponse<Map<String, dynamic>>> inventoryStats() {
    return _api.get<Map<String, dynamic>>('/api/warehouse/inventory/stats');
  }

  /// 低库存预警列表
  static Future<ApiResponse<List<dynamic>>> inventoryWarning() {
    return _api.get<List<dynamic>>('/api/warehouse/inventory/warning');
  }

  /// 库存列表（分页）
  static Future<ApiResponse<Map<String, dynamic>>> inventory({
    int pageNum = 1,
    int pageSize = 20,
    String? keyword,
  }) {
    return _api.get<Map<String, dynamic>>(
      '/api/warehouse/inventory',
      queryParameters: {
        'pageNum': pageNum.toString(),
        'pageSize': pageSize.toString(),
        if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
      },
    );
  }
}
