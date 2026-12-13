import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 采购管理 API（→ Go Purchase Service）
class PurchaseApi {
  static final _api = ApiClient();

  /// 采购申请列表（分页）
  /// status: 0=待审核, 1=已审核, 2=已驳回, 3=已转单（null=全部）
  static Future<ApiResponse<Map<String, dynamic>>> requestList({
    int pageNum = 1,
    int pageSize = 20,
    String? status,
  }) {
    return _api.get<Map<String, dynamic>>(
        '/api/purchase/requests',
        queryParameters: {
          'pageNum': pageNum.toString(),
          'pageSize': pageSize.toString(),
          if (status != null) 'status': status,
        });
  }

  /// 采购申请审核（status=1 通过 / 2 驳回，驳回必填原因）
  static Future<ApiResponse<void>> reviewRequest(
      int id, String status, String remark) {
    return _api.put('/api/purchase/requests/$id/approve',
        data: {'status': status, 'remark': remark});
  }

  /// 采购订单列表（分页）
  /// status: 0=待审核, 1=已审核, 2=已驳回, 3=执行中, 4=部分到货, 5=全部到货, 6=已完成, 9=已取消（null=全部）
  static Future<ApiResponse<Map<String, dynamic>>> orderList({
    int pageNum = 1,
    int pageSize = 20,
    String? status,
  }) {
    return _api.get<Map<String, dynamic>>('/api/purchase/orders',
        queryParameters: {
          'pageNum': pageNum.toString(),
          'pageSize': pageSize.toString(),
          if (status != null) 'status': status,
        });
  }

  /// 采购订单审核通过
  static Future<ApiResponse<void>> approveOrder(int id) {
    return _api.put('/api/purchase/orders/$id/approve');
  }

  /// 采购订单审核驳回（必填原因）
  static Future<ApiResponse<void>> rejectOrder(int id, String remark) {
    return _api.put('/api/purchase/orders/$id/reject',
        data: {'remark': remark});
  }
}
