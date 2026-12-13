import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 生产端 API（→ Go Production Service via Gateway，前缀 /api/production）
class ProductionApi {
  static final _api = ApiClient();

  // ==================== 生产订单 ====================

  /// 订单列表（status / statusIn / searchValue + 分页）
  static Future<ApiResponse<Map<String, dynamic>>> listOrders({
    int pageNum = 1,
    int pageSize = 10,
    String? status,
    String? statusIn,
    String? searchValue,
  }) {
    return _api.get<Map<String, dynamic>>('/api/production/orders', queryParameters: {
      'pageNum': pageNum,
      'pageSize': pageSize,
      if (status != null && status.isNotEmpty) 'status': status,
      if (statusIn != null && statusIn.isNotEmpty) 'statusIn': statusIn,
      if (searchValue != null && searchValue.isNotEmpty) 'searchValue': searchValue,
    });
  }

  /// 订单详情
  static Future<ApiResponse<Map<String, dynamic>>> getOrder(int id) {
    return _api.get<Map<String, dynamic>>('/api/production/orders/$id');
  }

  /// 订单 BOM 构件汇总（总件数/理论总重，生产数量与进度口径）
  static Future<ApiResponse<Map<String, dynamic>>> orderBomStats(int id) {
    return _api.get<Map<String, dynamic>>('/api/production/orders/$id/bom-stats');
  }

  /// 订单统计（待生产/生产中/已完成）
  static Future<ApiResponse<Map<String, dynamic>>> orderStatistics() {
    return _api.get<Map<String, dynamic>>('/api/production/orders/statistics');
  }

  /// 生成订单号
  static Future<ApiResponse<Map<String, dynamic>>> generateOrderNo() {
    return _api.get<Map<String, dynamic>>('/api/production/orders/generateNo');
  }

  /// 进行中的订单（status=4）
  static Future<ApiResponse<List<dynamic>>> inProgressOrders() {
    return _api.get<List<dynamic>>('/api/production/orders/inProgress');
  }

  /// 我的订单（production_manager_id 过滤）
  static Future<ApiResponse<Map<String, dynamic>>> myOrders({
    int pageNum = 1,
    int pageSize = 10,
    String? status,
  }) {
    return _api.get<Map<String, dynamic>>('/api/production/orders/myOrders', queryParameters: {
      'pageNum': pageNum,
      'pageSize': pageSize,
      if (status != null && status.isNotEmpty) 'status': status,
    });
  }

  /// 创建订单
  static Future<ApiResponse<Map<String, dynamic>>> createOrder(Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/api/production/orders', data: data);
  }

  /// 更新订单
  static Future<ApiResponse<void>> updateOrder(int id, Map<String, dynamic> data) {
    return _api.put<void>('/api/production/orders/$id', data: data);
  }

  /// 确认接收订单（status -> 2）
  static Future<ApiResponse<void>> confirmOrder(int id) {
    return _api.post<void>('/api/production/orders/$id/confirm');
  }

  /// 取消订单（-> 9）
  static Future<ApiResponse<void>> cancelOrder(int id, {String remark = ''}) {
    return _api.post<void>('/api/production/orders/$id/cancel', data: {'remark': remark});
  }

  /// 更新生产进度
  static Future<ApiResponse<Map<String, dynamic>>> updateProgress(
    int id, {
    required double completedQuantity,
  }) {
    return _api.post<Map<String, dynamic>>('/api/production/orders/$id/progress', data: {
      'completedQuantity': completedQuantity,
    });
  }

  // ==================== 构件 ====================

  /// 订单关联构件列表（statusFilter: ALL / NOT_INBOUND / WAREHOUSED / SHIPPED / 具体状态）
  static Future<ApiResponse<List<dynamic>>> orderComponents(
    int orderId, {
    String statusFilter = 'ALL',
    String? keyword,
  }) {
    return _api.get<List<dynamic>>('/api/production/orders/$orderId/components', queryParameters: {
      'statusFilter': statusFilter,
      if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
    });
  }

