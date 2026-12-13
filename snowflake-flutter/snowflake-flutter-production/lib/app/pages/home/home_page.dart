import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../api/production_api.dart';

/// 生产端工作台 — 完整复刻小程序生产端工作台
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // 用户信息
  String _userName = '';

  // 生产统计
  int _pendingCount = 0;
  int _inProgressCount = 0;
  int _completedCount = 0;

  // 待处理任务
  bool _tasksLoading = false;
  final List<Map<String, dynamic>> _tasks = [];

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
    _loadData();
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
    await Future.wait([
      _loadStats(),
      _loadTasks(),
    ]);
  }

  // ========== 统计数据 ==========
  Future<void> _loadStats() async {
    try {
      final res = await ProductionApi.orderStatistics();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _pendingCount = (res.data!['pendingProductionCount'] as num?)?.toInt() ?? 0;
          _inProgressCount = (res.data!['inProgressCount'] as num?)?.toInt() ?? 0;
          _completedCount = (res.data!['completedCount'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (e) {
      debugPrint('工作台-加载统计失败: $e');
    }
  }

  // ========== 待处理任务 ==========
  Future<void> _loadTasks() async {
    setState(() => _tasksLoading = true);
    try {
      final res = await ProductionApi.listOrders(pageNum: 1, pageSize: 10);
      if (mounted && res.isSuccess && res.data != null) {
        final rows = res.data!['rows'] as List<dynamic>? ?? [];
        setState(() {
          _tasks.clear();
          final inProgress = <String>['0', '1', '2', '3', '4'];
          for (final item in rows) {
            final order = item as Map<String, dynamic>;
            final status = '${order['status']}';
            if (!inProgress.contains(status)) continue;
            _tasks.add({
              'id': order['id'],
              'orderNo': order['orderNo'] ?? order['id'],
              'productName': order['productName'] ?? '未指定产品',
              'status': status,
              'time': _formatTime(order['createTime']),
            });
            if (_tasks.length >= 5) break;
          }
        });
      }
    } catch (e) {
      debugPrint('工作台-加载任务失败: $e');
    } finally {
      if (mounted) setState(() => _tasksLoading = false);
    }
  }

  String _formatTime(dynamic time) {
    if (time == null) return '-';
    final s = time.toString();
    if (s.length >= 16) return s.substring(5, 16).replaceAll('T', ' ');
    return s;
  }

  // 任务状态样式
  (String, String, Color) _taskStatus(String status) {
    switch (status) {
      case '4':
        return ('生产中', '🏭', kPurpleColor);
      case '1':
        return ('待审核', '📝', kInfoColor);
      case '2':
      case '3':
        return ('待生产', '⏳', kWarningColor);
      default:
        return ('待生产', '⏳', kWarningColor);
    }
  }

  // 订单状态名称
  static const _statusNames = {
    '0': '待生产',
    '1': '待审核',
    '2': '待生产',
    '3': '已审核',
    '4': '生产中',
    '5': '已完成',
    '9': '已取消',
  };

  String statusName(String status) => _statusNames[status] ?? '未知';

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
            // 底部避让 Dock：滚动到底最后信息不被遮挡
            padding: const EdgeInsets.only(bottom: 140),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 顶部与屏幕间距：避让灵动岛/信号/时间
                SizedBox(height: MediaQuery.of(context).padding.top + 8),
                _buildGreetingCard(),
                const SizedBox(height: 16),
                _buildStatsGrid(),
                const SizedBox(height: 20),
                _buildQuickActions(),
                const SizedBox(height: 20),
                _buildPendingTasks(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ========== 问候卡片 ==========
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
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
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
                _userName.isNotEmpty ? _userName : '生产主管',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
              ),
            ],
          ),
          const Text('👋', style: TextStyle(fontSize: 40)),
        ],
      ),
    );
  }

  // ========== 统计卡片（3 列） ==========
  Widget _buildStatsGrid() {
    final stats = [
      _StatItem(icon: '⏳', label: '待生产', value: '$_pendingCount', color: kWarningColor, filter: '0'),
      _StatItem(icon: '🏭', label: '生产中', value: '$_inProgressCount', color: kInfoColor, filter: '4'),
      _StatItem(icon: '✅', label: '已完成', value: '$_completedCount', color: kSuccessColor, filter: '5'),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final item in stats)
            Expanded(
              child: GestureDetector(
                onTap: () => _goToOrdersWithFilter(item.filter),
                child: Container(
                  margin: EdgeInsets.only(
                    left: item == stats.first ? 0 : 6,
                    right: item == stats.last ? 0 : 6,
                  ),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, 4)),
                    ],
                  ),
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
                        style: const TextStyle(fontSize: 12, color: kTextSecondary),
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

  // ========== 快捷操作 ==========
  Widget _buildQuickActions() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '快捷操作',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildAction('📋', '生产订单', const Color(0x1A007AFF), () => context.go('/orders')),
              const SizedBox(width: 12),
              _buildAction('📦', 'BOM清单', const Color(0x1A34C759), () => context.go('/boms')),
              const SizedBox(width: 12),
              _buildAction('📈', '生产进度', const Color(0x1AFF9500), () => context.push('/production-progress')),
              const SizedBox(width: 12),
              _buildAction('🔩', '构件管理', const Color(0x1A5856D6), () => context.push('/components')),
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
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.6),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, 4)),
            ],
          ),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(child: Text(icon, style: const TextStyle(fontSize: 22))),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ========== 待处理任务 ==========
  Widget _buildPendingTasks() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '待处理任务',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
              ),
              GestureDetector(
                onTap: () => context.go('/orders'),
                child: const Text('查看全部 ›', style: TextStyle(fontSize: 14, color: kInfoColor)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_tasksLoading)
            _buildLoadingRow()
          else if (_tasks.isEmpty)
            _buildEmptyRow('📦', '暂无待处理任务')
          else
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.6),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, 4)),
                ],
              ),
              child: Column(
                children: [
                  for (var i = 0; i < _tasks.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 0.5, indent: 72, color: Color(0x0A000000)),
                    _buildTaskItem(_tasks[i]),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTaskItem(Map<String, dynamic> task) {
    final (statusText, statusIcon, statusColor) = _taskStatus('${task['status']}');
    return InkWell(
      onTap: () => context.push('/orders/${task['id']}'),
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            // 状态图标
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(child: Text(statusIcon, style: const TextStyle(fontSize: 18))),
            ),
            const SizedBox(width: 12),
            // 信息
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '生产订单 #${task['orderNo']}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    task['productName'] ?? '',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 状态 + 时间
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: statusColor),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  task['time'] ?? '',
                  style: const TextStyle(fontSize: 11, color: kTextSecondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingRow() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: const Center(
        child: SizedBox(
          width: 20, height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }

  Widget _buildEmptyRow(String icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Center(
        child: Column(
          children: [
            Text(icon, style: const TextStyle(fontSize: 48)),
            const SizedBox(height: 8),
            Text(text, style: const TextStyle(fontSize: 14, color: kTextSecondary)),
          ],
        ),
      ),
    );
  }

  // 跳转生产单 Tab 并携带状态筛选
  void _goToOrdersWithFilter(String status) {
    Storage.setString('productionOrderFilter', status);
    context.go('/orders');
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
