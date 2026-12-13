import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../../common/utils/tab_refresh.dart';
import '../../api/purchase_api.dart';

/// 采购端工作台 — 完整复刻小程序采购端工作台（home.vue）
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // 用户信息
  String _userName = '';

  // 采购统计
  int _pendingCount = 0;
  int _approvedCount = 0;
  int _partialCount = 0;
  int _completedCount = 0;

  // 待处理任务
  bool _tasksLoading = false;
  final List<Map<String, dynamic>> _tasks = [];

  // 缺料待办数（待采购）
  int _shortagePending = 0;

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
    _loadData();
    // 切换 Tab 回到工作台时刷新
    TabRefresh.register(0, _loadData);
  }

  @override
  void dispose() {
    TabRefresh.unregister(0);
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
    await Future.wait([
      _loadStats(),
      _loadTasks(),
    ]);
  }

  // ========== 统计数据 ==========
  Future<void> _loadStats() async {
    try {
      final res = await PurchaseApi.orderStatistics();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _pendingCount = (res.data!['pending'] as num?)?.toInt() ?? 0;
          _approvedCount = (res.data!['approved'] as num?)?.toInt() ?? 0;
          _partialCount = (res.data!['partialReceived'] as num?)?.toInt() ?? 0;
          _completedCount = (res.data!['completed'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (e) {
      debugPrint('工作台-加载统计失败: $e');
    }
    // 缺料池统计（待采购数徽标）
    try {
      final sRes = await PurchaseApi.shortageSummary();
      if (mounted && sRes.isSuccess && sRes.data != null) {
        setState(() {
          _shortagePending = (sRes.data!['pending'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (e) {
      debugPrint('工作台-加载缺料统计失败: $e');
    }
  }

  // ========== 待处理任务 ==========
  Future<void> _loadTasks() async {
    setState(() => _tasksLoading = true);
    try {
      final res = await PurchaseApi.listOrders(pageNum: 1, pageSize: 10);
      if (mounted && res.isSuccess && res.data != null) {
        final rows = res.data!['rows'] as List<dynamic>? ?? [];
        setState(() {
          _tasks.clear();
          final inProgress = <String>['0', '1', '3', '4'];
          for (final item in rows) {
            final order = item as Map<String, dynamic>;
            final status = '${order['status']}';
            if (!inProgress.contains(status)) continue;
            _tasks.add({
              'id': order['id'],
              'orderNo': order['orderNo'] ?? order['id'],
              'supplierName': order['supplierName'] ?? '未指定供应商',
              'totalAmount': order['totalAmount'] ?? 0,
              'status': status,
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

  // 任务状态样式（待审核/已审核/采购中/待到货）
  (String, String, Color) _taskStatus(String status) {
    switch (status) {
      case '0':
        return ('待审核', '📝', kInfoColor);
      case '1':
        return ('已审核', '✅', kSuccessColor);
      case '3':
        return ('采购中', '🚚', kPurpleColor);
      case '4':
        return ('待到货', '📦', kWarningColor);
      default:
        return ('处理中', '⏳', kWarningColor);
    }
  }

  // 订单状态名称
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

  String statusName(String status) => _statusNames[status] ?? '未知';

  String _formatAmount(dynamic amount) {
    final v = (amount as num?)?.toDouble() ?? 0;
    return v == 0 ? '¥0.00' : '¥${v.toStringAsFixed(2)}';
  }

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
                _userName.isNotEmpty ? _userName : '采购专员',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
              ),
            ],
          ),
          const Text('👋', style: TextStyle(fontSize: 40)),
        ],
      ),
    );
  }

  // ========== 统计卡片（2x2 宫格） ==========
  Widget _buildStatsGrid() {
    final stats = [
      _StatItem(icon: '⏳', label: '待审核', value: '$_pendingCount', color: kWarningColor, filter: '0'),
      _StatItem(icon: '✅', label: '已审批', value: '$_approvedCount', color: kSuccessColor, filter: '1'),
      _StatItem(icon: '🚚', label: '采购中', value: '$_partialCount', color: kInfoColor, filter: '3'),
      _StatItem(icon: '📦', label: '已完成', value: '$_completedCount', color: kPurpleColor, filter: '6'),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          for (var row = 0; row < 2; row++) ...[
            if (row > 0) const SizedBox(height: 12),
            Row(
              children: [
                for (var col = 0; col < 2; col++)
                  Expanded(
                    child: _buildStatCard(stats[row * 2 + col], isLast: col == 1),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCard(_StatItem item, {required bool isLast}) {
    return GestureDetector(
      onTap: () => _goToOrdersWithFilter(item.filter),
      child: Container(
        margin: EdgeInsets.only(right: isLast ? 0 : 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, 4)),
          ],
        ),
        child: Row(
          children: [
            Text(item.icon, style: const TextStyle(fontSize: 26)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.value,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: item.color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.label,
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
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
              _buildAction('📋', '采购订单', const Color(0x1A007AFF), () => context.go('/orders')),
              const SizedBox(width: 12),
              _buildAction('📝', '采购申请', const Color(0x1AFF9500), () => context.go('/requests')),
              const SizedBox(width: 12),
              _buildAction('🚚', '供应商', const Color(0x1A34C759), () => context.go('/suppliers')),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildAction('⚠️', '缺料待办', const Color(0x1AFF3B30), () => context.push('/shortage'), badge: _shortagePending),
              const SizedBox(width: 12),
              _buildAction('📦', '待到货', const Color(0x1A5856D6), () => _goToOrdersWithFilter('4')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAction(String icon, String label, Color bg, VoidCallback onTap, {int badge = 0}) {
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
              Stack(
                clipBehavior: Clip.none,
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
                  if (badge > 0)
                    Positioned(
                      top: -6,
                      right: -10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: kErrorColor,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: Text(
                          badge > 99 ? '99+' : '$badge',
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.white),
                        ),
                      ),
                    ),
                ],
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
                    '采购订单 #${task['orderNo']}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${task['supplierName']}',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 状态 + 金额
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
                  _formatAmount(task['totalAmount']),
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

  // 跳转采购单 Tab 并携带状态筛选
  void _goToOrdersWithFilter(String status) {
    Storage.setString('purchaseOrderFilter', status);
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
