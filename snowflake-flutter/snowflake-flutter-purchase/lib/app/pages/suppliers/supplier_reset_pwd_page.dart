import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/purchase_api.dart';

/// 重置供应商登录密码 — 由供应商详情页「登录账号」卡片进入
///
/// 原为居中 AlertDialog：账号 + 新密码 + 确认密码 3 个输入项，键盘弹起后输入区被遮挡，
/// 且弹窗内 StatefulBuilder 与外部 setState 混用，saving 态要延迟 400ms 才敢 dispose controller。
/// 按「输入项 ≥3 → 独立页面」改造，获得键盘避让与系统返回，生命周期回归页面自身。
/// 校验规则沿用原弹窗（账号非空、密码 6-20 位、两次一致）。
class SupplierResetPwdPage extends StatefulWidget {
  final int supplierId;
  final String account;
  final String supplierName;

  const SupplierResetPwdPage({
    super.key,
    required this.supplierId,
    this.account = '',
    this.supplierName = '',
  });

  @override
  State<SupplierResetPwdPage> createState() => _SupplierResetPwdPageState();
}

class _SupplierResetPwdPageState extends State<SupplierResetPwdPage> {
  late final TextEditingController _accountController =
      TextEditingController(text: widget.account);
  final _pwdController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _showPwd = false;
  bool _showConfirm = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _accountController.dispose();
    _pwdController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _error = null);

    final account = _accountController.text.trim();
    final pwd = _pwdController.text;
    final confirm = _confirmController.text;

    if (account.isEmpty) {
      setState(() => _error = '登录账号不能为空');
      return;
    }
    if (pwd.length < 6 || pwd.length > 20) {
      setState(() => _error = '密码长度必须在6到20个字符之间');
      return;
    }
    if (pwd != confirm) {
      setState(() => _error = '两次输入的密码不一致');
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await PurchaseApi.resetSupplierPassword(
        widget.supplierId,
        {'account': account, 'password': pwd},
      );
      if (!mounted) return;
      if (res.isSuccess) {
        // 由详情页提示并刷新，页面只带回成功标记
        context.pop(true);
      } else {
        setState(() => _error = res.msg ?? '重置失败，请重试');
      }
    } catch (e) {
      // 任何未捕获异常都兜底提示，避免页面红屏
      debugPrint('重置密码异常: $e');
      if (mounted) setState(() => _error = '操作异常，请重试');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: const NavBar(title: '重置登录密码'),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (widget.supplierName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Text(
                  '供应商：${widget.supplierName}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: kTextSecondary,
                  ),
                ),
              ),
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
                    '🔑 门户登录凭证',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: kTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '账号供供应商门户登录使用，密码 6-20 位',
                    style: TextStyle(
                      fontSize: 12,
                      color: kTextTertiary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildField(
                    label: '登录账号',
                    hint: '供应商门户登录使用',
                    controller: _accountController,
                  ),
                  const SizedBox(height: 16),
                  _buildField(
                    label: '新密码',
                    hint: '请输入 6-20 位新密码',
                    controller: _pwdController,
                    obscure: true,
                    show: _showPwd,
                    onToggle: () => setState(() => _showPwd = !_showPwd),
                  ),
                  const SizedBox(height: 16),
                  _buildField(
                    label: '确认密码',
                    hint: '再次输入新密码',
                    controller: _confirmController,
                    obscure: true,
                    show: _showConfirm,
                    onToggle: () =>
                        setState(() => _showConfirm = !_showConfirm),
                  ),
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
                _submitting ? '提交中...' : '确认重置',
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

  /// 表单组（灰标签 + 白底输入框 + 可选眼睛切换）
  ///
  /// [obscure] 为 true 时按 [show] 决定是否明文，[onToggle] 为空则不渲染眼睛（账号字段）。
  Widget _buildField({
    required String label,
    required String hint,
    required TextEditingController controller,
    bool obscure = false,
    bool show = false,
    VoidCallback? onToggle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF8E8E93)),
        ),
        const SizedBox(height: 6),
        // 输入框：白底 + 白边框 + 淡阴影（与表单页一致）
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
                  obscureText: obscure && !show,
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
              if (onToggle != null)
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
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 44,
                  ),
                  splashRadius: 20,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
