import 'package:flutter/material.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/auth_api.dart';
import '../../../common/components/app_toast.dart';

/// 修改密码弹窗（完整复刻微信小程序 production-app profile.vue 的修改密码弹窗）
///
/// 样式：modal-overlay 遮罩 + glass-card 玻璃卡（max-width 380 / padding 24）
/// 功能：标题居中、3 个表单组、取消/确认修改按钮、红色错误提示、
///       关闭时清空输入与眼睛状态（对齐 closePwdModal）
class ChangePasswordModal extends StatefulWidget {
  const ChangePasswordModal({super.key});

  /// 弹出修改密码弹窗
  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => const ChangePasswordModal(),
    );
  }

  @override
  State<ChangePasswordModal> createState() => _ChangePasswordModalState();
}

class _ChangePasswordModalState extends State<ChangePasswordModal> {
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

  /// 关闭弹窗并清空（对齐小程序 closePwdModal）
  void _close() {
    _oldPwdController.clear();
    _newPwdController.clear();
    _confirmPwdController.clear();
    _showOld = false;
    _showNew = false;
    _showConfirm = false;
    _error = null;
    Navigator.of(context).pop();
  }

  /// 提交（对齐小程序 submitPassword 校验规则）
  Future<void> _submit() async {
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
        AppToast.show(context, '密码修改成功', type: AppToastType.success);
        Navigator.of(context).pop();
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
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Container(
          // 弹窗主体：纯白底（避免高透明导致透出背景）保留圆角与双层阴影
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 32,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 标题（对齐 modal-title：18/600/#1C1C1E 居中）
                const Center(
                  child: Text(
                    '修改密码',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C1C1E),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                _buildField(
                  label: '旧密码',
                  hint: '请输入旧密码',
                  controller: _oldPwdController,
                  show: _showOld,
                  onToggle: () => setState(() => _showOld = !_showOld),
                ),
                const SizedBox(height: 16),
                _buildField(
                  label: '新密码',
                  hint: '请输入新密码',
                  controller: _newPwdController,
                  show: _showNew,
                  onToggle: () => setState(() => _showNew = !_showNew),
                ),
                const SizedBox(height: 16),
                _buildField(
                  label: '确认新密码',
                  hint: '请再次输入新密码',
                  controller: _confirmPwdController,
                  show: _showConfirm,
                  onToggle: () => setState(() => _showConfirm = !_showConfirm),
                ),
                // 错误提示（对齐 error-text：红 13px 居中 margin-top 12）
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Center(
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: Color(0xFFFF3B30),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                // 按钮组（对齐 modal-btn：取消灰 / 确认修改橙，flex 1 高44 圆角12）
                Row(
                  children: [
                    Expanded(
                      child: _buildButton(
                        label: '取消',
                        backgroundColor: const Color(0xFFF2F2F7),
                        foregroundColor: kTextSecondary,
                        onTap: _submitting ? null : _close,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildButton(
                        label: _submitting ? '提交中...' : '确认修改',
                        backgroundColor: kWarningColor,
                        foregroundColor: Colors.white,
                        onTap: _submitting ? null : _submit,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 表单组（对齐小程序 form-group：灰标签 + 灰底输入框 + 右侧眼睛）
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
        // 输入框：白底 + 白边框 + 淡阴影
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
                  style: const TextStyle(
                    fontSize: 15,
                    color: kTextPrimary,
                  ),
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

  /// 按钮（对齐小程序 modal-btn：高44 圆角12 字15/600）
  Widget _buildButton({
    required String label,
    required Color backgroundColor,
    required Color foregroundColor,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 44,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: foregroundColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
