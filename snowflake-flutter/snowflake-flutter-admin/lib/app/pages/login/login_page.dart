import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/theme/app_text_styles.dart';
import '../../../common/utils/chinese_context_menu.dart';
import '../../../common/utils/storage.dart';
import '../../providers/auth_provider.dart';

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
  bool _rememberAccount = true;

  @override
  void initState() {
    super.initState();
    // 读取记住的账号与勾选状态，并在 token 未失效时自动登录
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final auth = context.read<AuthProvider>();
      final remembered = Storage.getString('remembered_username');
      if (remembered != null && remembered.isNotEmpty) {
        _usernameController.text = remembered;
      }
      _rememberAccount = Storage.getBool('remember_account') ?? true;
      if (mounted) setState(() {});
      // token 存在且未失效 → 自动登录进首页
      final restored = await auth.restoreSession();
      if (restored && mounted) {
        context.go('/admin-dashboard');
        return;
      }
      // 需要手动登录，获取验证码
      if (mounted) auth.fetchCaptcha();
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFE8ECFF),
                Color(0xFFF5F6FA),
                Color(0xFFF5F6FA),
              ],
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
                  // Logo & 标题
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
                        Icons.business_center,
                        color: Colors.white,
                        size: 36,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Center(
                    child: Text(
                      '桁川管理',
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
                      'Snowflake Admin',
                      style: TextStyle(
                        fontSize: 14,
                        color: kTextSecondary.withOpacity(0.6),
                        letterSpacing: 4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 60),

                  // 登录表单
                  Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        // 账号
                        TextFormField(
                          controller: _usernameController,
                          decoration: const InputDecoration(
                            hintText: '请输入账号',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                          contextMenuBuilder: chineseContextMenuBuilder,
                          validator: (v) =>
                              v?.isEmpty ?? true ? '请输入账号' : null,
                        ),
                        const SizedBox(height: 16),

                        // 密码
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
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
                                  () => _obscurePassword = !_obscurePassword),
                            ),
                          ),
                          contextMenuBuilder: chineseContextMenuBuilder,
                          validator: (v) =>
                              v?.isEmpty ?? true ? '请输入密码' : null,
                        ),
                        const SizedBox(height: 16),

                        // 验证码
                        Consumer<AuthProvider>(
                          builder: (context, auth, _) {
                            return Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _codeController,
                                    decoration: const InputDecoration(
                                      hintText: '验证码',
                                      prefixIcon: Icon(Icons.security_outlined),
                                    ),
                                    contextMenuBuilder: chineseContextMenuBuilder,
                                    validator: (v) =>
                                        v?.isEmpty ?? true ? '请输入验证码' : null,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                GestureDetector(
                                  onTap: () => auth.fetchCaptcha(),
                                  child: Container(
                                    width: 110,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                          color: kBorderColor, width: 0.5),
                                    ),
                                    child: auth.captchaImage != null
                                        ? ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            child: Image.memory(
                                              base64Decode(auth.captchaImage!
                                                  .replaceFirst(
                                                      'data:image/png;base64,',
                                                      '')),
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
                                                  fontSize: 12),
                                            ),
                                          ),
                                  ),
                                ),
                              ],
                            );
                          },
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

                        // 登录按钮
                        Consumer<AuthProvider>(
                          builder: (context, auth, _) {
                            return SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: ElevatedButton(
                                onPressed:
                                    auth.loading ? null : () => _handleLogin(),
                                child: auth.loading
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Text('登 录',
                                        style: AppTextStyles.button),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  // 错误提示
                  Consumer<AuthProvider>(
                    builder: (context, auth, _) {
                      if (auth.error != null) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Center(
                            child: Text(
                              auth.error!,
                              style: const TextStyle(
                                color: kErrorColor,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        );
                      }
                      return const SizedBox.shrink();
                    },
                  ),

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    ),   // GestureDetector
    );
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    final res = await auth.login(
      username: _usernameController.text.trim(),
      password: _passwordController.text.trim(),
      code: _codeController.text.trim(),
      uuid: auth.captchaUuid ?? '',
    );

    if (res.isSuccess && mounted) {
      // 按勾选状态保存/清除记住的账号
      if (_rememberAccount) {
        await Storage.setString(
            'remembered_username', _usernameController.text.trim());
        await Storage.setBool('remember_account', true);
      } else {
        await Storage.remove('remembered_username');
        await Storage.setBool('remember_account', false);
      }
      // 登录成功跳转到首页
      if (mounted) context.go('/admin-dashboard');
    } else {
      // 登录失败，刷新验证码
      _codeController.clear();
      auth.fetchCaptcha();
    }
  }
}
