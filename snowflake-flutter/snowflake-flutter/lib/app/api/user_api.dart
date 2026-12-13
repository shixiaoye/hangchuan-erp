import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 用户 API（→ Go Business Service /users）
class UserApi {
  static final _api = ApiClient();

  /// 获取用户列表（用于指派人员选择）
  /// [app] 只返回能登录该端的人（含管理员），如 'business'；不传则不过滤
  static Future<ApiResponse<List<dynamic>>> listUsers({String? app}) {
    final query = (app == null || app.isEmpty) ? '' : '?app=$app';
    return _api.get<List<dynamic>>('/api/business/users$query');
  }
}
