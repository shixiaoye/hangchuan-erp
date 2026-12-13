import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/auth_api.dart';

/// 修改密码页 — 由「我的」页菜单进入
///
/// 原为居中弹窗：3 个密码输入 + 眼睛切换 + 错误提示，键盘弹起后输入区被遮挡。
/// 按「输入项 ≥3 → 独立页面」改造，获得键盘避让与系统返回。
/// 校验规则沿用小程序 submitPassword（非空、新密码 ≥6 位、两次一致）。
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _oldPwdController = TextEditingController();
  final _newPwdController = TextEditingController();
  final _confirmPwdController = TextEditingController();
  bool _showOld = false;
  bool _showNew = false;
  bool _showConfirm = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _oldPwdController.dispose();
    _newPwdController.dispose();
    _confirmPwdController.dispose();
    super.dispose();
  }

  /// 提交成功返回 true，由「我的」页统一提示
  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _error = null);

    final oldPwd = _oldPwdController.text;
    final newPwd = _newPwdController.text;
    final confirm = _confirmPwdController.text;

    if (oldPwd.isEmpty) {
      setState(() => _error = '请输入旧密码');
      return;
    }
    if (newPwd.isEmpty) {
      setState(() => _error = '请输入新密码');
      return;
    }
    if (newPwd.length < 6) {
      setState(() => _error = '新密码长度不能少于6位');
      return;
    }
    if (newPwd != confirm) {
      setState(() => _error = '两次输入的新密码不一致');
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await AuthApi.updatePassword(
        oldPassword: oldPwd,
        newPassword: newPwd,
      );
      if (!mounted) return;
      if (res.isSuccess) {
        context.pop(true);
      } else {
        setState(() => _error = res.msg ?? '修改失败，请重试');
      }
    } catch (_) {
      if (mounted) setState(() => _error = '修改失败，请重试');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false, // 沉浸式：NavBar 自带状态栏高度
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Column(
            children: [
              const NavBar(title: '修改密码'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.7),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.8),
                          width: 0.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '🔑 密码设置',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: kTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            '新密码至少 6 位，需与确认密码一致',
                            style: TextStyle(
                              fontSize: 12,
                              color: kTextTertiary,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _buildField(
                            label: '旧密码',
                            hint: '请输入旧密码',
                            controller: _oldPwdController,
                            show: _showOld,
                            onToggle: () =>
                                setState(() => _showOld = !_showOld),
                          ),
                          const SizedBox(height: 16),
                          _buildField(
                            label: '新密码',
                            hint: '请输入新密码',
                            controller: _newPwdController,
                            show: _showNew,
                            onToggle: () =>
                                setState(() => _showNew = !_showNew),
                          ),
                          const SizedBox(height: 16),
                          _buildField(
                            label: '确认新密码',
                            hint: '请再次输入新密码',
                            controller: _confirmPwdController,
                            show: _showConfirm,
                            onToggle: () =>
                                setState(() => _showConfirm = !_showConfirm),
                          ),
                          // 错误提示（红 13px，沿用弹窗样式）
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  color: Color(0xFFFF3B30),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              top: BorderSide(color: Color(0x14000000), width: 0.5),
            ),
          ),
          child: GestureDetector(
            onTap: _submitting ? null : _submit,
            child: Container(
              height: 50,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF007AFF).withOpacity(0.4),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Text(
                _submitting ? '提交中...' : '确认修改',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 表单组（灰标签 + 白底输入框 + 右侧眼睛，沿用弹窗实现）
  Widget _buildField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required bool show,
    required VoidCallback onToggle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF8E8E93)),
        ),
        const SizedBox(height: 6),
        // 输入框：白底 + 白边框 + 淡阴影（与入库记录一致）
        Container(
          height: 44,
          padding: const EdgeInsets.only(left: 14, right: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: !show,
                  // 文本选择工具条强制中文
                  contextMenuBuilder: buildZhContextMenu,
                  style: const TextStyle(fontSize: 15, color: kTextPrimary),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: const TextStyle(
                      fontSize: 15,
                      color: Color(0xFFC7C7CC),
                    ),
                    // 白色内外边框，聚焦不跳色
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Colors.white,
                        width: 1,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Colors.white,
                        width: 1,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Colors.white,
                        width: 1,
                      ),
                    ),
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              IconButton(
                onPressed: onToggle,
                icon: Icon(
                  show
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                  color: kTextSecondary,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
                splashRadius: 20,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
