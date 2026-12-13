import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../common/components/zh_context_menu.dart';
import '../../common/push/jpush_service.dart';
import '../../common/theme/app_colors.dart';
import '../../common/utils/storage.dart';
import '../api/auth_api.dart';

/// 仓库端登录页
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
    final remembered = Storage.account;
    if (remembered != null && remembered.isNotEmpty) {
      _usernameController.text = remembered;
    }
    // 已登录且 token 未过期则自动进入首页
    _checkLoginStatus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchCaptcha();
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  /// 已登录（token 未过期）则直接进入首页
  void _checkLoginStatus() {
    final token = Storage.token;
    if (token != null && token.isNotEmpty && !_isTokenExpired(token)) {
      // 极光推送：会话恢复时重新绑定别名（不阻塞进入首页）
      unawaited(_bindJpushAlias());
      Future.microtask(() {
        if (mounted) context.go('/home');
      });
    }
  }

  /// 解析 JWT 的 exp 判断是否过期；非 JWT 格式视为未过期，交由接口 401 兜底
  bool _isTokenExpired(String token) {
    try {
      final parts = token.split('.');
      if (parts.length < 2) return false;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      ) as Map<String, dynamic>;
      final exp = payload['exp'];
      if (exp is int) {
        return DateTime.now().millisecondsSinceEpoch ~/ 1000 >= exp;
      }
    } catch (_) {
      // 解析失败视为未过期
    }
    return false;
  }

  Future<void> _fetchCaptcha() async {
    final res = await AuthApi.getCaptcha();
    if (res.isSuccess && res.data != null) {
      setState(() {
        _captchaImage = res.data!['img'] as String?;
        _captchaUuid = res.data!['uuid'] as String?;
      });
    }
  }

  Future<void> _handleLogin() async {
    debugPrint('| LOGIN | button tapped');
    final ok = _formKey.currentState!.validate();
    debugPrint('| LOGIN | validate = $ok, code=${_codeController.text}, uuid=$_captchaUuid');
    if (!ok) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    debugPrint('| LOGIN | calling login api');
    final res = await AuthApi.login(
      username: _usernameController.text.trim(),
      password: _passwordController.text.trim(),
      code: _codeController.text.trim(),
      uuid: _captchaUuid ?? '',
    );

    setState(() => _loading = false);

    if (res.isSuccess && res.data != null) {
      final token = res.data!['accessToken'] as String?;
      if (token != null) {
        Storage.token = token;
        // 记住账户：勾选则保存账号，未勾选则清除
        final account = _usernameController.text.trim();
        if (_rememberAccount) {
          Storage.account = account;
        } else {
          Storage.account = null;
        }
        // 极光推送：登录成功后绑定别名（供服务端定向推送）。
        // 注意：iOS 上 setAlias 回调可能长时间不返回，这里不能 await，
        // 否则登录成功后页面一直停在登录页，表现为点击登录无反应。
        if (mounted) {
          context.go('/home');
        }
        unawaited(_bindJpushAlias());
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
      backgroundColor: const Color(0xFFEEF2F8),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              // 整体淡蓝渐变（对齐小程序登录页），避免下方近白产生割裂
              colors: [Color(0xFFD6E4F0), Color(0xFFE2ECF5), Color(0xFFEEF2F8)],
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
                          color: kInfoColor,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: kInfoColor.withOpacity(0.3),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.warehouse,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Center(
                      child: Text(
                        '桁川仓储',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: kTextPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        'Warehouse · Snowflake ERP',
                        style: TextStyle(
                          fontSize: 14,
                          color: kTextSecondary.withOpacity(0.6),
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 60),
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
                                            '加载中',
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
                          // 记住账户
                          GestureDetector(
                            onTap: () => setState(
                              () => _rememberAccount = !_rememberAccount,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: _rememberAccount
                                        ? kInfoColor
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(
                                      color: _rememberAccount
                                          ? kInfoColor
                                          : const Color(0xFFC7C7CC),
                                      width: 1,
                                    ),
                                  ),
                                  child: _rememberAccount
                                      ? const Icon(
                                          Icons.check,
                                          size: 13,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  '记住账户',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: kTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton(
                              onPressed: _loading ? null : _handleLogin,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: kInfoColor,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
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
