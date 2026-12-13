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
    return _api.post('/api/upms/user/updatePwd', data: {
      'oldPassword': oldPassword,
      'newPassword': newPassword,
    });
  }

  /// 获取用户列表（用于指派跟进人等场景）
  static Future<ApiResponse<List<dynamic>>> getUserList() {
    return _api.get<List<dynamic>>('/api/upms/system/user/all');
  }

  /// 删除用户（删除账户：物理删除 bff_user，不可恢复）
  static Future<ApiResponse<void>> deleteUser(int userId) {
    return _api.delete('/api/upms/users/$userId');
  }
}
