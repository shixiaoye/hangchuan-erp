import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 收支统计 API（→ Go Business Service，管理端）
class FinanceApi {
  static final _api = ApiClient();

  /// 收入统计（合同维度）：当月汇总 + 近 12 个月趋势
  /// 返回: {contractCount, contractAmount, paidAmount, unpaidAmount, trend:[{month, contractCount, contractAmount, paidAmount, unpaidAmount}]}
  static Future<ApiResponse<Map<String, dynamic>>> stats() {
    return _api.get<Map<String, dynamic>>('/api/business/finance/stats');
  }
}
