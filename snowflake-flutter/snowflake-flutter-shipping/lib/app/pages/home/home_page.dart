import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../api/shipping_api.dart';
import '../../providers/tab_provider.dart';

/// 发货端工作台 — 统计 + 快捷入口 + 最近发货单
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final TabRefreshNotifier _tabRefreshNotifier;
  String _userName = '';

  // 发货统计
  int _totalCount = 0;
  int _pendingCount = 0;
  int _doneCount = 0;

  // 最近发货单
  bool _listLoading = false;
  final List<Map<String, dynamic>> _recentList = [];

  static const _statusNames = {'0': '待发货', '1': '已发货', '9': '已取消'};

  String statusName(String s) => _statusNames[s] ?? '未知';

  Color statusColor(String s) {
    switch (s) {
      case '1':
        return kSuccessColor;
      case '9':
        return kTextTertiary;
      default:
        return kWarningColor;
    }
  }

  @override
  void initState() {
    super.initState();
    _tabRefreshNotifier = context.read<TabRefreshNotifier>();
    _tabRefreshNotifier.addListener(_onTabRefresh);
    _loadUserInfo();
    _loadData();
  }

  /// 切回工作台 Tab 时重新拉取统计与最近发货单
  void _onTabRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadData();
    });
  }

  @override
  void dispose() {
    _tabRefreshNotifier.removeListener(_onTabRefresh);
    super.dispose();
  }

  void _loadUserInfo() {
    final userInfoStr = Storage.userInfo;
    if (userInfoStr != null) {
      try {
        final info = jsonDecode(userInfoStr) as Map<String, dynamic>;
        _userName = (info['nickName'] ?? info['userName'] ?? '') as String;
      } catch (_) {}
    }
  }

  Future<void> _loadData() async {
    await Future.wait([_loadStats(), _loadRecent()]);
  }

  Future<void> _loadStats() async {
    try {
      final res = await ShippingApi.stats();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _totalCount = (res.data!['total'] as num?)?.toInt() ?? 0;
          _pendingCount = (res.data!['pending'] as num?)?.toInt() ?? 0;
          _doneCount = (res.data!['done'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (e) {
      debugPrint('工作台-加载统计失败: $e');
    }
  }

  Future<void> _loadRecent() async {
    setState(() => _listLoading = true);
    try {
      final res = await ShippingApi.list(pageNum: 1, pageSize: 5);
      if (mounted && res.isSuccess && res.data != null) {
        final rows = res.data!['rows'] as List<dynamic>? ?? [];
        setState(() {
          _recentList.clear();
          _recentList.addAll(
            rows.take(5).map((e) => e as Map<String, dynamic>),
          );
        });
      }
    } catch (e) {
      debugPrint('工作台-加载最近失败: $e');
    } finally {
      if (mounted) setState(() => _listLoading = false);
    }
  }

  String _formatTon(dynamic v) {
    final d = (v as num?)?.toDouble() ?? 0;
    return d.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false,
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 140),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: MediaQuery.of(context).padding.top + 8),
                _buildGreetingCard(),
                const SizedBox(height: 16),
                _buildStatsGrid(),
                const SizedBox(height: 20),
                _buildQuickActions(),
                const SizedBox(height: 20),
                _buildRecentList(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGreetingCard() {
    final hour = DateTime.now().hour;
    String greeting;
    if (hour < 6) {
      greeting = '夜深了，';
    } else if (hour < 9) {
      greeting = '早上好，';
    } else if (hour < 12) {
      greeting = '上午好，';
    } else if (hour < 14) {
      greeting = '中午好，';
    } else if (hour < 18) {
      greeting = '下午好，';
    } else {
      greeting = '晚上好，';
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                greeting,
                style: const TextStyle(fontSize: 15, color: kTextSecondary),
              ),
              const SizedBox(height: 4),
              Text(
                _userName.isNotEmpty ? _userName : '发货主管',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1C1C1E),
                ),
              ),
            ],
          ),
          const Text('🚚', style: TextStyle(fontSize: 40)),
        ],
      ),
    );
  }

  Widget _buildStatsGrid() {
    final stats = [
      _StatItem(
        icon: '📋',
        label: '全部',
        value: '$_totalCount',
        color: kTextPrimary,
        filter: '',
      ),
      _StatItem(
        icon: '⏳',
        label: '待发货',
        value: '$_pendingCount',
        color: kWarningColor,
        filter: '0',
      ),
      _StatItem(
        icon: '✅',
        label: '已发货',
        value: '$_doneCount',
        color: kSuccessColor,
        filter: '1',
      ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final item in stats)
            Expanded(
              child: GestureDetector(
                onTap: () => _goToShippingWithFilter(item.filter),
                child: Container(
                  margin: EdgeInsets.only(
                    left: item == stats.first ? 0 : 6,
                    right: item == stats.last ? 0 : 6,
                  ),
                  padding: const EdgeInsets.all(16),
                  decoration: _glassDecoration(),
                  child: Column(
                    children: [
                      Text(item.icon, style: const TextStyle(fontSize: 28)),
                      const SizedBox(height: 8),
                      Text(
                        item.value,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: item.color,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.label,
                        style: const TextStyle(
                          fontSize: 12,
                          color: kTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '快捷操作',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1C1C1E),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildAction(
                '🚚',
                '新建发货',
                const Color(0x1A2563EB),
                () => context.push('/shipping/create'),
              ),
              const SizedBox(width: 12),
              _buildAction(
                '📋',
                '发货单列表',
                const Color(0x1A007AFF),
                () => _goToShipping(),
              ),
              const SizedBox(width: 12),
              _buildAction(
                '🔍',
                '选择订单',
                const Color(0x1A34C759),
                () => context.push('/shipping/create'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAction(String icon, String label, Color bg, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: _glassDecoration(),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text(icon, style: const TextStyle(fontSize: 22)),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF1C1C1E),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecentList() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '最近发货单',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1C1C1E),
                ),
              ),
              GestureDetector(
                onTap: () => _goToShipping(),
                child: const Text(
                  '查看全部 ›',
                  style: TextStyle(fontSize: 14, color: kInfoColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_listLoading)
            _buildLoading()
          else if (_recentList.isEmpty)
            _buildEmpty()
          else
            Container(
              decoration: _glassDecoration(),
              child: Column(
                children: [
                  for (var i = 0; i < _recentList.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        height: 0.5,
                        indent: 72,
                        color: Color(0x0A000000),
                      ),
                    _buildRecentItem(_recentList[i]),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRecentItem(Map<String, dynamic> item) {
    final status = '${item['status']}';
    final color = statusColor(status);
    return InkWell(
      onTap: () async {
        await context.push('/shipping/${item['id']}');
        // 从详情页返回后刷新工作台，避免统计与最近发货单是旧数据
        if (mounted) _loadData();
      },
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Center(
                child: Text('🚚', style: TextStyle(fontSize: 18)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['shippingNo']?.toString() ?? '#${item['id']}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1C1C1E),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item['projectName'] ?? ''} ${item['productionOrderNo'] ?? ''}',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    statusName(status),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_formatTon(item['totalWeightTon'])} 吨',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: const Center(
        child: Column(
          children: [
            Text('🚚', style: TextStyle(fontSize: 48)),
            SizedBox(height: 8),
            Text(
              '暂无发货单',
              style: TextStyle(fontSize: 14, color: kTextSecondary),
            ),
          ],
        ),
      ),
    );
  }

  void _goToShippingWithFilter(String status) {
    Storage.setString('shippingFilter', status);
    _goToShipping();
  }

  /// 进入发货单 Tab 前先通知刷新，避免切到已缓存的列表页看到旧数据
  void _goToShipping() {
    context.read<TabRefreshNotifier>().triggerRefresh();
    context.go('/shipping');
  }

  BoxDecoration _glassDecoration() {
    return BoxDecoration(
      color: Colors.white.withOpacity(0.6),
      borderRadius: BorderRadius.circular(20),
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
    );
  }
}

class _StatItem {
  final String icon;
  final String label;
  final String value;
  final Color color;
  final String filter;

  const _StatItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.filter,
  });
}
