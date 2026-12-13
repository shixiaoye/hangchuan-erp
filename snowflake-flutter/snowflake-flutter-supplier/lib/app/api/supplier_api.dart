import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 供应商门户 API（对齐小程序 api/supplierPortal.js）
class SupplierApi {
  static final ApiClient _api = ApiClient();

  /// 获取登录验证码（对齐业务端 /api/auth/captchaImage：返回 {img, uuid}）
  static Future<ApiResponse<Map<String, dynamic>>> getCaptcha() {
    return _api.get<Map<String, dynamic>>('/supplier/captcha');
  }

  /// 供应商登录
  static Future<ApiResponse<Map<String, dynamic>>> supplierLogin({
    required String username,
    required String password,
    required String code,
    required String uuid,
  }) {
    return _api.post<Map<String, dynamic>>('/supplier/login', data: {
      'username': username,
      'password': password,
      'code': code,
      'uuid': uuid,
    });
  }

  /// 供应商微信登录（Flutter 端暂未接入微信 SDK，保留接口定义）
  static Future<ApiResponse<Map<String, dynamic>>> supplierWechatLogin(
      String code) {
    return _api.post<Map<String, dynamic>>('/supplier/wechatLogin', data: {
      'code': code,
    });
  }

  /// 供应商微信绑定账号登录
  static Future<ApiResponse<Map<String, dynamic>>> supplierBindWechat({
    required String username,
    required String password,
    required String code,
  }) {
    return _api.post<Map<String, dynamic>>('/supplier/bindWechat', data: {
      'username': username,
      'password': password,
      'code': code,
    });
  }

  /// 获取当前登录供应商信息
  static Future<ApiResponse<Map<String, dynamic>>> getSupplierInfo() {
    return _api.get<Map<String, dynamic>>('/supplier/getInfo');
  }

  /// 供应商退出登录
  static Future<ApiResponse<void>> supplierLogout() {
    return _api.post<void>('/supplier/logout');
  }

  /// 修改当前登录供应商密码
  static Future<ApiResponse<void>> changePassword({
    required String oldPassword,
    required String newPassword,
  }) {
    return _api.post<void>('/supplier/changePassword', data: {
      'oldPassword': oldPassword,
      'newPassword': newPassword,
    });
  }

  /// 删除（注销）当前登录供应商账号
  static Future<ApiResponse<void>> deleteAccount() {
    return _api.post<void>('/supplier/deleteAccount');
  }

  /// 供应商提交出货单
  static Future<ApiResponse<Map<String, dynamic>>> submitOutbound(
      Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>('/wechat/supplier/outbound/submit',
        data: data);
  }

  /// 查询供应商提交记录列表
  static Future<ApiResponse<Map<String, dynamic>>> getSubmitList({
    int pageNum = 1,
    int pageSize = 10,
    String? status,
    String? statusList,
    String? checkStatus,
    String? replenishStatus,
  }) {
    return _api.get<Map<String, dynamic>>(
      '/wechat/supplier/outbound/list',
      queryParameters: {
        'pageNum': pageNum,
        'pageSize': pageSize,
        if (status != null && status.isNotEmpty) 'status': status,
        if (statusList != null && statusList.isNotEmpty)
          'statusList': statusList,
        if (checkStatus != null && checkStatus.isNotEmpty)
          'checkStatus': checkStatus,
        if (replenishStatus != null && replenishStatus.isNotEmpty)
          'replenishStatus': replenishStatus,
      },
    );
  }

  /// 查询提交记录详情
  static Future<ApiResponse<Map<String, dynamic>>> getSubmitDetail(int id) {
    return _api.get<Map<String, dynamic>>('/wechat/supplier/outbound/$id');
  }

  /// 删除提交记录
  static Future<ApiResponse<void>> deleteSubmit(int id) {
    return _api.delete<void>('/wechat/supplier/outbound/$id');
  }

  /// 查询提交记录操作日志
  static Future<ApiResponse<List<dynamic>>> getSubmitLogs(int submitId) {
    return _api.get<List<dynamic>>(
        '/wechat/supplier/outbound/log/$submitId');
  }

  /// 获取仓库选项列表
  static Future<ApiResponse<List<dynamic>>> getWarehouseOptions() {
    return _api.get<List<dynamic>>('/wechat/warehouse/list');
  }

  /// 获取物料分类列表
  static Future<ApiResponse<List<dynamic>>> getMaterialCategoryOptions() {
    return _api.get<List<dynamic>>('/wechat/materialCategory/list');
  }

