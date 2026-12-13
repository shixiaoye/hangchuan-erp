import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 登录认证 API（→ Go Auth Service）
class AuthApi {
  static final _api = ApiClient();

  /// 获取验证码
  static Future<ApiResponse<Map<String, dynamic>>> getCaptcha() {
    return _api.get<Map<String, dynamic>>('/api/auth/captchaImage');
  }

  /// 登录
  static Future<ApiResponse<Map<String, dynamic>>> login({
    required String username,
    required String password,
    required String code,
    required String uuid,
  }) {
    return _api.post<Map<String, dynamic>>('/api/auth/login', data: {
      'username': username,
      'password': password,
      'code': code,
      'uuid': uuid,
      'app': 'business',
    });
  }

  /// 退出登录
  static Future<ApiResponse<void>> logout() {
    return _api.post('/api/auth/logout');
  }
}
