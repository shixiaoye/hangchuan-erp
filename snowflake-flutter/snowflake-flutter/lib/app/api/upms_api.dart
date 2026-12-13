import '../../common/api/client.dart';
import '../../common/api/api_response.dart';

/// 用户权限 API（→ Go UPMS Service）
class UpmsApi {
  static final _api = ApiClient();

  /// 获取当前用户信息
  static Future<ApiResponse<Map<String, dynamic>>> getUserInfo() {
    return _api.get<Map<String, dynamic>>('/api/upms/system/user/profile');
  }

  /// 修改密码
  static Future<ApiResponse<void>> updatePassword({
    required String oldPassword,
    required String newPassword,
  }) {
    return _api.put('/api/upms/system/user/profile/updatePwd', data: {
      'oldPassword': oldPassword,
      'newPassword': newPassword,
    });
  }

  /// 修改头像（仅当前登录用户）
  static Future<ApiResponse<void>> updateAvatar(String avatarUrl) {
    return _api.put('/api/upms/system/user/profile/avatar',
        data: {'avatar': avatarUrl});
  }
}