  /// 查询有差异的送货单列表
  static Future<ApiResponse<List<dynamic>>> getDiscrepancyList(
      int supplierId) {
    return _api.get<List<dynamic>>(
      '/wechat/supplier/outbound/discrepancy/list',
      queryParameters: {'supplierId': supplierId},
    );
  }

  /// 查询差异送货单数量
  static Future<ApiResponse<Map<String, dynamic>>> getDiscrepancyCount(
      int supplierId) {
    return _api.get<Map<String, dynamic>>(
      '/wechat/supplier/outbound/discrepancy/count',
      queryParameters: {'supplierId': supplierId},
    );
  }

  /// 查询可捎带补发的差异单列表（未处理差异，供下次发货捎带）
  static Future<ApiResponse<List<dynamic>>> getAvailableDiscrepancies() {
    return _api.get<List<dynamic>>(
      '/wechat/supplier/outbound/discrepancy/available',
    );
  }

  /// 供应商对差异送货单发起补发
  static Future<ApiResponse<Map<String, dynamic>>> replenishOutbound(
      Map<String, dynamic> data) {
    return _api.post<Map<String, dynamic>>(
        '/wechat/supplier/outbound/replenish',
        data: data);
  }

  /// 查询供应商待补发的差异送货单列表
  static Future<ApiResponse<List<dynamic>>> getReplenishList(int supplierId) {
    return _api.get<List<dynamic>>(
      '/wechat/supplier/outbound/replenish/list',
      queryParameters: {'supplierId': supplierId},
    );
  }

  /// 查询供应商待补发差异送货单数量
  static Future<ApiResponse<Map<String, dynamic>>> getReplenishCount(
      int supplierId) {
    return _api.get<Map<String, dynamic>>(
      '/wechat/supplier/outbound/replenish/count',
      queryParameters: {'supplierId': supplierId},
    );
  }

  /// 根据原差异单ID查询补发单列表
  static Future<ApiResponse<List<dynamic>>> getReplenishByParentId(
      int parentSubmitId) {
    return _api.get<List<dynamic>>(
        '/wechat/supplier/outbound/replenish/$parentSubmitId');
  }

  /// 供应商对差异送货单申请核销（免补发，等待仓库确认）
  /// [writeOffType]：1损坏 2规格不符 3已协商免补发
  static Future<ApiResponse<Map<String, dynamic>>> applyWriteOff(
      int submitId,
      {required String writeOffType,
      String writeOffRemark = ''}) {
    return _api.post<Map<String, dynamic>>(
        '/wechat/supplier/outbound/write-off/apply',
        data: {
          'submitId': submitId,
          'writeOffType': writeOffType,
          'writeOffRemark': writeOffRemark,
        });
  }

  /// 查询本供应商的采购订单列表
  static Future<ApiResponse<Map<String, dynamic>>> getMyPurchaseOrderList({
    int pageNum = 1,
    int pageSize = 10,
    String? status,
    String? searchValue,
  }) {
    return _api.get<Map<String, dynamic>>(
      '/wechat/supplier/purchaseOrder/myList',
      queryParameters: {
        'pageNum': pageNum,
        'pageSize': pageSize,
        if (status != null && status.isNotEmpty) 'status': status,
        if (searchValue != null && searchValue.isNotEmpty)
          'searchValue': searchValue,
      },
    );
  }

  /// 查询本供应商的采购订单详情（含明细）
  static Future<ApiResponse<Map<String, dynamic>>> getMyPurchaseOrderDetail(
      int id) {
    return _api.get<Map<String, dynamic>>('/wechat/supplier/purchaseOrder/$id');
  }

  /// 查询本供应商待发货订单数量（首页徽标用）
  static Future<ApiResponse<Map<String, dynamic>>>
      getMyPurchaseOrderPendingCount() {
    return _api
        .get<Map<String, dynamic>>('/wechat/supplier/purchaseOrder/pendingCount');
  }

  // ==================== OCR 识别（对齐 api/ocr.js） ====================

  /// 提交 OCR 识别任务（供应商 Token 显式指定，对齐 useSupplierToken）
  static Future<ApiResponse<Map<String, dynamic>>> submitOcrTask(
      String imageUrl) {
    return _api.post<Map<String, dynamic>>('/wechat/ocr/submit', data: {
      'imageUrl': imageUrl,
    });
  }

  /// 查询 OCR 任务结果
  static Future<ApiResponse<Map<String, dynamic>>> queryOcrTask(
      String taskId) {
    return _api.get<Map<String, dynamic>>('/wechat/ocr/query/$taskId');
  }
}
