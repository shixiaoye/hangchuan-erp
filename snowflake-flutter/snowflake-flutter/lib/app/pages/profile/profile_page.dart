import 'package:flutter/material.dart';
import '../main_scaffold.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import '../../../common/api/upload_api.dart';
import '../../../common/utils/amount_formatter.dart';
import '../../providers/auth_provider.dart';
import '../../providers/tab_provider.dart';
import '../../providers/notification_provider.dart';
import '../../api/dashboard_api.dart';
import '../../api/intent_api.dart';
import '../../api/notification_api.dart';
import '../../api/upms_api.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../../../common/components/app_toast.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final TabRefreshNotifier _tabRefreshNotifier;

  // 今日任务
  int _todayTasks = 0;
  int _completedTasks = 0;
  double _taskProgress = 0;

  // 本月业绩概览（存原始金额，展示时统一格式化）
  double _monthlyRevenue = 0;
  int _pendingCount = 0;
  int _failedCount = 0;
  int _successCount = 0;

  // 业绩统计弹窗数据
  bool _showStatsDialog = false;
  int _totalNum = 0;
  double _totalAmount = 0;
  int _successNum = 0;
  double _successAmount = 0;
  int _pendingNum = 0;
  double _pendingAmount = 0;
  int _failedNum = 0;
  double _failedAmount = 0;

  // 意向单红点
  int _intentPendingCount = 0;

  // 系统消息未读数（红点）
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _tabRefreshNotifier = context.read<TabRefreshNotifier>();
    _tabRefreshNotifier.addListener(_onTabRefresh);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  void _onTabRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AuthProvider>().fetchUserInfo();
        _loadData();
      }
    });
  }

  Future<void> _loadData() async {
    await Future.wait([
      _loadDayTask(),
      _loadMonPerformance(),
      _loadPerformance(),
      _loadIntentPendingCount(),
      _loadUnreadCount(),
    ]);
  }

  Future<void> _loadDayTask() async {
    final res = await DashboardApi.dayTask();
    if (res.isSuccess && res.data != null && mounted) {
      final d = res.data!;
      setState(() {
        _todayTasks = (d['totalCount'] as num?)?.toInt() ?? 0;
        _completedTasks = (d['completedCount'] as num?)?.toInt() ?? 0;
        _taskProgress = _todayTasks > 0
            ? ((_completedTasks / _todayTasks) * 100)
            : 0;
      });
    }
  }

  Future<void> _loadMonPerformance() async {
    final res = await DashboardApi.monPerformance();
    if (res.isSuccess && res.data != null && mounted) {
      final d = res.data!;
      final totalAmt = (d['totalAmount'] as num?)?.toDouble() ?? 0;
      setState(() {
        _monthlyRevenue = totalAmt;
        _pendingCount = (d['pendingCount'] as num?)?.toInt() ?? 0;
        _failedCount = (d['failedCount'] as num?)?.toInt() ?? 0;
        _successCount = (d['successCount'] as num?)?.toInt() ?? 0;
      });
    }
  }

  Future<void> _loadPerformance() async {
    final res = await DashboardApi.performance();
    if (res.isSuccess && res.data != null && mounted) {
      final d = res.data!;
      setState(() {
        _failedAmount = _toAmount(d['failedAmount']);
        _failedNum = (d['failedCount'] as num?)?.toInt() ?? 0;
        _pendingAmount = _toAmount(d['pendingAmount']);
        _pendingNum = (d['pendingCount'] as num?)?.toInt() ?? 0;
        _successAmount = _toAmount(d['successAmount']);
        _successNum = (d['successCount'] as num?)?.toInt() ?? 0;
        _totalAmount = _toAmount(d['totalAmount']);
        _totalNum = (d['totalCount'] as num?)?.toInt() ?? 0;
      });
    }
  }

  double _toAmount(dynamic val) => (val as num?)?.toDouble() ?? 0;

  Future<void> _loadIntentPendingCount() async {
    final res = await IntentApi.pendingCount();
    if (res.isSuccess && mounted) {
      setState(() => _intentPendingCount = res.data ?? 0);
    }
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
    return Stack(
      children: [
        Scaffold(
          backgroundColor: const Color(0xFFF2F2F7),
          body: SafeArea(
            child: Consumer<AuthProvider>(
              builder: (context, auth, _) {
                return SingleChildScrollView(
                  // 底部避让悬浮 Dock（高度随导航安全区变化，见 dockReservedHeight）
                  padding: EdgeInsets.only(
                      top: 16,
                      left: 16,
                      right: 16,
                      bottom: dockReservedHeight(context)),
                  child: Column(
                    children: [
                      _buildUserCard(auth),
                      const SizedBox(height: 16),
                      _buildTaskCard(),
                      const SizedBox(height: 16),
                      _buildPerformanceCard(),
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
        ),
        if (_showStatsDialog) _buildStatsOverlay(),
      ],
    );
  }

  // ==================== 用户卡片 ====================

  Widget _buildUserCard(dynamic auth) {
    final nickName = auth.nickName as String? ?? '用户';
    final postName = auth.deptName as String? ?? '业务人员';
    final avatarUrl = auth.user?.avatar as String? ?? '';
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
              child: ClipOval(
                child: avatarUrl.isEmpty
                    ? Center(
                        child: Text(
                          nickName.isNotEmpty ? nickName.characters.first : '👤',
                          style: const TextStyle(fontSize: 32, color: Colors.white),
                        ),
                      )
                    : Image.network(
                        avatarUrl,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Center(
                          child: Text(
                            nickName.isNotEmpty
                                ? nickName.characters.first
                                : '👤',
                            style: const TextStyle(
                                fontSize: 32, color: Colors.white),
                          ),
                        ),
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

  // ==================== 今日任务卡片 ====================

  Widget _buildTaskCard() {
    return _buildGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(icon: '🎯', title: '今日任务', subtitle: "Today's Tasks"),
          const SizedBox(height: 16),
          Stack(
            children: [
              Column(
                children: [
                  // 任务数
                  Row(
                    children: [
                      Text(
                        '$_completedTasks',
                        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: Color(0xFF007AFF)),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '/ $_todayTasks 个任务',
                        style: const TextStyle(fontSize: 14, color: Color(0xFF8E8E93)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // 进度条
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      width: double.infinity,
                      height: 8,
                      color: const Color(0xFFF2F2F7),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: _taskProgress > 0 ? (_taskProgress / 100).clamp(0.0, 1.0) : 0,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            gradient: const LinearGradient(colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)], begin: Alignment.centerLeft, end: Alignment.centerRight),
                            boxShadow: [BoxShadow(color: const Color(0xFF007AFF).withValues(alpha: 0.4), blurRadius: 8)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              // 对勾水印
              Positioned(
                right: 0,
                top: 0,
                child: Text(
                  '✓',
                  style: TextStyle(fontSize: 48, color: const Color(0xFF007AFF).withValues(alpha: 0.2)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==================== 本月业绩卡片 ====================

  Widget _buildPerformanceCard() {
    return _buildGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(icon: '📈', title: '本月业绩', subtitle: 'Monthly Performance'),
          const SizedBox(height: 16),
          // 业绩金额
          Row(
            children: [
              const Text('💰', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              Text(
                AmountFormatter.compact(_monthlyRevenue),
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: Color(0xFF34C759)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 统计详情
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0x14000000), width: 0.5)),
            ),
            child: Row(
              children: [
                Expanded(child: _buildStatItem('已生效', _successCount, const Color(0xFF34C759))),
                Expanded(child: _buildStatItem('待审核', _pendingCount, const Color(0xFFFF9500))),
                Expanded(child: _buildStatItem('失败签约', _failedCount, const Color(0xFFFF3B30))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, int count, Color color) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
        ),
        const SizedBox(height: 4),
        Text(
          '$count',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: color),
        ),
      ],
    );
  }

  // ==================== 快捷入口 ====================

  Widget _buildQuickActions() {
    return _buildGlassCard(
      padding: 8,
      child: Column(
        children: [
          _buildActionItem(
            icon: '📅',
            iconBg: const Color(0xFFFF9500),
            text: '业绩统计详情',
            onTap: () => setState(() => _showStatsDialog = true),
          ),
          const Divider(height: 0.5, color: Color(0x14000000), indent: 12, endIndent: 12),
          _buildActionItem(
            icon: '⚡',
            iconBg: const Color(0xFFFF9500),
            text: '我的意向单',
            badge: _intentPendingCount,
            onTap: () => context.push('/intent-list'),
          ),
          const Divider(height: 0.5, color: Color(0x14000000), indent: 12, endIndent: 12),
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
          _buildSettingItem(icon: '⚙️', iconBg: const Color(0xFF8E8E93), text: '设置', onTap: () => context.push('/settings')),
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

  // ==================== 业绩统计详情弹窗 ====================

  Widget _buildStatsOverlay() {
    return Stack(
      children: [
        // 遮罩层
        GestureDetector(
          onTap: () => setState(() => _showStatsDialog = false),
          child: Container(color: Colors.black.withValues(alpha: 0.4)),
        ),
        // 弹窗
        Center(
          child: Container(
            width: MediaQuery.of(context).size.width * 0.85,
            constraints: const BoxConstraints(maxWidth: 375),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 60, offset: const Offset(0, 20)),
                BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 24, offset: const Offset(0, 8)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 头部
                Container(
                  padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: Color(0xFFF0F0F0), width: 1)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40, height: 40,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F4F8),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Center(child: Text('📊', style: TextStyle(fontSize: 20))),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('业绩统计详情', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E))),
                                SizedBox(height: 2),
                                Text('Performance Statistics', style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _showStatsDialog = false),
                            child: Container(
                              width: 32, height: 32,
                              decoration: const BoxDecoration(color: Color(0xFFF2F2F7), shape: BoxShape.circle),
                              child: const Center(child: Text('✕', style: TextStyle(fontSize: 20, color: Color(0xFF8E8E93)))),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      // 总数据
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                const Text('总签约数', style: TextStyle(fontSize: 14, color: Color(0xFF8E8E93))),
                                const SizedBox(height: 8),
                                Text('$_totalNum', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E))),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                const Text('总金额', style: TextStyle(fontSize: 14, color: Color(0xFF8E8E93))),
                                const SizedBox(height: 8),
                                Text(AmountFormatter.compact(_totalAmount), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Color(0xFF34C759))),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // 内容区域
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.45),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        _buildStatSection(
                          bgColor: const Color(0xFFE8F5E9),
                          iconBg: const Color(0xFFC8E6C9),
                          icon: '✅',
                          title: '已生效',
                          count: _successNum,
                          amount: _successAmount,
                        ),
                        const SizedBox(height: 16),
                        _buildStatSection(
                          bgColor: const Color(0xFFFFF3E0),
                          iconBg: const Color(0xFFFFE0B2),
                          icon: '⏳',
                          title: '待审核',
                          count: _pendingNum,
                          amount: _pendingAmount,
                          countColor: const Color(0xFFFF9500),
                        ),
                        const SizedBox(height: 16),
                        _buildStatSection(
                          bgColor: const Color(0xFFFFEBEE),
                          iconBg: const Color(0xFFFFCDD2),
                          icon: '❌',
                          title: '失败签约',
                          count: _failedNum,
                          amount: _failedAmount,
                          countColor: const Color(0xFFFF3B30),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatSection({
    required Color bgColor,
    required Color iconBg,
    required String icon,
    required String title,
    required int count,
    required double amount,
    Color countColor = const Color(0xFF1C1C1E),
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 36, height: 36,
                    decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
                    child: Center(child: Text(icon, style: const TextStyle(fontSize: 16))),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    title,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('$count', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: countColor)),
                  const SizedBox(width: 4),
                  const Text('单', style: TextStyle(fontSize: 14, color: Color(0xFF8E8E93))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('签约金额', style: TextStyle(fontSize: 14, color: Color(0xFF8E8E93))),
              Text(
                AmountFormatter.compact(amount),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
              ),
            ],
          ),
        ],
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

  Widget _buildCardHeader({
    required String icon,
    required String title,
    required String subtitle,
  }) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: const Color(0xFF007AFF).withValues(alpha: 0.1),
            border: Border.all(color: const Color(0xFF007AFF).withValues(alpha: 0.3), width: 1),
          ),
          child: Center(child: Text(icon, style: const TextStyle(fontSize: 20))),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
          ],
        ),
      ],
    );
  }

  // ==================== 更新头像 ====================

  Future<void> _updateAvatar() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    final cdnUrl = await UploadApi.uploadImage(File(picked.path));
    if (cdnUrl == null) {
      if (mounted) {
        AppToast.show(context, '头像上传失败，请重试', type: AppToastType.error);
      }
      return;
    }

    // 上传成功后必须把 CDN 地址写回用户资料，否则只刷新也看不到新头像
    final res = await UpmsApi.updateAvatar(cdnUrl);
    if (!mounted) return;
    if (res.isSuccess) {
      await context.read<AuthProvider>().fetchUserInfo();
      if (!mounted) return;
      AppToast.show(context, '头像已更新', type: AppToastType.success);
    } else {
      AppToast.show(context, res.msg ?? '头像保存失败', type: AppToastType.error);
    }
  }
}
