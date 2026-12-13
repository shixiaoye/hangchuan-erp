import 'package:flutter/material.dart';
import '../main_scaffold.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../common/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/tab_provider.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final TabRefreshNotifier _tabRefreshNotifier;

  @override
  void initState() {
    super.initState();
    _tabRefreshNotifier = context.read<TabRefreshNotifier>();
    _tabRefreshNotifier.addListener(_onTabRefresh);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DashboardProvider>().loadDashboard();
      context.read<AuthProvider>().fetchUserInfo();
    });
  }

  void _onTabRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<DashboardProvider>().loadDashboard();
        context.read<AuthProvider>().fetchUserInfo();
      }
    });
  }

  @override
  void dispose() {
    _tabRefreshNotifier.removeListener(_onTabRefresh);
    super.dispose();
  }

  String _getWeekday() {
    final weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    return weekdays[DateTime.now().weekday - 1];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        child: Consumer2<DashboardProvider, AuthProvider>(
        builder: (context, dashboard, auth, _) {
          return RefreshIndicator(
            onRefresh: dashboard.loadDashboard,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              // 底部避让悬浮 Dock（高度随导航安全区变化，见 dockReservedHeight）
              padding: EdgeInsets.fromLTRB(16, 16, 16, dockReservedHeight(context)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildUserHeader(auth),
                  const SizedBox(height: 20),
                  _buildStatusStats(dashboard),
                  const SizedBox(height: 24),
                  _buildSectionHeader('跟进提醒', dashboard.todayFollowUps.length, () {
                    context.go('/follow-up');
                  }),
                  const SizedBox(height: 8),
                  if (dashboard.todayFollowUps.isEmpty)
                    _buildEmptyState('⏰', '暂无待办事项', true)
                  else
                    ...dashboard.todayFollowUps.take(5).map((e) => _buildFollowUpItem(e)),
                  const SizedBox(height: 24),
                  _buildSectionHeader('重点信息', dashboard.keyCompanies.length, () {
                    context.go('/customer');
                  }),
                  const SizedBox(height: 8),
                  if (dashboard.keyCompanies.isEmpty)
                    _buildEmptyState('⭐', '暂无重点提醒', true)
                  else
                    ...dashboard.keyCompanies.take(5).map((e) => _buildCompanyItem(e)),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          );
        },
      ),
      ),
    );
  }

  Widget _buildEmptyState(String icon, String text, [bool centered = false]) {
    final content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(icon, style: const TextStyle(fontSize: 32)),
        const SizedBox(height: 8),
        Text(text, style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 14)),
      ],
    );
    if (centered) {
      return SizedBox(
        width: double.infinity,
        height: 120,
        child: content,
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      child: content,
    );
  }

  Widget _buildUserHeader(AuthProvider auth) {
    final now = DateTime.now();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [Color(0xFF667EEA), Color(0xFF764BA2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF667EEA).withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -20, right: -20,
            child: Container(width: 100, height: 100,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
            ),
          ),
          Positioned(
            bottom: -30, left: -10,
            child: Container(width: 80, height: 80,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.06)),
            ),
          ),
          Padding(
            // 日期只在右侧日历块出现一次（原先“星期一 / 2026年10月26日 / 26 10月”三处重复），
            // 头部压到两行，把纵向空间让给下面的统计与列表
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        auth.deptName.isNotEmpty
                            ? '${_getWeekday()} · ${auth.deptName}'
                            : _getWeekday(),
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        auth.nickName.isNotEmpty ? '你好，${auth.nickName}' : '你好，用户',
                        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 56, height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('${now.year}', style: const TextStyle(color: Colors.white38, fontSize: 9, height: 1.2)),
                      Text('${now.day}', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold, height: 1.15)),
                      Text('${now.month}月', style: const TextStyle(color: Colors.white70, fontSize: 10, height: 1.2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusStats(DashboardProvider dashboard) {
    final stats = [
      // 卡片数字是 follow_status=2 的条数，落地必须带同一过滤条件，否则点进去看到的
      // 明细（列表默认「全部」）与卡片数字对不上
      _StatCardData('待跟进', '${dashboard.followUpCount}', '⏰', const Color(0xFFFF9500), const Color(0xFFFF6B35), () => context.go('/follow-up?status=2')),
      // 卡片数字是 follow_status=4（跟进处于“意向客户”状态）的条数，落地页必须用同一
      // 口径；原先跳 /intent-list 是另一张表（意向单），数字与明细对不上
      _StatCardData('意向客户', '${dashboard.intentionCount}', '❤️', const Color(0xFFFF3B30), const Color(0xFFC0392B), () => context.go('/follow-up?status=4')),
      _StatCardData('完成跟进', '${dashboard.successCount}', '✅', const Color(0xFF34C759), const Color(0xFF28A745), () => context.go('/follow-up?status=6')),
      _StatCardData('所有', '${dashboard.totalFollowUpCount}', '📋', const Color(0xFF007AFF), const Color(0xFF0056D6), () => context.go('/follow-up')),
    ];
    // 四张卡只覆盖 follow_status 2/4/6 三个桶，与「所有」不是相加关系：差额落在
    // 初步接触(1)、跟进中(3) 等状态上。不标注的话用户会以为数字丢了
    // （实测 2+0+4=6 而「所有」=17，差额 11 = 初步接触 8 + 跟进中 3）。
    final otherCount = dashboard.totalFollowUpCount -
        (dashboard.followUpCount + dashboard.intentionCount + dashboard.successCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: stats.map((s) => Expanded(child: _buildStatCard(s))).toList(),
        ),
        if (otherCount > 0)
          GestureDetector(
            onTap: () => context.go('/follow-up'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '另有 $otherCount 条其他状态跟进（如初步接触、跟进中）',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF8E8E93)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Text(
                    '查看全部 ›',
                    style: TextStyle(fontSize: 11, color: Color(0xFF8E8E93)),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStatCard(_StatCardData data) {
    return GestureDetector(
      onTap: data.onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [data.color, data.darkColor],
          begin: Alignment.topLeft, end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: data.color.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        children: [
          Text(data.icon, style: const TextStyle(fontSize: 22)),
          const SizedBox(height: 8),
          Text(data.value, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(data.label, style: const TextStyle(color: Colors.white70, fontSize: 11),
            textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, int count, VoidCallback onTap) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
            if (count > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: kPrimaryColor, borderRadius: BorderRadius.circular(10)),
                child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ],
          ],
        ),
        GestureDetector(
          onTap: onTap,
          child: const Text('查看全部 >', style: TextStyle(color: kPrimaryColor, fontSize: 13)),
        ),
      ],
    );
  }

  Widget _buildFollowUpItem(dynamic item) {
    final String customerName = item.customerName ?? '';
    final String content = item.content ?? '';
    final String handler = item.handler ?? '';
    final String contact = item.contact ?? '';
    final String contactMobile = item.contactMobile ?? '';
    final String createTime = item.createTime ?? '';
    final String nextFollowTime = item.nextFollowTime ?? '';
    final String nextFollowDesc = item.nextFollowDesc ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🏢', style: TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Expanded(child: Text(customerName.isEmpty ? '未知公司' : customerName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xFFFF9500).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('⏰', style: TextStyle(fontSize: 10)),
                    const SizedBox(width: 3),
                    Text(_formatTime(createTime), style: const TextStyle(color: Color(0xFFFF9500), fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
          if (content.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity, padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFF2F2F7), borderRadius: BorderRadius.circular(8)),
              child: Text(content, style: const TextStyle(color: Color(0xFF3C3C43), fontSize: 13), maxLines: 3, overflow: TextOverflow.ellipsis),
            ),
          ],
          // 下次跟进信息（有值时展示）
          if (nextFollowTime.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: kPrimaryColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('📅', style: TextStyle(fontSize: 12)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '下次跟进：${_formatTimeNoSec(nextFollowTime)}${nextFollowDesc.isNotEmpty ? ' · $nextFollowDesc' : ''}',
                      style: const TextStyle(color: kPrimaryColor, fontSize: 12, fontWeight: FontWeight.w500),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(width: 28, height: 28,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF5856D6), Color(0xFF7B79E8)],
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(
                        handler.isNotEmpty ? handler.characters.first : '?',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(handler.isNotEmpty ? handler : '未知业务员',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                  if (contact.isNotEmpty && contact != handler) ...[
                    const SizedBox(width: 8),
                    Text(contact, style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 12)),
                  ],
                ],
              ),
              GestureDetector(
                onTap: () => _handleCall(contactMobile.isNotEmpty ? contactMobile : contact),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0xFF34C759).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
                  child: const Row(
                    children: [
                      Text('📞', style: TextStyle(fontSize: 12)),
                      SizedBox(width: 4),
                      Text('拨打', style: TextStyle(color: Color(0xFF34C759), fontSize: 12, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompanyItem(dynamic item) {
    final String name = item.customerName ?? '';
    final String contact = item.contact ?? '';
    final String phone = item.phone ?? '';
    final int companyType = item.companyType ?? 0;
    // 联系人与电话并到一行（原先各占一行，单条卡片高约 120 逻辑 px，5 条就吃掉约 2/3 首屏）
    final detail = [
      if (contact.isNotEmpty) contact,
      if (phone.isNotEmpty) phone,
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('⭐', style: TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Expanded(child: Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xFFFF9500).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('⚠️', style: TextStyle(fontSize: 10)),
                    const SizedBox(width: 3),
                    Text(companyType >= 2 ? '重点' : '普通', style: const TextStyle(color: Color(0xFFFF9500), fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  detail.isEmpty ? '无联系方式' : detail,
                  style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              GestureDetector(
                onTap: () => _handleCall(phone),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: kPrimaryColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
                  child: const Row(
                    children: [
                      Text('📞', style: TextStyle(fontSize: 12)),
                      SizedBox(width: 4),
                      Text('联系', style: TextStyle(color: kPrimaryColor, fontSize: 12, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatTime(String? time) {
    if (time == null || time.isEmpty) return '-';
    try {
      final dt = DateTime.parse(time).toLocal();
      final y = dt.year.toString();
      final M = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      final s = dt.second.toString().padLeft(2, '0');
      return '$y-$M-$d $h:$m:$s';
    } catch (_) {
      return time.length >= 19 ? time.substring(0, 19) : time;
    }
  }

  /// 下次跟进时间格式（年月日时分，无秒）
  String _formatTimeNoSec(String? time) {
    if (time == null || time.isEmpty) return '-';
    try {
      final dt = DateTime.parse(time).toLocal();
      final y = dt.year.toString();
      final M = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return '$y-$M-$d $h:$m';
    } catch (_) {
      return time.length >= 16 ? time.substring(0, 16) : time;
    }
  }

  void _handleCall(String phone) async {
    if (phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('拨打电话'),
            content: Text(phone),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                },
                child: const Text('呼叫'),
              ),
            ],
          ),
        );
      }
    }
  }
}

class _StatCardData {
  final String label;
  final String value;
  final String icon;
  final Color color;
  final Color darkColor;
  final VoidCallback? onTap;

  _StatCardData(this.label, this.value, this.icon, this.color, this.darkColor, this.onTap);
}
