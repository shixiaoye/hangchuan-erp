import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 发货端 API（→ Go Warehouse Service via Gateway，前缀 /api/warehouse/shipping）
class ShippingApi {
  static final _api = ApiClient();

  /// 发货统计（total/pending/done）
  static Future<ApiResponse<Map<String, dynamic>>> stats() {
    return _api.get<Map<String, dynamic>>('/api/warehouse/shipping/stats');
  }

  /// 可发货生产订单列表（发货人员按企业/合同/订单定位构件）
  /// [status] 订单状态筛选（多值逗号分隔）：3 已审核即可开始备货发货，4 生产中，5 已完成；排除已取消
  static Future<ApiResponse<List<dynamic>>> listOrders({
    String? keyword,
    String? projectName,
    String? status = '3,4,5',
  }) {
    return _api.get<List<dynamic>>('/api/warehouse/shipping/orders', queryParameters: {
      if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
      if (projectName != null && projectName.isNotEmpty) 'projectName': projectName,
      if (status != null && status.isNotEmpty) 'status': status,
    });
  }

  /// 订单构件清单（含可发数量 availableQty = 需求 - 已累计发货）
  static Future<ApiResponse<List<dynamic>>> components(int orderId) {
    return _api.get<List<dynamic>>('/api/warehouse/shipping/components', queryParameters: {
      'orderId': orderId,
    });
  }

  /// 发货单分页列表
  static Future<ApiResponse<Map<String, dynamic>>> list({
    int pageNum = 1,
    int pageSize = 20,
    String? status,
    String? keyword,
  }) {
    return _api.get<Map<String, dynamic>>('/api/warehouse/shipping/list', queryParameters: {
      'pageNum': pageNum,
      'pageSize': pageSize,
      if (status != null && status.isNotEmpty) 'status': status,
      if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
    });
  }

  /// 发货单详情（含明细）
  static Future<ApiResponse<Map<String, dynamic>>> get(int id) {
    return _api.get<Map<String, dynamic>>('/api/warehouse/shipping/$id');
  }

  /// 创建发货单
  /// data: { productionOrderId, warehouseId?, licensePlate?, driverName?, driverPhone?,
  ///        deliveryDate?, remark?, detailList:[{bomDetailId, shipQty}] }
  static Future<ApiResponse<Map<String, dynamic>>> create(Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/api/warehouse/shipping', data: data);
  }

  /// 确认发货（0→1，记录发货人与时间）
  static Future<ApiResponse<void>> confirm(int id) {
    return _api.post<void>('/api/warehouse/shipping/confirm/$id');
  }

  /// 取消发货单（→9）
  static Future<ApiResponse<void>> cancel(int id, {String reason = ''}) {
    return _api.post<void>('/api/warehouse/shipping/cancel/$id', data: {'remark': reason});
  }
}
