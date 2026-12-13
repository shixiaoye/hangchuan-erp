import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../common/components/zh_context_menu.dart';
import '../../common/components/app_toast.dart';
import '../../common/theme/app_colors.dart';
import '../../common/utils/storage.dart';
import '../../common/push/jpush_service.dart';
import '../api/supplier_api.dart';

/// 供应商登录页（账号密码 + 验证码登录，无微信登录）
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  bool _showPassword = false;
  bool _rememberAccount = true;
  bool _loginLoading = false;

  // 验证码状态（对齐业务端登录页：uuid + base64 图片）
  String? _captchaImage;
  String? _captchaUuid;

  @override
  void initState() {
    super.initState();
    final remembered = Storage.supplierAccount;
    if (remembered != null && remembered.isNotEmpty) {
      _accountController.text = remembered;
    }
    // 进入登录页时获取验证码
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchCaptcha());
    _checkLoginStatus();
  }

  @override
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  /// 已登录则直接进入首页
  void _checkLoginStatus() {
    final token = Storage.supplierToken;
    final info = Storage.supplierInfo;
    if (token != null && token.isNotEmpty && info != null) {
      // 会话恢复时同步绑定极光别名（失败不阻断登录）
      _bindJpushAlias();
      Future.microtask(() {
        if (mounted) context.go('/home');
      });
    }
  }

  /// 获取登录验证码（点击图片可刷新）
  Future<void> _fetchCaptcha() async {
    try {
      final res = await SupplierApi.getCaptcha();
      if (res.isSuccess && res.data != null) {
        if (!mounted) return;
        setState(() {
          _captchaImage = res.data!['img'] as String?;
          _captchaUuid = res.data!['uuid'] as String?;
        });
      }
    } catch (_) {
      // 验证码加载失败静默处理，登录时会提示验证码错误
    }
  }

  Future<void> _handleLogin() async {
    final account = _accountController.text.trim();
    final password = _passwordController.text;
    final code = _codeController.text.trim();
    final uuid = _captchaUuid ?? '';

    if (account.isEmpty) {
      _showToast('请输入供应商账号');
      return;
    }
    if (password.isEmpty) {
      _showToast('请输入密码');
      return;
    }
    if (code.isEmpty) {
      _showToast('请输入验证码');
      return;
    }

    setState(() => _loginLoading = true);
    try {
      final res = await SupplierApi.supplierLogin(
          username: account, password: password, code: code, uuid: uuid);
      if (!res.isSuccess || res.data == null) {
        _showToast(res.msg ?? '登录失败', type: AppToastType.error);
        // 登录失败刷新验证码（对齐业务端：验证码一次性使用）
        _codeController.clear();
        _fetchCaptcha();
        return;
      }
      final data = res.data!;
      final token = data['token'] as String? ?? data['access_token'] as String?;
      if (token == null || token.isEmpty) {
        _showToast('登录失败：未获取到凭证', type: AppToastType.error);
        return;
      }

      // 保存 Token
      Storage.supplierToken = token;

      // 获取供应商信息并保存（Go 端 getInfo 返回 data:{supplier, permissions, loginType}，取 supplier 对象）
      final infoRes = await SupplierApi.getSupplierInfo();
      if (infoRes.isSuccess && infoRes.data != null) {
        final supplier = infoRes.data!['supplier'] ?? infoRes.data;
        Storage.supplierInfo = jsonEncode(supplier);
      } else if (data['supplierInfo'] != null) {
        Storage.supplierInfo = jsonEncode(data['supplierInfo']);
      }

      // 记住账号
      if (_rememberAccount) {
        Storage.supplierAccount = account;
      } else {
        Storage.supplierAccount = null;
      }

      if (!mounted) return;
      // 登录成功后绑定极光别名（alias=supplier_{id}，失败不阻断登录）
      _bindJpushAlias();
      context.go('/home');
    } catch (e) {
      _showToast('登录失败：$e', type: AppToastType.error);
    } finally {
      if (mounted) setState(() => _loginLoading = false);
    }
  }

  /// 绑定极光别名：从本地供应商信息取主键 id，绑定 alias=supplier_{id}
  Future<void> _bindJpushAlias() async {
    try {
      final infoStr = Storage.supplierInfo;
      if (infoStr == null || infoStr.isEmpty) return;
      final supplier = jsonDecode(infoStr) as Map<String, dynamic>;
      final supplierId = (supplier['id'] as num?)?.toInt();
      if (supplierId == null) return;
      await JpushService.bindAlias(supplierId);
    } catch (e) {
      // 别名绑定失败不应阻断登录
    }
  }

  void _showToast(String msg, {AppToastType type = AppToastType.info}) {
    if (!mounted) return;
    AppToast.show(context, msg, type: type);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      backgroundColor: const Color(0xFFEEF2F8),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFE8F0FE),
                Color(0xFFF0F4FA),
                Color(0xFFF5F7FB),
                Color(0xFFEEF2F8),
              ],
              stops: [0, 0.3, 0.6, 1],
            ),
          ),
          child: Stack(
            children: [
              // ===== 背景装饰：液态玻璃色块 =====
              Positioned(
                top: -120,
                right: -80,
                child: _buildBlob(260, const Color(0x804A90D9)),
              ),
              Positioned(
                bottom: 60,
                left: -100,
                child: _buildBlob(220, const Color(0x4D9C27B0)),
              ),
              Positioned(
                top: size.height * 0.38,
                left: size.width * 0.62,
                child: _buildBlob(160, const Color(0x660096FF)),
              ),
              Positioned(
                top: size.height * 0.22,
                left: -40,
                child: _buildBlob(120, const Color(0x40FF6B6B)),
              ),
              Positioned(
                bottom: -80,
                right: -60,
                child: _buildBlob(200, const Color(0x594A90D9)),
              ),
              // ===== 主内容 =====
              SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    children: [
                      const SizedBox(height: 48),
                      // Logo 区域
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.85),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: Colors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF4A90D9).withOpacity(0.25),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Text('🚚',
                              style: TextStyle(fontSize: 40)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        '桁川伙伴',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: kTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '送货单提交系统',
                        style: TextStyle(
                          fontSize: 14,
                          color: kTextSecondary,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 36),
                      // ===== 登录卡片 =====
                      _buildFormCard(size),
                      const SizedBox(height: 28),
                      // 底部提示
                      Text(
                        '供应商专享入口，用于提交送货单',
                        style: TextStyle(
                            fontSize: 13, color: kTextSecondary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '如未获得账号请联系采购部门',
                        style: TextStyle(
                            fontSize: 13, color: kTextSecondary),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        '© 2025 企业管理系统',
                        style: TextStyle(
                            fontSize: 12, color: kTextTertiary),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBlob(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withOpacity(0)],
        ),
      ),
    );
  }

  Widget _buildFormCard(Size size) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.7),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ===== 账号密码 + 验证码登录 =====
          _buildField(
            controller: _accountController,
            icon: Icons.person_outline,
            hint: '请输入供应商账号',
            obscure: false,
          ),
            const SizedBox(height: 14),
            _buildField(
              controller: _passwordController,
              icon: Icons.lock_outline,
              hint: '请输入密码',
              obscure: !_showPassword,
              showEye: true,
            ),
            const SizedBox(height: 14),
            // 验证码（对齐业务端登录页：输入框 + 点击刷新图片）
            Row(
              children: [
                Expanded(
                  child: _buildField(
                    controller: _codeController,
                    icon: Icons.security_outlined,
                    hint: '请输入验证码',
                    obscure: false,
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
                      border: Border.all(color: kBorderColor, width: 0.5),
                    ),
                    child: _captchaImage != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(
                              base64Decode(_captchaImage!.replaceFirst(
                                  'data:image/png;base64,', '')),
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
                                  color: kTextSecondary, fontSize: 12),
                            ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // 记住账号
            GestureDetector(
              onTap: () => setState(() => _rememberAccount = !_rememberAccount),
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
                        ? const Icon(Icons.check,
                            size: 13, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    '记住账号',
                    style: TextStyle(fontSize: 13, color: kTextSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // 登录按钮
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _loginLoading ? null : _handleLogin,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kInfoColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  disabledBackgroundColor: kInfoColor.withOpacity(0.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _loginLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text(
                        '登 录',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600),
                      ),
              ),
            ),
        ],
      ),
    );
  }

  /// 登录输入框（样式对齐业务端登录页：灰底 #F2F2F7 + 圆角10 + 无边框 + Material 图标）
  Widget _buildField({
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    required bool obscure,
    bool showEye = false,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      // 文本选择工具条强制中文（复制/粘贴/全选）
      contextMenuBuilder: buildZhContextMenu,
      style: const TextStyle(fontSize: 15, color: kTextPrimary),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: kTextTertiary),
        suffixIcon: showEye
            ? IconButton(
                icon: Icon(
                  _showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: kTextTertiary,
                ),
                onPressed: () =>
                    setState(() => _showPassword = !_showPassword),
              )
            : null,
        filled: true,
        fillColor: const Color(0xFFF2F2F7),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        hintStyle: const TextStyle(color: kTextTertiary, fontSize: 15),
      ),
    );
  }

}
