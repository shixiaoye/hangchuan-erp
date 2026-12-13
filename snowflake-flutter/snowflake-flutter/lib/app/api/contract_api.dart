import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 合同管理 API（→ Go Business Service）
class ContractApi {
  static final _api = ApiClient();

  /// 合同列表（分页）
  static Future<ApiResponse<Map<String, dynamic>>> list({
    int pageNum = 1,
    int pageSize = 10,
    String? query,
    int? status,
    int? customerId,
  }) {
    return _api
        .get<Map<String, dynamic>>('/api/business/contracts', queryParameters: {
      'pageNum': pageNum.toString(),
      'pageSize': pageSize.toString(),
      if (query != null && query.isNotEmpty) 'query': query,
      // status=0（待审核）是合法筛选值，必须传参，否则后端不加过滤返回全部
      if (status != null) 'status': status.toString(),
      if (customerId != null) 'customerId': customerId.toString(),
    });
  }

  /// 合同详情
  static Future<ApiResponse<Map<String, dynamic>>> detail(int id) {
    return _api.get<Map<String, dynamic>>('/api/business/contracts/$id');
  }

  /// 创建合同
  static Future<ApiResponse<Map<String, dynamic>>> create(
      Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/api/business/contracts',
        data: data);
  }

  /// 更新合同
  static Future<ApiResponse<void>> update(int id, Map<String, dynamic> data) {
    return _api.put('/api/business/contracts/$id', data: data);
  }

  /// 删除合同
  static Future<ApiResponse<void>> delete(int id) {
    return _api.delete('/api/business/contracts/$id');
  }

  /// 审核合同（action: approve / reject，驳回必须填 remark）
  static Future<ApiResponse<void>> review(
      int id, String action, {String remark = ''}) {
    return _api.post('/api/business/contracts/$id/review', data: {
      'action': action,
      'remark': remark,
    });
  }

  /// 上传合同文件（先上传OSS获取CDN URL，再绑定到合同）
  static Future<ApiResponse<Map<String, dynamic>>> uploadFile(
      int contractId, Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>(
        '/api/business/contracts/$contractId/files',
        data: data);
  }

  // ===== 收款流水 =====

  /// 合同收款流水列表
  static Future<ApiResponse<List<dynamic>>> payments(int contractId) {
    return _api
        .get<List<dynamic>>('/api/business/contracts/$contractId/payments');
  }

  /// 登记收款（金额/日期/方式/备注）
  static Future<ApiResponse<void>> createPayment(
      int contractId, Map<String, dynamic> data) {
    return _api.post('/api/business/contracts/$contractId/payments',
        data: data);
  }

  /// 删除收款记录
  static Future<ApiResponse<void>> deletePayment(int paymentId) {
    return _api.delete('/api/business/payments/$paymentId');
  }
}
