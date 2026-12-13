import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/empty_state.dart';
import '../../providers/admin_dashboard_provider.dart';
import '../../providers/tab_provider.dart';

/// 管理端首页看板：收支 + 待审合同 + 生产进度 + 仓库物料
class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  late final TabRefreshNotifier _tabRefreshNotifier;
  // 趋势图横向滚动：首次进入定位到最近月份（最右端）
  final ScrollController _trendScroll = ScrollController();
  bool _trendScrolled = false;

  @override
  void initState() {
    super.initState();
    _tabRefreshNotifier = context.read<TabRefreshNotifier>();
    _tabRefreshNotifier.addListener(_onTabRefresh);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AdminDashboardProvider>().load(refresh: true);
    });
  }

  void _onTabRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AdminDashboardProvider>().load(refresh: true);
      }
    });
  }

  @override
  void dispose() {
    _tabRefreshNotifier.removeListener(_onTabRefresh);
    _trendScroll.dispose();
    super.dispose();
  }

  String _money(num v) {
    if (v >= 100000000) return '${(v / 100000000).toStringAsFixed(2)}亿';
    if (v >= 10000) return '${(v / 10000).toStringAsFixed(1)}万';
    return v.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdminDashboardProvider>();
    final production = provider.production;
    final warehouse = provider.warehouse;

    final pendingProd = _intOf(production?['pendingProductionCount']);
    final inProgressProd = _intOf(production?['inProgressCount']);
    final completedProd = _intOf(production?['completedCount']);

    final warnCount = _intOf(warehouse?['warningCount']);
    final materialTypeCount = _intOf(warehouse?['materialTypeCount']);
    final totalQty = _numOf(warehouse?['totalQuantity']);

    return Scaffold(
      backgroundColor: kBackgroundColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => provider.load(refresh: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            // 底部预留 Dock 悬浮导航高度（82+12+余量），避免最后一条被遮挡
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
            children: [
              // 标题区
              const Row(
                children: [
                  Icon(Icons.insights, color: kPrimaryColor, size: 22),
                  SizedBox(width: 8),
                  Text('经营看板',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: kTextPrimary)),
                ],
              ),
              const SizedBox(height: 16),

              // ===== 收支卡片 =====
              _buildFinanceCard(provider),

              const SizedBox(height: 12),

              // ===== 以往月份合同数据 =====
              _buildHistoryMonthsCard(provider),

              const SizedBox(height: 12),

              // ===== 待审合同 + 快捷入口 =====
              Row(children: [
                Expanded(
                  child: _buildEntryCard(
                    icon: Icons.assignment_late_outlined,
                    iconColor: kErrorColor,
                    title: '待审合同',
                    value: '${provider.pendingContractCount}',
                    subtitle: '需要您审核',
                    onTap: () => context.go('/contract-review'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildEntryCard(
                    icon: Icons.speaker_notes_outlined,
                    iconColor: kWarningColor,
                    title: '跟进总数',
                    value: '${provider.followUpTotal}',
                    subtitle: '全部业务员跟进',
                    onTap: () => context.go('/follow-up-manage'),
                  ),
                ),
              ]),

              const SizedBox(height: 12),

              // ===== 生产进度 =====
              _buildSectionCard(
                title: '生产进度',
                icon: Icons.factory_outlined,
                onTap: () => context.go('/production-progress'),
                child: Row(
                  children: [
                    _buildStatItem('待生产', pendingProd, kInfoColor),
                    _buildStatItem('生产中', inProgressProd, kWarningColor),
                    _buildStatItem('已完成', completedProd, kSuccessColor),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // ===== 仓库物料 =====
              _buildSectionCard(
                title: '仓库物料',
                icon: Icons.inventory_2_outlined,
                onTap: () => context.go('/warehouse-overview'),
                child: Row(
                  children: [
                    _buildStatItem('物料种类', materialTypeCount, kInfoColor),
                    _buildStatItem('总库存量', totalQty, kPrimaryColor),
                    _buildStatItem('低库存预警', warnCount,
                        warnCount > 0 ? kErrorColor : kSuccessColor),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // ===== 收入趋势（近 12 个月）=====
              _buildTrendCard(provider),

              const SizedBox(height: 12),

              // 底部说明
              Center(
                child: Text('数据来自业务/生产/仓库服务，下拉刷新',
                    style: TextStyle(fontSize: 12, color: kTextTertiary)),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ===== 收支卡片 =====
  Widget _buildFinanceCard(AdminDashboardProvider provider) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF586CF4), Color(0xFF7B8AFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: kPrimaryColor.withOpacity(0.3),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('本月合同金额（元）',
              style: TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 6),
          Text(
            _money(provider.monthContractAmount),
            style: const TextStyle(
                color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _financeSubItem('已收', provider.monthPaidAmount),
              ),
              Container(width: 1, height: 30, color: Colors.white24),
              Expanded(
                child: _financeSubItem('未收', provider.monthUnpaidAmount),
              ),
              Container(width: 1, height: 30, color: Colors.white24),
              Expanded(
                child: _financeSubItem('合同数', provider.monthContractCount),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===== 以往月份合同数据 =====
  Widget _buildHistoryMonthsCard(AdminDashboardProvider provider) {
    // 近 12 个月倒序（最近在前），剔除本月与全零月份
    final now = DateTime.now();
    final thisMonth = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final months = _fillTrend12(provider.trend)
        .reversed
        .where((t) => t['month'] != thisMonth)
        .where((t) =>
            _numOf(t['contractAmount']) > 0 ||
            _numOf(t['paidAmount']) > 0 ||
            _numOf(t['unpaidAmount']) > 0)
        .toList();
    const headerStyle = TextStyle(fontSize: 11, color: kTextTertiary);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.history, color: kPrimaryColor, size: 18),
              SizedBox(width: 6),
              Text('以往月份合同数据（元）',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          if (months.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('暂无历史数据',
                    style: TextStyle(fontSize: 12, color: kTextSecondary)),
              ),
            )
          else ...[
            // 表头
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  SizedBox(width: 64, child: Text('月份', style: headerStyle)),
                  Expanded(
                      child: Text('金额',
                          textAlign: TextAlign.right, style: headerStyle)),
                  Expanded(
                      child: Text('已收',
                          textAlign: TextAlign.right, style: headerStyle)),
                  Expanded(
                      child: Text('未收',
                          textAlign: TextAlign.right, style: headerStyle)),
                  Expanded(
                      child: Text('合同数',
                          textAlign: TextAlign.right, style: headerStyle)),
                ],
              ),
            ),
            for (final t in months)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    SizedBox(
                      width: 64,
                      child: Text(_monthLabel(t['month']),
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                    Expanded(
                      child: Text(_money(_numOf(t['contractAmount'])),
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 13)),
                    ),
                    Expanded(
                      child: Text(_money(_numOf(t['paidAmount'])),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                              fontSize: 13, color: kSuccessColor)),
                    ),
                    Expanded(
                      child: Text(_money(_numOf(t['unpaidAmount'])),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                              fontSize: 13, color: kWarningColor)),
                    ),
                    Expanded(
                      child: Text('${_intOf(t['contractCount'])}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _financeSubItem(String label, num value) {
    return Column(
      children: [
        Text(
          _money(value),
          style: const TextStyle(
              color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ],
    );
  }

  // ===== 快捷入口卡（待审合同/跟进）=====
  Widget _buildEntryCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String value,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: kCardColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(height: 12),
              Text(value,
                  style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: kTextPrimary)),
              const SizedBox(height: 2),
              Text(title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
              Text(subtitle,
                  style: TextStyle(fontSize: 11, color: kTextSecondary)),
            ],
          ),
        ),
      ),
    );
  }

  // ===== 分区卡片（生产/仓库）=====
  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Material(
      color: kCardColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: kPrimaryColor, size: 18),
                  const SizedBox(width: 6),
                  Text(title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  const Icon(Icons.chevron_right,
                      color: kTextTertiary, size: 20),
                ],
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, num value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text('$value',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 12, color: kTextSecondary)),
        ],
      ),
    );
  }

  // ===== 收入趋势 =====
  Widget _buildTrendCard(AdminDashboardProvider provider) {
    final trend = _fillTrend12(provider.trend);
    final maxVal = trend.fold<double>(1, (m, t) {
      final v = t['contractAmount'];
      return v is num && v.toDouble() > m ? v.toDouble() : m;
    });

    // 首次进入定位到最近月份（最右端）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_trendScroll.hasClients && !_trendScrolled) {
        _trendScroll.jumpTo(_trendScroll.position.maxScrollExtent);
        _trendScrolled = true;
      }
    });

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Text('近 12 个月收入趋势（元）',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              Spacer(),
              Text('左右滑动',
                  style: TextStyle(fontSize: 11, color: kTextTertiary)),
            ],
          ),
          const SizedBox(height: 16),
          if (trend.isEmpty)
            const SizedBox(height: 80, child: EmptyState(message: '暂无收入数据'))
          else
            SizedBox(
              height: 150,
              child: SingleChildScrollView(
                controller: _trendScroll,
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final t in trend) _buildTrendBar(t, maxVal),
                  ],
                ),
              ),
            ),
          // 图例
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: kSuccessColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 4),
              const Text('已收',
                  style: TextStyle(fontSize: 11, color: kTextSecondary)),
              const SizedBox(width: 16),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF586CF4), Color(0xFF9AA6FF)],
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 4),
              const Text('未收',
                  style: TextStyle(fontSize: 11, color: kTextSecondary)),
            ],
          ),
        ],
      ),
    );
  }

  // ===== 趋势单柱：堆叠双色（底部绿色=已收，上部蓝色渐变=未收）=====
  Widget _buildTrendBar(Map<String, dynamic> t, double maxVal) {
    final amt = ((t['contractAmount'] as num?) ?? 0).toDouble();
    final paid = ((t['paidAmount'] as num?) ?? 0).toDouble();
    final unpaid = ((t['unpaidAmount'] as num?) ?? 0).toDouble();
    final greenH = 80 * paid / maxVal;
    final blueH = 80 * unpaid / maxVal;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: SizedBox(
        width: 56,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _shortMoney(amt),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 9),
            ),
            const SizedBox(height: 2),
            // 堆叠柱：绿段（已收）在底，蓝段（未收）在上，总高=合同金额；0 数据月份显示灰色矮柱
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (amt > 0) ...[
                  Container(
                    height: blueH,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF586CF4), Color(0xFF9AA6FF)],
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                      ),
                      borderRadius: BorderRadius.vertical(
                        top: const Radius.circular(4),
                        bottom:
                            greenH > 0 ? Radius.zero : const Radius.circular(4),
                      ),
                    ),
                  ),
                  Container(
                    height: greenH,
                    decoration: BoxDecoration(
                      color: kSuccessColor,
                      borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(4)),
                    ),
                  ),
                ] else
                  // 无数据月份：灰色矮柱占位，避免空白怪异
                  Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE4E7F0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                const SizedBox(height: 28),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _monthLabel(t['month']),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 9),
            ),
          ],
        ),
      ),
    );
  }

  /// 把接口返回的趋势补全为近 12 个月（无数据月份补 0）
  List<Map<String, dynamic>> _fillTrend12(List<dynamic> trend) {
    final map = <String, dynamic>{};
    for (final t in trend) {
      if (t is Map<String, dynamic>) {
        final m = t['month'];
        if (m is String) map[m] = t;
      }
    }
    final now = DateTime.now();
    final result = <Map<String, dynamic>>[];
    for (var i = 11; i >= 0; i--) {
      final d = DateTime(now.year, now.month - i);
      final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
      result.add(map[key] as Map<String, dynamic>? ??
          {
            'month': key,
            'contractCount': 0,
            'contractAmount': 0,
            'paidAmount': 0,
            'unpaidAmount': 0,
          });
    }
    return result;
  }

  /// 月份展示："2026-07" → "26/07"（趋势图横滑时区分年份）
  String _monthLabel(dynamic v) {
    final s = (v as String? ?? '');
    if (s.length >= 7) {
      return '${s.substring(2, 4)}/${s.substring(5, 7)}';
    }
    return s;
  }

  String _shortMoney(dynamic v) {
    final n = v is num ? v.toDouble() : 0.0;
    if (n >= 100000000) return '${(n / 100000000).toStringAsFixed(0)}亿';
    if (n >= 10000) return '${(n / 10000).toStringAsFixed(0)}万';
    return n.toStringAsFixed(0);
  }

  int _intOf(dynamic v) => v is num ? v.toInt() : 0;
  double _numOf(dynamic v) => v is num ? v.toDouble() : 0;
}
