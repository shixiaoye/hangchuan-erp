import '../../common/api/api_response.dart';
import '../../common/api/client.dart';

/// 采购端 API（→ Go Purchase Service via Gateway）
class PurchaseApi {
  static final _api = ApiClient();

  // ==================== 采购订单 ====================

  /// 订单统计 {total, pending, approved, rejected, processing, partialReceived, completed, cancelled}
  static Future<ApiResponse<Map<String, dynamic>>> orderStatistics() {
    return _api.get<Map<String, dynamic>>('/api/purchase/orders/statistics');
  }

  /// 订单分页列表（status: 0待审核/1已审核/2已驳回/3执行中/4部分到货/5全部到货/6已完成/9已取消）
  static Future<ApiResponse<Map<String, dynamic>>> listOrders({
    int pageNum = 1,
    int pageSize = 10,
    String? status,
    String? keyword,
  }) {
    return _api.get<Map<String, dynamic>>('/api/purchase/orders', queryParameters: {
      'pageNum': pageNum,
      'pageSize': pageSize,
      if (status != null && status.isNotEmpty) 'status': status,
      if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
    });
  }

  /// 订单详情（含 detailList 明细 + logs 操作日志）
  static Future<ApiResponse<Map<String, dynamic>>> orderDetail(int id) {
    return _api.get<Map<String, dynamic>>('/api/purchase/orders/$id');
  }

  // ==================== 供应商 ====================

  /// 供应商统计 {total, active, inactive}
  static Future<ApiResponse<Map<String, dynamic>>> supplierStatistics() {
    return _api.get<Map<String, dynamic>>('/api/purchase/suppliers/statistics');
  }

  /// 供应商分页列表（status: 1合作中/0已停用，keyword 匹配名称/联系人/电话）
  static Future<ApiResponse<Map<String, dynamic>>> listSuppliers({
    int pageNum = 1,
    int pageSize = 10,
    String? status,
    String? keyword,
  }) {
    return _api.get<Map<String, dynamic>>('/api/purchase/suppliers', queryParameters: {
      'pageNum': pageNum,
      'pageSize': pageSize,
      if (status != null && status.isNotEmpty) 'status': status,
      if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
    });
  }

  /// 供应商详情
  static Future<ApiResponse<Map<String, dynamic>>> supplierDetail(int id) {
    return _api.get<Map<String, dynamic>>('/api/purchase/suppliers/$id');
  }

  /// 新增供应商（supplierName 必填，supplierCode 可空自动生成）
  static Future<ApiResponse<Map<String, dynamic>>> createSupplier(Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/api/purchase/suppliers', data: data);
  }

  /// 修改供应商（按 id 更新基本信息/经营信息/状态）
  static Future<ApiResponse<Map<String, dynamic>>> updateSupplier(int id, Map<String, dynamic> data) {
    return _api.put<Map<String, dynamic>>('/api/purchase/suppliers/$id', data: data);
  }

  /// 设置/重置供应商登录账号与密码（供应商门户登录用，密码 6-20 位）
  static Future<ApiResponse<Map<String, dynamic>>> resetSupplierPassword(int id, Map<String, dynamic> data) {
    return _api.put<Map<String, dynamic>>('/api/purchase/suppliers/$id/reset-password', data: data);
  }

  // ==================== 采购申请 ====================

  /// 申请统计 {total, pending, approved, rejected, converted}
  static Future<ApiResponse<Map<String, dynamic>>> requestStatistics() {
    return _api.get<Map<String, dynamic>>('/api/purchase/requests/statistics');
  }

  /// 申请分页列表（status: 0待审核/1已审核/2已驳回/3已转单）
  static Future<ApiResponse<Map<String, dynamic>>> listRequests({
    int pageNum = 1,
    int pageSize = 10,
    String? status,
    String? keyword,
  }) {
    return _api.get<Map<String, dynamic>>('/api/purchase/requests', queryParameters: {
      'pageNum': pageNum,
      'pageSize': pageSize,
      if (status != null && status.isNotEmpty) 'status': status,
      if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
    });
  }

  /// 申请详情（含 detailList 明细）
  static Future<ApiResponse<Map<String, dynamic>>> requestDetail(int id) {
    return _api.get<Map<String, dynamic>>('/api/purchase/requests/$id');
  }

  /// 创建采购申请
  static Future<ApiResponse<Map<String, dynamic>>> createRequest({
    required String productionOrderNo,
    required String priority,
    double estimatedAmount = 0,
    String? remark,
    required List<Map<String, dynamic>> detailList,
  }) {
    return _api.post<Map<String, dynamic>>('/api/purchase/requests', data: {
      'productionOrderNo': productionOrderNo,
      'priority': priority,
      'estimatedAmount': estimatedAmount,
      'remark': remark ?? '',
      'detailList': detailList,
    });
  }

  // ==================== 拆单（申请→按供应商生成订单下发） ====================

  /// 拆单预览：按首选供应商分组，返回 {groups, unassigned, groupCount, unassignedCount, totalItems}
  static Future<ApiResponse<Map<String, dynamic>>> splitPreview(int id) {
    return _api.get<Map<String, dynamic>>('/api/purchase/requests/$id/splitPreview');
  }

  /// 一键自动拆单：按首选供应商生成订单并下发
  static Future<ApiResponse<Map<String, dynamic>>> splitRequest(int id) {
    return _api.post<Map<String, dynamic>>('/api/purchase/requests/$id/split');
  }

  /// 人工指定供应商拆单：assignments 形如 [{supplierId: 1001, itemIds: [1, 2]}]
  static Future<ApiResponse<Map<String, dynamic>>> splitManual(
    int id,
    List<Map<String, dynamic>> assignments,
  ) {
    return _api.post<Map<String, dynamic>>(
      '/api/purchase/requests/$id/splitManual',
      data: {'assignments': assignments},
    );
  }

  /// 供应商下拉选项（拆单分配用）
  static Future<ApiResponse<List<dynamic>>> supplierOptions() {
    return _api.get<List<dynamic>>('/api/purchase/suppliers/options');
  }

  // ==================== 缺料池（缺料待办闭环） ====================

  /// 缺料池分页列表（status: 0待采购 1采购中 2已解决 3已挂起）
  static Future<ApiResponse<Map<String, dynamic>>> shortageList({
    int pageNum = 1,
    int pageSize = 10,
    String? status,
    String? materialName,
  }) {
    return _api.get<Map<String, dynamic>>('/api/purchase/shortagePool/list', queryParameters: {
      'pageNum': pageNum,
      'pageSize': pageSize,
      if (status != null && status.isNotEmpty) 'status': status,
      if (materialName != null && materialName.isNotEmpty)
        'materialName': materialName,
    });
  }

  /// 缺料池概览 {pending, inPurchase, resolved, held, total, pendingQuantity}
  static Future<ApiResponse<Map<String, dynamic>>> shortageSummary() {
    return _api.get<Map<String, dynamic>>('/api/purchase/shortagePool/summary');
  }

  /// 合并缺料生成采购申请单（ids 必传；warehouseId 缺省=所选记录同仓时自动取）
  static Future<ApiResponse<Map<String, dynamic>>> mergeShortage({
    required List<int> ids,
    int? warehouseId,
    String? remark,
  }) {
    return _api.post<Map<String, dynamic>>('/api/purchase/shortagePool/merge', data: {
      'ids': ids,
      if (warehouseId != null) 'warehouseId': warehouseId,
      if (remark != null && remark.isNotEmpty) 'remark': remark,
    });
  }
}
