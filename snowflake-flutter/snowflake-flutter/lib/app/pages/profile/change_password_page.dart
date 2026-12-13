import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import '../../../common/components/nav_bar.dart';
import '../../../common/utils/chinese_context_menu.dart';
import '../../providers/auth_provider.dart';
import '../../../common/components/app_toast.dart';

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _oldPwdController = TextEditingController();
  final _newPwdController = TextEditingController();
  final _confirmPwdController = TextEditingController();
  bool _loading = false;
  bool _showOldPassword = false;
  bool _showNewPassword = false;
  bool _showConfirmPassword = false;

  @override
  void dispose() {
    _oldPwdController.dispose();
    _newPwdController.dispose();
    _confirmPwdController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    final oldPassword = _oldPwdController.text.trim();
    final newPassword = _newPwdController.text.trim();
    final confirmPassword = _confirmPwdController.text.trim();

    if (oldPassword.isEmpty || newPassword.isEmpty || confirmPassword.isEmpty) {
      _showToast('请填写所有字段');
      return;
    }
    if (newPassword != confirmPassword) {
      _showToast('两次输入的新密码不一致');
      return;
    }
    if (newPassword.length < 6) {
      _showToast('新密码长度至少为6位');
      return;
    }

    setState(() => _loading = true);

    final auth = context.read<AuthProvider>();
    final res = await auth.changePassword(
      oldPassword: oldPassword,
      newPassword: newPassword,
    );

    setState(() => _loading = false);

    if (res.isSuccess && mounted) {
      _showToast('密码修改成功');
      await Future.delayed(const Duration(milliseconds: 1000));
      if (mounted) context.pop();
    } else if (mounted) {
      _showToast(res.msg ?? '修改失败');
    }
  }

  void _showToast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg, duration: const Duration(seconds: 2));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(title: '修改密码'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _buildTipCard(),
            const SizedBox(height: 16),
            _buildFormCard(),
            const SizedBox(height: 24),
            _buildSubmitButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildTipCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 32, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              border: Border.all(color: const Color(0xFF007AFF).withValues(alpha: 0.3)),
            ),
            child: const Center(child: Text('🔒', style: TextStyle(fontSize: 16))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '为了您的账户安全，请定期修改密码。新密码长度至少为6位，建议包含字母、数字和特殊字符。',
              style: TextStyle(fontSize: 14, color: const Color(0xFF5E5E5E), height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 32, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        children: [
          _buildPasswordField(
            label: '原密码',
            controller: _oldPwdController,
            obscure: !_showOldPassword,
            onToggle: () => setState(() => _showOldPassword = !_showOldPassword),
            hint: '请输入原密码',
          ),
          const SizedBox(height: 20),
          _buildPasswordField(
            label: '新密码',
            controller: _newPwdController,
            obscure: !_showNewPassword,
            onToggle: () => setState(() => _showNewPassword = !_showNewPassword),
            hint: '请输入新密码（至少6位）',
          ),
          const SizedBox(height: 20),
          _buildPasswordField(
            label: '确认密码',
            controller: _confirmPwdController,
            obscure: !_showConfirmPassword,
            onToggle: () => setState(() => _showConfirmPassword = !_showConfirmPassword),
            hint: '请再次输入新密码',
            isLast: true,
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordField({
    required String label,
    required TextEditingController controller,
    required bool obscure,
    required VoidCallback onToggle,
    required String hint,
    bool isLast = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF5E5E5E)),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: Colors.white.withValues(alpha: 0.8),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 1)),
            ],
          ),
          child: TextField(
            controller: controller,
            obscureText: obscure,
            // 文本选择工具条强制中文
            contextMenuBuilder: chineseContextMenuBuilder,
            style: const TextStyle(fontSize: 15, color: Color(0xFF1C1C1E)),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(color: Color(0xFFC7C7CC)),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.fromLTRB(16, 12, 48, 12),
              suffixIcon: GestureDetector(
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    obscure ? '👁️‍🗨️' : '👁️',
                    style: const TextStyle(fontSize: 20),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    return GestureDetector(
      onTap: _loading ? null : _handleSubmit,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)], begin: Alignment.centerLeft, end: Alignment.centerRight),
          boxShadow: [
            BoxShadow(color: const Color(0xFF007AFF).withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 8)),
            BoxShadow(color: const Color(0xFF007AFF).withValues(alpha: 0.2), blurRadius: 12, offset: const Offset(0, 4)),
          ],
        ),
        child: Center(
          child: _loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                )
              : const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('✓', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white)),
                    SizedBox(width: 8),
                    Text('确认修改', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
                  ],
                ),
        ),
      ),
    );
  }
}
