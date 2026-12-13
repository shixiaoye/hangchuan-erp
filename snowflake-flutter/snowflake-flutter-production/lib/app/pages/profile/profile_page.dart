import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../../common/push/jpush_service.dart';
import '../../api/production_api.dart';
import '../../providers/notification_provider.dart';
import 'change_password_modal.dart';

/// 生产端 "我的" 页面 — 复刻小程序生产端个人中心
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic> _userInfo = {};
  String _deptName = '';

  // 生产统计
  int _pendingCount = 0;
  int _inProgressCount = 0;
  int _completedCount = 0;

  // BOM 统计
  int _bomTotal = 0;
  int _bomPending = 0;
  int _bomApproved = 0;

  // 最近生产订单
  final List<Map<String, dynamic>> _recentOrders = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    // 从 Storage 读取用户信息
    final userInfoStr = Storage.userInfo;
    if (userInfoStr != null) {
      try {
        final info = jsonDecode(userInfoStr) as Map<String, dynamic>;
        _userInfo = info;
        _deptName = (info['deptName'] ?? '') as String;
      } catch (_) {}
    }

    // 并行加载订单统计、BOM 统计、最近订单（对齐小程序 loadProfileData）
    try {
      final results = await Future.wait([
        ProductionApi.orderStatistics(),
        ProductionApi.bomStatistics(),
        ProductionApi.listOrders(pageNum: 1, pageSize: 5),
      ]);
      if (!mounted) return;
      setState(() {
        final orderRes = results[0] as dynamic;
        if (orderRes.isSuccess && orderRes.data != null) {
          _pendingCount = (orderRes.data['pendingProductionCount'] as num?)?.toInt() ?? 0;
          _inProgressCount = (orderRes.data['inProgressCount'] as num?)?.toInt() ?? 0;
          _completedCount = (orderRes.data['completedCount'] as num?)?.toInt() ?? 0;
        }
        final bomRes = results[1] as dynamic;
        if (bomRes.isSuccess && bomRes.data != null) {
          _bomTotal = (bomRes.data['total'] as num?)?.toInt() ?? 0;
          _bomPending = (bomRes.data['pendingReviewCount'] as num?)?.toInt() ?? 0;
          _bomApproved = (bomRes.data['approvedCount'] as num?)?.toInt() ?? 0;
        }
        final orderListRes = results[2] as dynamic;
        if (orderListRes.isSuccess && orderListRes.data != null) {
          final rows = orderListRes.data['rows'] as List<dynamic>? ?? [];
          _recentOrders
            ..clear()
            ..addAll(rows.take(5).map((e) => e as Map<String, dynamic>));
        }
      });
    } catch (e) {
      debugPrint('我的页面-加载数据失败: $e');
    }

    // 系统消息：进入页面刷新未读数，保证「我的」入口角标正确
    if (mounted) {
      await context.read<NotificationProvider>().refresh();
    }
  }

  String get _displayName =>
      (_userInfo['nickName'] ?? _userInfo['userName'] ?? '生产主管') as String;

  static const _statusNames = {
    '0': '待生产',
    '1': '待审核',
    '2': '待生产',
    '3': '已审核',
    '4': '生产中',
    '5': '已完成',
    '9': '已取消',
  };

  String statusName(dynamic status) => _statusNames['${status ?? ''}'] ?? '未知';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false, // 沉浸式：内容延伸到状态栏后面
        bottom: false, // 内容滚到屏幕底部，Dock 下方不留背景带
        child: RefreshIndicator(
          onRefresh: _loadData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            // 底部避让 Dock
            padding: const EdgeInsets.only(bottom: 140),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: MediaQuery.of(context).padding.top + 8),
                _buildUserCard(),
                const SizedBox(height: 16),
                _buildOrderOverview(),
                const SizedBox(height: 16),
                _buildBomOverview(),
                if (_recentOrders.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _buildRecentOrders(),
                ],
                const SizedBox(height: 16),
                _buildSettingsCard(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ========== 用户卡片 ==========
  Widget _buildUserCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Row(
        children: [
          // 头像（渐变圆，对齐小程序）
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [Color(0xFFFF9500), Color(0xFFFFD60A)]),
            ),
            child: const Center(
              child: Text('👤', style: TextStyle(fontSize: 32)),
            ),
          ),
          const SizedBox(width: 16),
          // 用户信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _displayName,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
                ),
                const SizedBox(height: 4),
                Text(
                  _deptName.isNotEmpty ? _deptName : '生产主管',
                  style: const TextStyle(fontSize: 14, color: kTextSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ========== 生产概览 ==========
  Widget _buildOrderOverview() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Text(
              '🏭 生产概览',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
            ),
          ),
          const Divider(height: 0.5, color: Color(0x0F000000)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            child: Row(
              children: [
                _buildStatItem('$_pendingCount', '待生产', kWarningColor, () => _goToOrdersWithFilter('0')),
                _buildStatItem('$_inProgressCount', '生产中', kInfoColor, () => _goToOrdersWithFilter('4')),
                _buildStatItem('$_completedCount', '已完成', kSuccessColor, () => _goToOrdersWithFilter('5')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ========== BOM 概览 ==========
  Widget _buildBomOverview() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Text(
              '📦 BOM概览',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
            ),
          ),
          const Divider(height: 0.5, color: Color(0x0F000000)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            child: Row(
              children: [
                _buildStatItem('$_bomTotal', '全部', kTextPrimary, null),
                _buildStatItem('$_bomPending', '待审核', kWarningColor, () => context.go('/boms')),
                _buildStatItem('$_bomApproved', '已通过', kSuccessColor, () => context.go('/boms')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String value, String label, Color? color, VoidCallback? onTap) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: color ?? kTextPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 13, color: kTextSecondary)),
          ],
        ),
      ),
    );
  }

  // ========== 最近生产订单 ==========
  Widget _buildRecentOrders() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '📋 最近生产',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                ),
                GestureDetector(
                  onTap: () => context.go('/orders'),
                  child: const Text('全部 ›', style: TextStyle(fontSize: 14, color: kInfoColor)),
                ),
              ],
            ),
          ),
          const Divider(height: 0.5, color: Color(0x0F000000)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              children: [
                for (var i = 0; i < _recentOrders.length; i++) ...[
                  if (i > 0) const Divider(height: 0.5, color: Color(0x0A000000)),
                  _buildRecentOrderItem(_recentOrders[i]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentOrderItem(Map<String, dynamic> order) {
    final status = '${order['status']}';
    return InkWell(
      onTap: () => context.push('/orders/${order['id']}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    order['orderNo']?.toString() ?? '-',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    order['productName']?.toString() ?? '-',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'x${order['productQuantity'] ?? '0'}',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kWarningColor),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: _statusColor(status).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    statusName(status),
                    style: TextStyle(fontSize: 11, color: _statusColor(status)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case '4':
        return kPurpleColor;
      case '5':
        return kSuccessColor;
      case '9':
        return kTextTertiary;
      case '1':
      case '2':
      case '3':
        return kInfoColor;
      default:
        return kWarningColor;
    }
  }

  // ========== 设置 ==========
  Widget _buildSettingsCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _glassDecoration(),
      child: Column(
        children: [
          // 系统消息：未读数>0 时显示红点角标
          Consumer<NotificationProvider>(
            builder: (context, notif, _) {
              final unread = notif.unreadCount;
              return _buildMenuItem(
                '🔔',
                const Color(0x1AFF9500),
                '系统消息',
                () => context.push('/system-messages'),
                trailing: unread > 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: kErrorColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$unread',
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      )
                    : null,
              );
            },
          ),
          const Divider(height: 0.5, indent: 20),
          _buildMenuItem('🔑', const Color(0x1A007AFF), '修改密码',
              () => ChangePasswordModal.show(context)),
          const Divider(height: 0.5, indent: 20),
          _buildMenuItem('🚪', const Color(0x1AFF3B30), '退出登录', _handleLogout, isDestructive: true),
        ],
      ),
    );
  }

  Widget _buildMenuItem(String emoji, Color iconBg, String title, VoidCallback onTap,
      {bool isDestructive = false, Widget? trailing}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(child: Text(emoji, style: const TextStyle(fontSize: 18))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: isDestructive ? kErrorColor : Color(0xFF1C1C1E),
                )),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing],
            const Text('›', style: TextStyle(fontSize: 20, color: kTextTertiary, fontWeight: FontWeight.w300)),
          ],
        ),
      ),
    );
  }

  // 通用玻璃卡片样式
  BoxDecoration _glassDecoration() {
    return BoxDecoration(
      color: Colors.white.withOpacity(0.6),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
      boxShadow: [
        BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
      ],
    );
  }

  void _goToOrdersWithFilter(String status) {
    Storage.setString('productionOrderFilter', status);
    context.go('/orders');
  }

  void _handleLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('确定要退出当前账号吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('退出', style: TextStyle(color: kErrorColor)),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      // 极光推送：退出登录清除别名，避免推送残留到已退出账号
      await JpushService.clearAlias();
      // 只清登录态，保留「记住的账号」方便下次快速登录
      Storage.token = null;
      Storage.userInfo = null;
      await Storage.remove('user_id');
      if (!mounted) return;
      // 未读数清零，避免退出后角标残留
      context.read<NotificationProvider>().setUnread(0);
      context.go('/login');
    }
  }
}
