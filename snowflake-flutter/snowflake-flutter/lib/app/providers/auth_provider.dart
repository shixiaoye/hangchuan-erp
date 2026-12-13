import 'dart:convert';
import 'package:flutter/material.dart';
import '../../common/models/user_model.dart';
import '../../common/api/api_response.dart';
import '../../common/push/jpush_service.dart';
import '../../common/utils/storage.dart';
import '../api/auth_api.dart';
import '../api/upms_api.dart';

class AuthProvider extends ChangeNotifier {
  UserModel? _user;
  bool _isLoggedIn = false;
  bool _loading = false;
  String? _error;

  // 验证码状态
  String? _captchaImage;
  String? _captchaUuid;

  UserModel? get user => _user;
  bool get isLoggedIn => _isLoggedIn;
  bool get loading => _loading;
  String? get error => _error;
  String? get captchaImage => _captchaImage;
  String? get captchaUuid => _captchaUuid;

  String get nickName => _user?.nickName ?? '用户';
  String get userName => _user?.userName ?? '';
  String get deptName => _user?.deptName ?? '';

  /// 是否具备合同审核权限（与后端 isReviewer 保持一致）
  bool get isReviewer {
    final roles = _user?.roles ?? const <String>[];
    return roles.any((r) =>
        r == 'admin' ||
        r == 'S' ||
        r == 'tenant_admin' ||
        r.startsWith('tenant_'));
  }

  /// 恢复登录态：token 存在且未失效时自动登录
  /// 返回 true 表示已自动登录（token 有效），false 表示需要手动登录
  Future<bool> restoreSession() async {
    final token = Storage.token;
    if (token == null || token.isEmpty) return false;
    // 先用缓存的用户信息兜底
    final info = Storage.userInfo;
    if (info != null) {
      try {
        _user = UserModel.fromJson(jsonDecode(info) as Map<String, dynamic>);
      } catch (_) {}
    }
    // 调接口验证 token 是否仍有效
    final res = await UpmsApi.getUserInfo();
    if (res.isSuccess) {
      _isLoggedIn = true;
      if (res.data != null) {
        _user = UserModel.fromJson(res.data!);
        Storage.userInfo = jsonEncode(res.data);
        // 恢复会话后绑定极光推送别名（alias=user_{userId}）
        _bindPushAlias();
      }
      notifyListeners();
      return true;
    }
    if (res.code == 401) {
      // token 已失效，清除登录态
      clearSession();
      return false;
    }
    // 网络异常等：保留本地登录态，先进入（后续请求会再提示）
    _isLoggedIn = true;
    notifyListeners();
    return true;
  }

  /// 获取验证码
  Future<void> fetchCaptcha() async {
    final res = await AuthApi.getCaptcha();
    if (res.isSuccess && res.data != null) {
      _captchaImage = res.data!['img'] as String?;
      _captchaUuid = res.data!['uuid'] as String?;
      notifyListeners();
    }
  }

  /// 登录
  Future<ApiResponse> login({
    required String username,
    required String password,
    required String code,
    required String uuid,
  }) async {
    _loading = true;
    _error = null;
    notifyListeners();

    final res = await AuthApi.login(
      username: username,
      password: password,
      code: code,
      uuid: uuid,
    );

    _loading = false;

    if (res.isSuccess && res.data != null) {
      final token = res.data!['accessToken'] as String?;
      if (token != null) {
        Storage.token = token;
        _isLoggedIn = true;
        // 登录后获取用户信息
        await fetchUserInfo();
        // 登录成功后绑定极光推送别名（alias=user_{userId}）
        _bindPushAlias();
        notifyListeners();
        return ApiResponse(code: 200, msg: '登录成功');
      }
    }

    _error = res.msg ?? '登录失败';
    notifyListeners();
    return res;
  }

  /// 清空本地登录态（不调登出接口，用于 token 失效场景）
  void clearSession() {
    _user = null;
    _isLoggedIn = false;
    Storage.token = null;
    Storage.userInfo = null;
    notifyListeners();
  }

  /// 获取用户信息
  Future<void> fetchUserInfo() async {
    final res = await UpmsApi.getUserInfo();
    if (res.isSuccess && res.data != null) {
      _user = UserModel.fromJson(res.data!);
      Storage.userInfo = jsonEncode(res.data);
      notifyListeners();
    }
  }

  /// 退出登录
  Future<void> logout() async {
    // 登出前清除极光推送别名，避免通知残留到退出账号
    await JpushService.clearAlias();
    await AuthApi.logout();
    _user = null;
    _isLoggedIn = false;
    // 保留记住的账号（clear 会清空全部存储，先取出再恢复）
    final remembered = Storage.getString('remembered_username');
    final rememberFlag = Storage.getBool('remember_account');
    Storage.clear();
    if (remembered != null && remembered.isNotEmpty) {
      await Storage.setString('remembered_username', remembered);
    }
    if (rememberFlag != null) {
      await Storage.setBool('remember_account', rememberFlag);
    }
    notifyListeners();
  }

  /// 修改密码
  Future<ApiResponse<void>> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    return UpmsApi.updatePassword(oldPassword: oldPassword, newPassword: newPassword);
  }

  /// 绑定极光推送别名（仅在拿到用户ID时执行，失败不影响登录流程）
  void _bindPushAlias() {
    final uid = _user?.id;
    if (uid != null) {
      // 异步绑定，不阻塞登录流程
      JpushService.bindAlias(uid);
    }
  }
}
