import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../../common/push/jpush_service.dart';
import '../../api/supplier_api.dart';

/// 供应商端设置页（修改密码 / 退出登录 / 删除账号）
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _submitting = false;

  /// 修改密码：3 个输入项且需要键盘避让，弹窗改为独立页面（返回 true 表示改成功）
  Future<void> _openChangePassword() async {
    final changed = await context.push<bool>('/change-password');
    if (changed != true || !mounted) return;
    AppToast.show(context, '密码修改成功', type: AppToastType.success);
  }

  /// 退出登录
  Future<void> _handleLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('确定要退出当前账号吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('退出', style: TextStyle(color: kErrorColor)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      await SupplierApi.supplierLogout();
    } catch (_) {}
    // 退出登录时清除极光别名，避免推送残留到已退出账号
    try {
      await JpushService.clearAlias();
    } catch (_) {}
    if (!mounted) return;
    Storage.supplierToken = null;
    Storage.supplierInfo = null;
    context.go('/login');
  }

  /// 删除账号（注销，不可恢复）
  Future<void> _handleDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除账号'),
        content: const Text(
          '删除后将注销当前账号，历史数据保留但无法再登录，确定删除吗？',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除', style: TextStyle(color: kErrorColor)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final res = await SupplierApi.deleteAccount();
      if (!mounted) return;
      if (!res.isSuccess) {
        setState(() => _submitting = false);
        AppToast.show(context, res.msg ?? '删除失败，请重试',
            type: AppToastType.error);
        return;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      AppToast.show(context, '删除失败，请重试', type: AppToastType.error);
      return;
    }
    if (!mounted) return;
    Storage.supplierToken = null;
    Storage.supplierInfo = null;
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: Column(
        children: [
          const NavBar(title: '设置'),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // 账号安全卡
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white, width: 1),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        _buildMenuItem(
                          '🔑',
                          const Color(0x1A007AFF),
                          '修改密码',
                          _openChangePassword,
                        ),
                        const Divider(height: 0.5, indent: 20),
                        _buildMenuItem(
                          '🚪',
                          const Color(0x1AFF9500),
                          '退出登录',
                          _handleLogout,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // 危险操作卡（删除账号）
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white, width: 1),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: _buildMenuItem(
                      '🗑️',
                      const Color(0x1AFF3B30),
                      '删除账号',
                      _submitting ? null : _handleDeleteAccount,
                      isDestructive: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuItem(
    String emoji,
    Color iconBg,
    String title,
    VoidCallback? onTap, {
    bool isDestructive = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                  child: Text(emoji, style: const TextStyle(fontSize: 18))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: isDestructive ? kErrorColor : kTextPrimary,
                ),
              ),
            ),
            const Text('›',
                style: TextStyle(
                    fontSize: 20,
                    color: kTextTertiary,
                    fontWeight: FontWeight.w300)),
          ],
        ),
      ),
    );
  }
}
