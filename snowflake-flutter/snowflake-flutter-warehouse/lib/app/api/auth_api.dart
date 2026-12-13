import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 登录认证 API（→ Go Auth Service via Gateway）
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
      'app': 'warehouse',
    });
  }

  /// 退出登录
  static Future<ApiResponse<void>> logout() {
    return _api.post('/api/auth/logout');
  }

  /// 获取当前用户信息（profile 接口返回 data.user.userId，供极光推送绑定别名）
  static Future<ApiResponse<Map<String, dynamic>>> getUserInfo() {
    return _api.get<Map<String, dynamic>>('/api/upms/system/user/profile');
  }

  /// 修改密码（→ Upms Service via Gateway，对齐小程序 updatePassword）
  static Future<ApiResponse<void>> updatePassword({
    required String oldPassword,
    required String newPassword,
  }) {
    return _api.put<void>('/api/upms/system/user/profile/updatePwd', data: {
      'oldPassword': oldPassword,
      'newPassword': newPassword,
    });
  }
}
