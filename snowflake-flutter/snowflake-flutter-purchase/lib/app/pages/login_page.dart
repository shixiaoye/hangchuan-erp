import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../common/components/zh_context_menu.dart';
import '../../common/theme/app_colors.dart';
import '../../common/utils/storage.dart';
import '../api/auth_api.dart';
import '../../common/push/jpush_service.dart';

/// 采购端登录页 — 复刻小程序采购端登录（蓝色主题）
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscurePassword = true;
  bool _loading = false;
  bool _rememberAccount = true;
  String? _error;

  // 验证码
  String? _captchaImage;
  String? _captchaUuid;

  @override
  void initState() {
    super.initState();
    // 读取记住的账号与勾选状态，并在 token 未失效时自动登录
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final remembered = Storage.getString('remembered_username');
      if (remembered != null && remembered.isNotEmpty) {
        _usernameController.text = remembered;
      }
      _rememberAccount = Storage.getBool('remember_account') ?? true;
      if (mounted) setState(() {});
      // token 存在且未失效 → 自动登录进首页
      if (await _tryAutoLogin() && mounted) {
        context.go('/home');
        return;
      }
      // 需要手动登录，获取验证码
      if (mounted) _fetchCaptcha();
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  /// token 存在且未失效时自动登录
  /// 返回 true 表示已自动登录（token 有效或网络异常保留本地态），false 表示需要手动登录
  Future<bool> _tryAutoLogin() async {
    final token = Storage.token;
    if (token == null || token.isEmpty) return false;
    final res = await AuthApi.getUserInfo();
    if (res.isSuccess) {
      // 极光推送：会话恢复时重新绑定别名
      await _bindJpushAlias();
      return true;
    }
    if (res.code == 401) {
      // token 已失效，清除登录态
      Storage.token = null;
      Storage.userInfo = null;
      return false;
    }
    // 网络异常等：保留本地登录态，先进入（后续请求会再提示）
    return true;
  }

  Future<void> _fetchCaptcha() async {
    final res = await AuthApi.getCaptcha();
    if (mounted && res.isSuccess && res.data != null) {
      setState(() {
        _captchaImage = res.data!['img'] as String?;
        _captchaUuid = res.data!['uuid'] as String?;
      });
    }
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    final res = await AuthApi.login(
      username: _usernameController.text.trim(),
      password: _passwordController.text.trim(),
      code: _codeController.text.trim().toUpperCase(),
      uuid: _captchaUuid ?? '',
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (res.isSuccess && res.data != null) {
      final token = res.data!['accessToken'] as String?;
      if (token != null) {
        Storage.token = token;
        Storage.userInfo = jsonEncode(res.data!);
        // 按勾选状态保存/清除记住的账号
        if (_rememberAccount) {
          await Storage.setString(
              'remembered_username', _usernameController.text.trim());
          await Storage.setBool('remember_account', true);
        } else {
          await Storage.remove('remembered_username');
          await Storage.setBool('remember_account', false);
        }
        // 极光推送：登录成功后绑定别名（供服务端定向推送）
        await _bindJpushAlias();
        context.go('/home');
        return;
      }
    }

    setState(() {
      _error = res.msg ?? '登录失败';
    });
    _codeController.clear();
    _fetchCaptcha();
  }

  /// 获取当前用户ID并缓存到本地 + 绑定极光别名
  /// profile 接口返回 data.user.userId（登录接口本身不返回 userId）
  Future<void> _bindJpushAlias() async {
    try {
      final res = await AuthApi.getUserInfo();
      final userId = (res.data?['user']?['userId'] as num?)?.toInt();
      if (userId == null) return;
      await Storage.setString('user_id', '$userId');
      await JpushService.bindAlias(userId);
    } catch (e) {
      // 获取/绑定失败不阻断登录流程，下次启动会重试
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 与渐变底部同色，避免下拉回弹露出灰底
      backgroundColor: const Color(0xFFF0F7FF),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              // 淡蓝渐变（对齐小程序采购端登录页）
              colors: [Color(0xFFEAF4FE), Color(0xFFF0F7FF), Color(0xFFF5FAFF)],
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 80),
                    Center(
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: kPrimaryColor,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: kPrimaryColor.withOpacity(0.3),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.receipt_long,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Center(
                      child: Text(
                        '桁川采购',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0A4A8A),
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        '采购订单管理 · 供应商协同',
                        style: TextStyle(
                          fontSize: 13,
                          color: const Color(0xFF0A4A8A).withOpacity(0.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 48),
                    Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _usernameController,
                            // 文本选择工具条强制中文
                            contextMenuBuilder: buildZhContextMenu,
                            decoration: const InputDecoration(
                              hintText: '请输入账号',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                            validator: (v) =>
                                v?.isEmpty ?? true ? '请输入账号' : null,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            // 文本选择工具条强制中文
                            contextMenuBuilder: buildZhContextMenu,
                            decoration: InputDecoration(
                              hintText: '请输入密码',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  color: kTextTertiary,
                                ),
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                              ),
                            ),
                            validator: (v) =>
                                v?.isEmpty ?? true ? '请输入密码' : null,
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _codeController,
                                  // 文本选择工具条强制中文
                                  contextMenuBuilder: buildZhContextMenu,
                                  decoration: const InputDecoration(
                                    hintText: '验证码',
                                    prefixIcon: Icon(Icons.security_outlined),
                                  ),
                                  validator: (v) =>
                                      v?.isEmpty ?? true ? '请输入验证码' : null,
                                ),
                              ),
                              const SizedBox(width: 12),
                              GestureDetector(
                                onTap: _fetchCaptcha,
                                child: Container(
                                  width: 110,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(0xFFD1D1D6),
                                      width: 0.5,
                                    ),
                                  ),
                                  child: _captchaImage != null
                                      ? ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          child: Image.memory(
                                            base64Decode(
                                              _captchaImage!.replaceFirst(
                                                'data:image/png;base64,',
                                                '',
                                              ),
                                            ),
                                            width: 110,
                                            height: 48,
                                            fit: BoxFit.scaleDown,
                                            filterQuality: FilterQuality.high,
                                          ),
                                        )
                                      : const Center(
                                          child: Text(
                                            '点击获取',
                                            style: TextStyle(
                                              color: kTextSecondary,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          // 记住账号
                          GestureDetector(
                            onTap: () => setState(
                                () => _rememberAccount = !_rememberAccount),
                            behavior: HitTestBehavior.opaque,
                            child: Row(
                              children: [
                                Icon(
                                  _rememberAccount
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  size: 20,
                                  color: _rememberAccount
                                      ? kPrimaryColor
                                      : kTextTertiary,
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  '记住账号',
                                  style: TextStyle(
                                      fontSize: 14, color: kTextSecondary),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton(
                              onPressed: _loading ? null : _handleLogin,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: kPrimaryColor,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(25),
                                ),
                                elevation: 4,
                                shadowColor: kPrimaryColor.withOpacity(0.35),
                              ),
                              child: _loading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      '登 录',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Center(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: kErrorColor,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 24),
                    const Center(
                      child: Text(
                        '© 2025 桁川采购',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0x80007AFF),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
