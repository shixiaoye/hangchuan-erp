import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../../common/utils/tab_refresh.dart';
import '../../../common/push/jpush_service.dart';
import '../../api/purchase_api.dart';
import '../../providers/notification_provider.dart';

/// 采购端 "我的" 页面 — 复刻小程序采购端个人中心（profile.vue）
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic> _userInfo = {};
  String _deptName = '';

  // 采购统计
  int _pendingCount = 0;
  int _approvedCount = 0;
  int _processingCount = 0;

  // 供应商统计
  int _supplierTotal = 0;
  int _supplierActive = 0;
  int _supplierInactive = 0;

  // 最近采购订单
  final List<Map<String, dynamic>> _recentOrders = [];

  @override
  void initState() {
    super.initState();
    _loadData();
    // 切换 Tab 回到我的时刷新
    TabRefresh.register(3, _loadData);
  }

  @override
  void dispose() {
    TabRefresh.unregister(3);
    super.dispose();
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

    // 并行加载订单统计、供应商统计、最近订单（对齐小程序 loadProfileData）
    try {
      final results = await Future.wait([
        PurchaseApi.orderStatistics(),
        PurchaseApi.supplierStatistics(),
        PurchaseApi.listOrders(pageNum: 1, pageSize: 5),
      ]);
      if (!mounted) return;
      setState(() {
        final orderRes = results[0] as dynamic;
        if (orderRes.isSuccess && orderRes.data != null) {
          _pendingCount = (orderRes.data['pending'] as num?)?.toInt() ?? 0;
          _approvedCount = (orderRes.data['approved'] as num?)?.toInt() ?? 0;
          _processingCount = (orderRes.data['processing'] as num?)?.toInt() ?? 0;
        }
        final supplierRes = results[1] as dynamic;
        if (supplierRes.isSuccess && supplierRes.data != null) {
          _supplierTotal = (supplierRes.data['total'] as num?)?.toInt() ?? 0;
          _supplierActive = (supplierRes.data['active'] as num?)?.toInt() ?? 0;
          _supplierInactive = (supplierRes.data['inactive'] as num?)?.toInt() ?? 0;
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
      (_userInfo['nickName'] ?? _userInfo['userName'] ?? '采购专员') as String;

  static const _statusNames = {
    '0': '待审核',
    '1': '已审核',
    '2': '已驳回',
    '3': '执行中',
    '4': '部分到货',
    '5': '全部到货',
    '6': '已完成',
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
                _buildSupplierOverview(),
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
              gradient: LinearGradient(colors: [Color(0xFF007AFF), Color(0xFF00C7BE)]),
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
                  _deptName.isNotEmpty ? _deptName : '采购专员',
                  style: const TextStyle(fontSize: 14, color: kTextSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ========== 采购概览 ==========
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
              '📋 采购概览',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
            ),
          ),
          const Divider(height: 0.5, color: Color(0x0F000000)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            child: Row(
              children: [
                _buildStatItem('$_pendingCount', '待审核', kWarningColor, () => _goToOrdersWithFilter('0')),
                _buildStatItem('$_approvedCount', '已审批', kSuccessColor, () => _goToOrdersWithFilter('1')),
                _buildStatItem('$_processingCount', '采购中', kInfoColor, () => _goToOrdersWithFilter('3')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ========== 供应商概览 ==========
  Widget _buildSupplierOverview() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Text(
              '🚚 供应商概览',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
            ),
          ),
          const Divider(height: 0.5, color: Color(0x0F000000)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            child: Row(
              children: [
                _buildStatItem('$_supplierTotal', '全部', kTextPrimary, () => context.go('/suppliers')),
                _buildStatItem('$_supplierActive', '合作中', kSuccessColor, () => _goToSuppliersWithFilter('1')),
                _buildStatItem('$_supplierInactive', '已停用', kTextTertiary, () => _goToSuppliersWithFilter('0')),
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

  // ========== 最近采购 ==========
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
                  '🛒 最近采购',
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
                    order['supplierName']?.toString() ?? '-',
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
                  _formatAmount(order['totalAmount']),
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

  String _formatAmount(dynamic amount) {
    final v = (amount as num?)?.toDouble() ?? 0;
    return v == 0 ? '¥0.00' : '¥${v.toStringAsFixed(2)}';
  }

  Color _statusColor(String status) {
    switch (status) {
      case '6':
        return kSuccessColor;
      case '9':
        return kTextTertiary;
      case '3':
      case '4':
        return kInfoColor;
      case '1':
        return kSuccessColor;
      case '2':
        return kErrorColor;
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
                const Color(0x1A007AFF),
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
              _openChangePassword),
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
            if (trailing != null) ...[trailing, const SizedBox(width: 4)],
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
    Storage.setString('purchaseOrderFilter', status);
    context.go('/orders');
  }

  void _goToSuppliersWithFilter(String status) {
    Storage.setString('supplierFilter', status);
    context.go('/suppliers');
  }

  /// 修改密码：3 个输入项且需要键盘避让，弹窗改为独立页面（返回 true 表示改成功）
  Future<void> _openChangePassword() async {
    final changed = await context.push<bool>('/change-password');
    if (changed != true || !mounted) return;
    AppToast.show(context, '密码修改成功', type: AppToastType.success);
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
      Storage.token = null;
      Storage.userInfo = null;
      context.go('/login');
    }
  }
}
