import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import '../../../common/api/upload_api.dart';
import '../../providers/auth_provider.dart';
import '../../providers/tab_provider.dart';
import '../../providers/notification_provider.dart';
import '../../api/notification_api.dart';
import '../../api/upms_api.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../../../common/components/app_toast.dart';

/// 管理端「我的」页面
/// 用户信息 / 系统消息入口（未读角标）/ 设置（修改密码、删除账户、退出登录）
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final TabRefreshNotifier _tabRefreshNotifier;

  // 系统消息未读数（红点）
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _tabRefreshNotifier = context.read<TabRefreshNotifier>();
    _tabRefreshNotifier.addListener(_onTabRefresh);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadUnreadCount());
  }

  void _onTabRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AuthProvider>().fetchUserInfo();
        _loadUnreadCount();
      }
    });
  }

  /// 系统消息未读数
  Future<void> _loadUnreadCount() async {
    final uid = context.read<AuthProvider>().user?.id;
    final res = await NotificationApi.unreadCount(receiverId: uid);
    if (res.isSuccess && mounted) {
      final data = res.data;
      final count = (data?['unreadCount'] as num?)?.toInt() ?? 0;
      setState(() => _unreadCount = count);
      // 同步到全局未读状态（悬浮按钮共用）
      context.read<NotificationProvider>().setUnread(count);
    }
  }

  /// 跳转系统消息，返回后刷新未读数
  Future<void> _gotoSystemMessages() async {
    await context.push('/system-messages');
    if (mounted) _loadUnreadCount();
  }

  @override
  void dispose() {
    _tabRefreshNotifier.removeListener(_onTabRefresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        child: Consumer<AuthProvider>(
          builder: (context, auth, _) {
            return SingleChildScrollView(
              padding: const EdgeInsets.only(top: 16, left: 16, right: 16, bottom: 120),
              child: Column(
                children: [
                  _buildUserCard(auth),
                  const SizedBox(height: 16),
                  _buildQuickActions(),
                  const SizedBox(height: 16),
                  _buildSettings(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // ==================== 用户卡片 ====================

  Widget _buildUserCard(dynamic auth) {
    final nickName = auth.nickName as String? ?? '用户';
    final postName = auth.deptName as String? ?? '管理员';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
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
        children: [
          // 头像
          GestureDetector(
            onTap: _updateAvatar,
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF5856D6), Color(0xFF7B79E8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(32),
                boxShadow: [
                  BoxShadow(color: const Color(0xFF5856D6).withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 4)),
                  BoxShadow(color: const Color(0xFF5856D6).withValues(alpha: 0.2), blurRadius: 8, offset: const Offset(0, 2)),
                ],
              ),
              child: Center(
                child: Text(
                  nickName.isNotEmpty ? nickName.characters.first : '👤',
                  style: const TextStyle(fontSize: 32, color: Colors.white),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          // 昵称和角色
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nickName,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                ),
                const SizedBox(height: 4),
                Text(
                  postName,
                  style: const TextStyle(fontSize: 14, color: Color(0xFF8E8E93)),
                ),
              ],
            ),
          ),
          // 勋章
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFFFF9500), Color(0xFFFFB340)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [BoxShadow(color: const Color(0xFFFF9500).withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: const Center(child: Text('🏆', style: TextStyle(fontSize: 20))),
          ),
        ],
      ),
    );
  }

  // ==================== 快捷入口 ====================

  Widget _buildQuickActions() {
    return _buildGlassCard(
      padding: 8,
      child: Column(
        children: [
          _buildActionItem(
            icon: '🔔',
            iconBg: const Color(0xFF007AFF),
            text: '系统消息',
            badge: _unreadCount,
            onTap: () => _gotoSystemMessages(),
          ),
        ],
      ),
    );
  }

  Widget _buildActionItem({
    required String icon,
    required Color iconBg,
    required String text,
    int badge = 0,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: LinearGradient(
                  colors: [iconBg.withValues(alpha: 0.15), iconBg.withValues(alpha: 0.25)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: iconBg.withValues(alpha: 0.3), width: 1),
              ),
              child: Center(child: Text(icon, style: const TextStyle(fontSize: 16))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Row(
                children: [
                  Text(
                    text,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
                  ),
                  if (badge > 0)
                    Container(
                      margin: const EdgeInsets.only(left: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      height: 20,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        gradient: const LinearGradient(colors: [Color(0xFFFF3B30), Color(0xFFFF6B60)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                        boxShadow: [BoxShadow(color: const Color(0xFFFF3B30).withValues(alpha: 0.35), blurRadius: 6, offset: const Offset(0, 2))],
                      ),
                      child: Center(
                        child: Text(
                          '$badge',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Text('›', style: TextStyle(fontSize: 24, color: Color(0xFFC7C7CC))),
          ],
        ),
      ),
    );
  }

  // ==================== 设置选项 ====================

  Widget _buildSettings() {
    return _buildGlassCard(
      padding: 8,
      child: Column(
        children: [
          _buildSettingItem(icon: '🔒', iconBg: const Color(0xFF007AFF), text: '修改密码', onTap: () => context.push('/change-password')),
          Divider(height: 0.5, color: const Color(0x14000000), indent: 12, endIndent: 12),
          _buildSettingItem(icon: '⚙️', iconBg: const Color(0xFF8E8E93), text: ' 设置', onTap: () => context.push('/settings')),
          Divider(height: 0.5, color: const Color(0x14000000), indent: 12, endIndent: 12),
          _buildSettingItem(icon: '🗑️', iconBg: const Color(0xFFFF3B30), text: '删除账户', textColor: const Color(0xFFFF3B30), onTap: () => _handleDeleteAccount(context)),
          Divider(height: 0.5, color: const Color(0x14000000), indent: 12, endIndent: 12),
          _buildSettingItem(icon: '🚪', iconBg: const Color(0xFFFF3B30), text: '退出登录', textColor: const Color(0xFFFF3B30), onTap: () => _handleLogout(context)),
        ],
      ),
    );
  }

  Widget _buildSettingItem({
    required String icon,
    required Color iconBg,
    required String text,
    required VoidCallback onTap,
    Color textColor = const Color(0xFF1C1C1E),
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: LinearGradient(
                  colors: [iconBg.withValues(alpha: 0.15), iconBg.withValues(alpha: 0.25)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: iconBg.withValues(alpha: 0.3), width: 1),
              ),
              child: Center(child: Text(icon, style: const TextStyle(fontSize: 16))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: textColor),
              ),
            ),
            const Text('›', style: TextStyle(fontSize: 24, color: Color(0xFFC7C7CC))),
          ],
        ),
      ),
    );
  }

  // ==================== 通用组件 ====================

  Widget _buildGlassCard({
    required Widget child,
    double padding = 20,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 32, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: child,
    );
  }

  // ==================== 删除账户 ====================

  /// 删除账户：二次确认后物理删除当前账号（不可恢复），并清空本地登录态
  Future<void> _handleDeleteAccount(BuildContext context) async {
    final user = context.read<AuthProvider>().user;
    final userId = user?.id;
    if (userId == null) {
      AppToast.show(context, '无法获取当前账号信息');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除账户', style: TextStyle(color: Color(0xFFFF3B30))),
        content: const Text('删除后当前账号及关联数据将不可恢复，确定要删除账户吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除账户', style: TextStyle(color: Color(0xFFFF3B30))),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final res = await UpmsApi.deleteUser(userId);
    if (!context.mounted) return;
    if (res.isSuccess) {
      await context.read<AuthProvider>().clearLocalSession();
      if (!context.mounted) return;
      AppToast.show(context, '账户已删除', type: AppToastType.success);
      context.go('/login');
    } else {
      AppToast.show(context, res.msg ?? '删除失败，请稍后重试', type: AppToastType.error);
    }
  }

  // ==================== 退出登录 ====================

  void _handleLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('确定要退出登录吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确定', style: TextStyle(color: Color(0xFFFF3B30))),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<AuthProvider>().logout();
      if (context.mounted) context.go('/login');
    }
  }

  // ==================== 更新头像 ====================

  Future<void> _updateAvatar() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final cdnUrl = await UploadApi.uploadImage(File(picked.path));
    if (cdnUrl != null && mounted) {
      // 更新头像后刷新用户信息
      context.read<AuthProvider>().fetchUserInfo();
    }
  }
}
