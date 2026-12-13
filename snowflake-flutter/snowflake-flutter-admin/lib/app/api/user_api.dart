import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 用户 API（→ Go Business Service /users）
class UserApi {
  static final _api = ApiClient();

  /// 获取用户列表（用于指派人员选择）
  static Future<ApiResponse<List<dynamic>>> listUsers() {
    return _api.get<List<dynamic>>('/api/business/users');
  }
}