  /// 构件详情 + 流转历史
  static Future<ApiResponse<Map<String, dynamic>>> componentDetail(int detailId) {
    return _api.get<Map<String, dynamic>>('/api/production/orders/component/$detailId');
  }

  /// 构件返工登记
  static Future<ApiResponse<Map<String, dynamic>>> reworkComponent(
    int detailId, {
    required String remark,
  }) {
    return _api.post<Map<String, dynamic>>(
      '/api/production/orders/component/$detailId/rework',
      data: {'remark': remark},
    );
  }

  // ==================== BOM 清单 ====================

  /// BOM 列表（bomNo / status / productionOrderNo / searchValue 过滤，Go 端不分页返回数组）
  static Future<ApiResponse<List<dynamic>>> listBoms({
    String? status,
    String? searchValue,
  }) {
    return _api.get<List<dynamic>>('/api/production/boms', queryParameters: {
      if (status != null && status.isNotEmpty) 'status': status,
      if (searchValue != null && searchValue.isNotEmpty) 'searchValue': searchValue,
    });
  }

  /// BOM 详情（含明细）
  static Future<ApiResponse<Map<String, dynamic>>> getBom(int id) {
    return _api.get<Map<String, dynamic>>('/api/production/boms/$id');
  }

  /// BOM 统计（草稿/待审核/已审核/已驳回）
  static Future<ApiResponse<Map<String, dynamic>>> bomStatistics() {
    return _api.get<Map<String, dynamic>>('/api/production/boms/statistics');
  }

  // ==================== 一键提料 ====================

  /// 仓库列表（经 Gateway 转发到 Go warehouse 服务）
  static Future<ApiResponse<List<dynamic>>> listWarehouses() {
    return _api.get<List<dynamic>>('/api/warehouse/list');
  }

  /// 生产入库（按合同构件清单勾支数）— 经 Gateway 转发到 Go warehouse 服务
  ///
  /// [items] 元素：{"bomDetailId": 1, "quantity": 3}（quantity 为支数，>0）；
  /// 理论吨由服务端按 Σ(构件单重 × 支数) 派生，前端不传吨；支持同一构件分批入库。
  /// 提交后生成入库单（status=0 待审核），由仓库审核确认后生效。
  static Future<ApiResponse<Map<String, dynamic>>> createProductionInbound({
    required int orderId,
    required int warehouseId,
    required List<Map<String, dynamic>> items,
    String? remark,
  }) {
    return _api.post<Map<String, dynamic>>(
      '/api/warehouse/inbound/production',
      data: {
        'productionOrderId': orderId,
        'warehouseId': warehouseId,
        'items': items,
        if (remark != null && remark.isNotEmpty) 'remark': remark,
      },
    );
  }

  /// 生成提料单（订单原料行 → 物料汇总 → 提料单 + 库存校验 + 缺料池 + 自动采购申请）
  /// [bomDetailIds] 指定要领的 BOM 原料行明细；[items] 按吨领料逐行覆盖领用量
  /// items 元素: {"bomDetailId": 1, "tons": 2.5}（tons<=0/不传 保持 BOM 理论需求量）
  static Future<ApiResponse<Map<String, dynamic>>> generateRequisition({
    required int orderId,
    required int warehouseId,
    List<int>? bomDetailIds,
    List<Map<String, dynamic>>? items,
  }) {
    return _api.post<Map<String, dynamic>>(
      '/api/production/orders/generateRequisition',
      data: {
        'orderId': orderId,
        'warehouseId': warehouseId,
        if (bomDetailIds != null && bomDetailIds.isNotEmpty) 'bomDetailIds': bomDetailIds,
        if (items != null && items.isNotEmpty) 'items': items,
      },
    );
  }

  /// 订单原料行清单（按吨领料页初始化：理论需求/总重 + 指定仓库可用库存）
  static Future<ApiResponse<List<dynamic>>> orderMaterials(
    int orderId, {
    int warehouseId = 0,
  }) {
    return _api.get<List<dynamic>>('/api/production/orders/$orderId/materials', queryParameters: {
      if (warehouseId > 0) 'warehouseId': warehouseId,
    });
  }
}
