import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 仓库管理 API（→ Go Warehouse Service /api/warehouse/*）
class WarehouseApi {
  static final _api = ApiClient();

  // ==================== 仓库 ====================

  /// 获取仓库列表（全量）
  static Future<ApiResponse<List<dynamic>>> listWarehouses() {
    return _api.get<List<dynamic>>('/api/warehouse/list');
  }

  /// 仓库树形结构
  static Future<ApiResponse<List<dynamic>>> warehouseTree() {
    return _api.get<List<dynamic>>('/api/warehouse/tree');
  }

  /// 仓库分页
  static Future<ApiResponse<Map<String, dynamic>>> pageWarehouses({
    int pageNum = 1,
    int pageSize = 10,
    String? keyword,
  }) {
    final params = <String, dynamic>{'pageNum': pageNum, 'pageSize': pageSize};
    if (keyword != null && keyword.isNotEmpty) params['keyword'] = keyword;
    return _api.get<Map<String, dynamic>>('/api/warehouse/page', queryParameters: params);
  }

  /// 仓库详情
  static Future<ApiResponse<Map<String, dynamic>>> getWarehouse(int id) {
    return _api.get<Map<String, dynamic>>('/api/warehouse/$id');
  }

  // ==================== 库存 ====================

  /// 库存统计（物料种类、总量、预警数）
  static Future<ApiResponse<Map<String, dynamic>>> inventoryStats() {
    return _api.get<Map<String, dynamic>>('/api/warehouse/inventory/stats');
  }

  /// 库存预警列表
  static Future<ApiResponse<List<dynamic>>> inventoryWarning({int threshold = 10}) {
    return _api.get<List<dynamic>>('/api/warehouse/inventory/warning',
        queryParameters: {'threshold': threshold});
  }

  /// 库存列表（分页+搜索+仓库筛选）
  static Future<ApiResponse<Map<String, dynamic>>> listInventory({
    int pageNum = 1,
    int pageSize = 10,
    String? whId,
    String? keyword,
  }) {
    final params = <String, dynamic>{
      'pageNum': pageNum,
      'pageSize': pageSize,
    };
    if (whId != null && whId.isNotEmpty) params['whId'] = whId;
    if (keyword != null && keyword.isNotEmpty) params['keyword'] = keyword;
    return _api.get<Map<String, dynamic>>('/api/warehouse/inventory',
        queryParameters: params);
  }

  /// 按仓库查库存
  static Future<ApiResponse<List<dynamic>>> inventoryByWarehouse(int whId) {
    return _api.get<List<dynamic>>('/api/warehouse/inventory/by-warehouse/$whId');
  }

  /// 按物料查库存（该物料在所有仓库的库存 → Go t_material_stock）
  static Future<ApiResponse<List<dynamic>>> inventoryByMaterial(int materialId) {
    return _api.get<List<dynamic>>('/api/warehouse/inventory/by-material/$materialId');
  }

  /// 库存校验（是否充足）
  static Future<ApiResponse<Map<String, dynamic>>> checkStock({
    required int materialId,
    required int whId,
    required double quantity,
  }) {
    return _api.get<Map<String, dynamic>>('/api/warehouse/inventory/check',
        queryParameters: {
          'materialId': materialId,
          'whId': whId,
          'quantity': quantity,
        });
  }

  /// 零库存列表
  static Future<ApiResponse<List<dynamic>>> zeroInventory() {
    return _api.get<List<dynamic>>('/api/warehouse/inventory/zero');
  }

  // ==================== 物料主数据（→ Go Material Service /api/material/*） ====================

  /// 物料分页列表（keyword 搜名称/编码，categoryId 分类过滤）
  static Future<ApiResponse<Map<String, dynamic>>> listMaterials({
    int pageNum = 1,
    int pageSize = 20,
    String? keyword,
    String? categoryId,
  }) {
    final params = <String, dynamic>{'pageNum': pageNum, 'pageSize': pageSize};
    if (keyword != null && keyword.isNotEmpty) params['keyword'] = keyword;
    if (categoryId != null && categoryId.isNotEmpty) params['categoryId'] = categoryId;
    return _api.get<Map<String, dynamic>>('/api/material/list', queryParameters: params);
  }

  /// 物料分类列表
  static Future<ApiResponse<List<dynamic>>> materialCategories() {
    return _api.get<List<dynamic>>('/api/material/categories');
  }

  // ==================== 出入库记录 ====================

  /// 出入库记录列表
  static Future<ApiResponse<Map<String, dynamic>>> listRecords({
    int pageNum = 1,
    int pageSize = 10,
    String? recordType, // 1=入库 2=出库 空=全部
    String? keyword,
  }) {
    final params = <String, dynamic>{
      'pageNum': pageNum,
      'pageSize': pageSize,
    };
    if (recordType != null) params['recordType'] = recordType;
    if (keyword != null && keyword.isNotEmpty) params['keyword'] = keyword;
    return _api.get<Map<String, dynamic>>('/api/warehouse/records',
        queryParameters: params);
  }

  /// 出入库统计
  static Future<ApiResponse<Map<String, dynamic>>> recordsStats({String? recordType}) {
    final params = <String, dynamic>{};
    if (recordType != null) params['recordType'] = recordType;
    return _api.get<Map<String, dynamic>>('/api/warehouse/records/stats',
        queryParameters: params);
  }

  // ==================== 库存盘点 ====================

  /// 盘点列表
  static Future<ApiResponse<Map<String, dynamic>>> listChecks({
    int pageNum = 1,
    int pageSize = 10,
    String? whId,
    String? status,
    String? keyword,
  }) {
    final params = <String, dynamic>{
      'pageNum': pageNum,
      'pageSize': pageSize,
    };
    if (whId != null && whId.isNotEmpty) params['whId'] = whId;
    if (status != null && status.isNotEmpty) params['status'] = status;
    if (keyword != null && keyword.isNotEmpty) params['keyword'] = keyword;
    return _api.get<Map<String, dynamic>>('/api/warehouse/check/list',
        queryParameters: params);
  }

  /// 盘点统计
  static Future<ApiResponse<Map<String, dynamic>>> checkStats() {
    return _api.get<Map<String, dynamic>>('/api/warehouse/check/stats');
  }

  /// 待盘点任务（盘点中列表）
  static Future<ApiResponse<List<dynamic>>> pendingChecks() {
    return _api.get<List<dynamic>>('/api/warehouse/check/pending');
  }

  /// 生成盘点单（按仓库从库存生成明细）
  static Future<ApiResponse<Map<String, dynamic>>> generateCheck({
    required int whId,
    String checkType = '0', // 0全盘 1抽盘 2循环盘点
    String checker = '',
  }) {
    return _api.post<Map<String, dynamic>>('/api/warehouse/check/generate',
        data: {'whId': whId, 'checkType': checkType, 'checker': checker});
  }

  /// 盘点详情（含明细+日志）
  static Future<ApiResponse<Map<String, dynamic>>> getCheck(int id) {
    return _api.get<Map<String, dynamic>>('/api/warehouse/check/$id');
  }

  /// 开始盘点（状态 0→1）
  static Future<ApiResponse<dynamic>> startCheck(int id, {String checkerName = ''}) {
    return _api.post<dynamic>('/api/warehouse/check/start/$id',
        data: {'checkerName': checkerName});
  }

  /// 完成盘点（状态 1→2，提交实盘数量）
  static Future<ApiResponse<dynamic>> completeCheck({
    required int id,
    required List<Map<String, dynamic>> detailList,
  }) {
    return _api.post<dynamic>('/api/warehouse/check/complete',
        data: {'id': id, 'detailList': detailList});
  }

  /// 审核盘点（状态 2→3，按差异调整库存）
  static Future<ApiResponse<dynamic>> reviewCheck(int id,
      {String remark = '', String reviewer = ''}) {
    return _api.post<dynamic>('/api/warehouse/check/review/$id',
        data: {'remark': remark, 'reviewer': reviewer});
  }

  /// 取消盘点
  static Future<ApiResponse<dynamic>> cancelCheck(int id,
      {String reason = '', String operator = ''}) {
    return _api.post<dynamic>('/api/warehouse/check/cancel/$id',
        data: {'reason': reason, 'operator': operator});
  }

  /// 盘点操作日志
  static Future<ApiResponse<List<dynamic>>> checkLogs(int id) {
    return _api.get<List<dynamic>>('/api/warehouse/check/logs/$id');
  }

  // ==================== 出库单 ====================

  /// 出库单列表
  static Future<ApiResponse<Map<String, dynamic>>> listOutbounds({
    int pageNum = 1,
    int pageSize = 10,
    String? whId,
    String? status,
    String? outboundType,
    String? keyword,
  }) {
    final params = <String, dynamic>{
      'pageNum': pageNum,
      'pageSize': pageSize,
    };
    if (whId != null && whId.isNotEmpty) params['whId'] = whId;
    if (status != null && status.isNotEmpty) params['status'] = status;
    if (outboundType != null && outboundType.isNotEmpty) params['outboundType'] = outboundType;
    if (keyword != null && keyword.isNotEmpty) params['keyword'] = keyword;
    return _api.get<Map<String, dynamic>>('/api/warehouse/outbound/list',
        queryParameters: params);
  }

  /// 出库单统计
  static Future<ApiResponse<Map<String, dynamic>>> outboundStats() {
    return _api.get<Map<String, dynamic>>('/api/warehouse/outbound/stats');
  }

  /// 待审核出库单
  static Future<ApiResponse<List<dynamic>>> pendingOutbounds() {
    return _api.get<List<dynamic>>('/api/warehouse/outbound/pending');
  }

  /// 创建出库单（状态=0待审核）
  static Future<ApiResponse<dynamic>> createOutbound({
    required int whId,
    String whName = '',
    String outboundType = '0',
    String applicantName = '',
    String remark = '',
    required List<Map<String, dynamic>> details,
  }) {
    return _api.post<dynamic>('/api/warehouse/outbound',
        data: {
          'whId': whId,
          'whName': whName,
          'outboundType': outboundType,
          'applicantName': applicantName,
          'remark': remark,
          'detailList': details,
        });
  }

  /// 出库单详情（含明细+日志）
  static Future<ApiResponse<Map<String, dynamic>>> getOutbound(int id) {
    return _api.get<Map<String, dynamic>>('/api/warehouse/outbound/$id');
  }

  /// 出库单日志
  static Future<ApiResponse<List<dynamic>>> outboundLogs(int id) {
    return _api.get<List<dynamic>>('/api/warehouse/outbound/logs/$id');
  }

  /// 审核出库单（pass=true 通过 → 1；false 驳回 → 9）
  static Future<ApiResponse<dynamic>> reviewOutbound(int id,
      {required bool pass, String reviewer = '', String remark = ''}) {
    return _api.post<dynamic>('/api/warehouse/outbound/review/$id',
        data: {'pass': pass, 'reviewer': reviewer, 'remark': remark});
  }

  /// 确认出库（状态 1→2，扣减库存）
  static Future<ApiResponse<dynamic>> confirmOutbound(int id,
      {String outboundPerson = '', String remark = ''}) {
    return _api.post<dynamic>('/api/warehouse/outbound/confirm/$id',
        data: {'outboundPerson': outboundPerson, 'remark': remark});
  }

  /// 取消出库单
  static Future<ApiResponse<dynamic>> cancelOutbound(int id,
      {String reason = '', String operator = ''}) {
    return _api.post<dynamic>('/api/warehouse/outbound/cancel/$id',
        data: {'reason': reason, 'operator': operator});
  }

  // ==================== 领料单 ====================

  /// 领料单列表
  static Future<ApiResponse<Map<String, dynamic>>> listRequisitions({
    int pageNum = 1,
    int pageSize = 10,
    String? whId,
    String? status,
    String? keyword,
  }) {
    final params = <String, dynamic>{
      'pageNum': pageNum,
      'pageSize': pageSize,
    };
    if (whId != null && whId.isNotEmpty) params['whId'] = whId;
    if (status != null && status.isNotEmpty) params['status'] = status;
    if (keyword != null && keyword.isNotEmpty) params['keyword'] = keyword;
    return _api.get<Map<String, dynamic>>('/api/warehouse/requisition/list',
        queryParameters: params);
  }

  /// 领料单统计
  static Future<ApiResponse<Map<String, dynamic>>> requisitionStats() {
    return _api.get<Map<String, dynamic>>('/api/warehouse/requisition/stats');
  }

  /// 待审核领料单
  static Future<ApiResponse<List<dynamic>>> pendingRequisitions() {
    return _api.get<List<dynamic>>('/api/warehouse/requisition/pending');
  }

  /// 创建领料单（状态=0待审核）
  static Future<ApiResponse<dynamic>> createRequisition({
    required int whId,
    String whName = '',
    String applicantName = '',
    String purpose = '',
    String productionOrderNo = '',
    String remark = '',
    required List<Map<String, dynamic>> details,
  }) {
    return _api.post<dynamic>('/api/warehouse/requisition',
        data: {
          'whId': whId,
          'whName': whName,
          'applicantName': applicantName,
          'purpose': purpose,
          'productionOrderNo': productionOrderNo,
          'remark': remark,
          'detailList': details,
        });
  }

  /// 领料单详情（含明细+日志）
  static Future<ApiResponse<Map<String, dynamic>>> getRequisition(int id) {
    return _api.get<Map<String, dynamic>>('/api/warehouse/requisition/$id');
  }

  /// 领料单日志
  static Future<ApiResponse<List<dynamic>>> requisitionLogs(int id) {
    return _api.get<List<dynamic>>('/api/warehouse/requisition/logs/$id');
  }

  /// 审核领料单（pass=true 通过 → 1；false 驳回 → 2）
  static Future<ApiResponse<dynamic>> reviewRequisition(int id,
      {required bool pass, String reviewer = '', String remark = ''}) {
    return _api.post<dynamic>('/api/warehouse/requisition/review/$id',
        data: {'pass': pass, 'reviewer': reviewer, 'remark': remark});
  }

  /// 确认领料（状态 1→3，扣减库存）
  static Future<ApiResponse<dynamic>> confirmPick(int id,
      {String pickPerson = '', String remark = ''}) {
    return _api.post<dynamic>('/api/warehouse/requisition/confirm-pick/$id',
        data: {'pickPerson': pickPerson, 'remark': remark});
  }

  /// 完成领料单（状态 3→4）
  static Future<ApiResponse<dynamic>> completeRequisition(int id) {
    return _api.post<dynamic>('/api/warehouse/requisition/complete/$id');
  }

  /// 取消领料单
  static Future<ApiResponse<dynamic>> cancelRequisition(int id,
      {String reason = '', String operator = ''}) {
    return _api.post<dynamic>('/api/warehouse/requisition/cancel/$id',
        data: {'reason': reason, 'operator': operator});
  }

  // ==================== 入库单 ====================

  /// 入库单列表
  static Future<ApiResponse<Map<String, dynamic>>> listInbounds({
    int pageNum = 1,
    int pageSize = 10,
    String? whId,
    String? status,
    String? inboundType,
    String? keyword,
  }) {
    final params = <String, dynamic>{
      'pageNum': pageNum,
      'pageSize': pageSize,
    };
    if (whId != null && whId.isNotEmpty) params['whId'] = whId;
    if (status != null && status.isNotEmpty) params['status'] = status;
    if (inboundType != null && inboundType.isNotEmpty) params['inboundType'] = inboundType;
    if (keyword != null && keyword.isNotEmpty) params['keyword'] = keyword;
    return _api.get<Map<String, dynamic>>('/api/warehouse/inbound/list',
        queryParameters: params);
  }

  /// 入库单统计
  static Future<ApiResponse<Map<String, dynamic>>> inboundStats() {
    return _api.get<Map<String, dynamic>>('/api/warehouse/inbound/stats');
  }

  /// 待审核入库单
  static Future<ApiResponse<List<dynamic>>> pendingInbounds() {
    return _api.get<List<dynamic>>('/api/warehouse/inbound/pending');
  }

  /// 入库单详情（含明细+日志）
  static Future<ApiResponse<Map<String, dynamic>>> getInbound(int id) {
    return _api.get<Map<String, dynamic>>('/api/warehouse/inbound/$id');
  }

  /// 手动入库（直接入库，状态=2）
  static Future<ApiResponse<dynamic>> manualInbound({
    required int whId,
    required List<Map<String, dynamic>> details,
    String keeperName = '',
    String remark = '',
  }) {
    return _api.post<dynamic>('/api/warehouse/inbound/manual',
        data: {
          'whId': whId,
          // 后端 WhInboundOrder 只认 detailList，字段名写成 details 会被直接判“明细不能为空”
          'detailList': details,
          'keeperName': keeperName,
          'remark': remark,
        });
  }

  /// 审核入库单（pass=true 通过 → 1；false 驳回 → 9）
  static Future<ApiResponse<dynamic>> reviewInbound(int id,
      {required bool pass, String reviewer = '', String remark = ''}) {
    return _api.post<dynamic>('/api/warehouse/inbound/review/$id',
        data: {'pass': pass, 'reviewer': reviewer, 'remark': remark});
  }

  /// 确认入库（状态 1→2，加库存）
  static Future<ApiResponse<dynamic>> confirmInbound(int id,
      {String keeperName = '', String remark = ''}) {
    return _api.post<dynamic>('/api/warehouse/inbound/confirm/$id',
        data: {'keeperName': keeperName, 'remark': remark});
  }

  /// 取消入库单
  static Future<ApiResponse<dynamic>> cancelInbound(int id,
      {String reason = '', String operator = ''}) {
    return _api.post<dynamic>('/api/warehouse/inbound/cancel/$id',
        data: {'reason': reason, 'operator': operator});
  }

  // ==================== 供应商送货单 ====================

  /// 送货单列表
  /// [deliveryStatus]：pending(待收货 0/1/2) / received(已收货 3) / discrepancy(有差异 4)
  static Future<ApiResponse<Map<String, dynamic>>> listSubmits({
    int pageNum = 1,
    int pageSize = 10,
    String? status,
    String? deliveryStatus,
    String? supplierName,
    String? keyword,
  }) {
    final params = <String, dynamic>{
      'pageNum': pageNum,
      'pageSize': pageSize,
    };
    if (status != null && status.isNotEmpty) params['status'] = status;
    if (deliveryStatus != null && deliveryStatus.isNotEmpty) params['deliveryStatus'] = deliveryStatus;
    if (supplierName != null && supplierName.isNotEmpty) params['supplierName'] = supplierName;
    if (keyword != null && keyword.isNotEmpty) params['keyword'] = keyword;
    return _api.get<Map<String, dynamic>>('/api/warehouse/submit/list',
        queryParameters: params);
  }

  /// 待收货送货单数量（列表 tab badge）
  static Future<ApiResponse<Map<String, dynamic>>> submitPendingCount() {
    return _api.get<Map<String, dynamic>>('/api/warehouse/submit/pending/count');
  }

  /// 送货单统计
  static Future<ApiResponse<Map<String, dynamic>>> submitStats() {
    return _api.get<Map<String, dynamic>>('/api/warehouse/submit/stats');
  }

  /// 待确认送货单
  static Future<ApiResponse<List<dynamic>>> pendingSubmits() {
    return _api.get<List<dynamic>>('/api/warehouse/submit/pending');
  }

  /// 送货单详情（含明细+日志）
  static Future<ApiResponse<Map<String, dynamic>>> getSubmit(int id) {
    return _api.get<Map<String, dynamic>>('/api/warehouse/submit/$id');
  }

  /// 送货单日志
  static Future<ApiResponse<List<dynamic>>> submitLogs(int id) {
    return _api.get<List<dynamic>>('/api/warehouse/submit/logs/$id');
  }

  /// 确认送货到货（0→1，仓库确认到货）
  /// [whId] 收货仓库：供应商提交时不采集仓库，送货单可能未指定，
  /// 由仓库管理员在确认到货这一步指定（后端会校验并回写单据）
  static Future<ApiResponse<dynamic>> confirmSubmit(int id,
      {String operator = '', String remark = '', int whId = 0}) {
    return _api.post<dynamic>('/api/warehouse/submit/confirm/$id',
        data: {'operator': operator, 'remark': remark, 'whId': whId});
  }

  /// 审核送货单（pass=true 通过 → 2；false 驳回 → 9）
  static Future<ApiResponse<dynamic>> reviewSubmit(int id,
      {required bool pass, String reviewer = '', String remark = ''}) {
    return _api.post<dynamic>('/api/warehouse/submit/review/$id',
        data: {'pass': pass, 'reviewer': reviewer, 'remark': remark});
  }

  /// 确认入库（状态 2→3，生成入库单+加库存；实收差异 → 4；差异确认 → 3）
  /// receiptQty: detailId → 实收数量，不传则默认全收
  /// unitWeight: detailId → 单重(kg)，不传则用送货单明细带出的理论单重
  /// totalWeight: detailId → 总重(kg)，不传则按 单重×实收数量 计算
  static Future<ApiResponse<dynamic>> confirmSubmitInbound(int id,
      {String keeperName = '', String remark = '', Map<int, double>? receiptQty,
      Map<int, double>? qualifiedQty, Map<int, String>? unqualifiedReasons,
      Map<int, double>? unitWeight, Map<int, double>? totalWeight,
      String qualityInspector = ''}) {
    return _api.post<dynamic>('/api/warehouse/submit/confirm-inbound/$id', data: {
      'keeper': keeperName,
      'remark': remark,
      'qualityInspector': qualityInspector,
      // JSON 对象键必须是 String，int 键需转字符串 （后端 map[int64] 可自动解析）
      if (receiptQty != null && receiptQty.isNotEmpty)
        'receiptQty': receiptQty.map((k, v) => MapEntry(k.toString(), v)),
      if (qualifiedQty != null && qualifiedQty.isNotEmpty)
        'qualifiedQty': qualifiedQty.map((k, v) => MapEntry(k.toString(), v)),
      if (unqualifiedReasons != null && unqualifiedReasons.isNotEmpty)
        'unqualifiedReasons':
            unqualifiedReasons.map((k, v) => MapEntry(k.toString(), v)),
      if (unitWeight != null && unitWeight.isNotEmpty)
        'unitWeight': unitWeight.map((k, v) => MapEntry(k.toString(), v)),
      if (totalWeight != null && totalWeight.isNotEmpty)
        'totalWeight': totalWeight.map((k, v) => MapEntry(k.toString(), v)),
    });
  }

  /// 确认差异核销（供应商已申请 replenishStatus=3 → 4，差异关闭 4→3）
  static Future<ApiResponse<dynamic>> confirmWriteOff(int id,
      {String operator = '', String remark = ''}) {
    return _api.post<dynamic>('/api/warehouse/submit/write-off/confirm/$id',
        data: {'operator': operator, 'remark': remark});
  }
}
