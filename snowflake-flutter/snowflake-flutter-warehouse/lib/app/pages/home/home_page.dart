import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/warehouse_api.dart';

/// 仓库端工作台 — 完整复刻小程序仓库角色工作台
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // 用户信息
  String _userName = '';

  // 仓库统计数据
  bool _statsLoading = false;
  int _inStockCount = 0;     // 在库物料种类
  int _lowStockCount = 0;    // 低库存数量
  int _outStockCount = 0;    // 缺货数量
  int _totalStock = 0;       // 库存总量

  // 待处理任务
  bool _tasksLoading = false;
  final List<Map<String, dynamic>> _tasks = [];

  // 最近操作
  bool _opsLoading = false;
  final List<Map<String, dynamic>> _recentOps = [];

  // 状态栏文字：顶部蓝色卡片区域用白色，滚动出卡片后切换深色（沉浸式顶部）
  bool _darkStatusBar = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    await Future.wait([
      _loadStats(),
      _loadTasks(),
      _loadRecentOps(),
    ]);
  }

  // ========== 统计数据 ==========
  Future<void> _loadStats() async {
    setState(() => _statsLoading = true);
    try {
      final statsRes = await WarehouseApi.inventoryStats();
      final warningRes = await WarehouseApi.inventoryWarning(threshold: 10);
      final zeroRes = await WarehouseApi.inventoryWarning(threshold: 0);
      if (mounted) {
        setState(() {
          if (statsRes.isSuccess && statsRes.data != null) {
            final data = statsRes.data!;
            _inStockCount = ((data['totalMaterials'] ?? data['materialTypeCount']) as num?)?.toInt() ?? 0;
            _totalStock = (data['totalQuantity'] as num?)?.toInt() ?? 0;
          }
          if (warningRes.isSuccess && warningRes.data != null) {
            _lowStockCount = warningRes.data!.length;
          }
          // 缺货数量：独立查询库存 <= 0 的物料
          if (zeroRes.isSuccess && zeroRes.data != null) {
            _outStockCount = zeroRes.data!.length;
          }
        });
      }
    } catch (e) {
      debugPrint('工作台-加载统计数据失败: $e');
    } finally {
      if (mounted) setState(() => _statsLoading = false);
    }
  }

  // ========== 待处理任务 ==========
  Future<void> _loadTasks() async {
    setState(() => _tasksLoading = true);
    try {
      final res = await WarehouseApi.listRecords(pageNum: 1, pageSize: 10);
      if (mounted) {
        setState(() {
          if (res.isSuccess && res.data != null) {
            final rows = res.data!['rows'] as List<dynamic>? ?? [];
            _tasks.clear();
            for (final item in rows) {
              final record = item as Map<String, dynamic>;
              final type = record['recordType'];
              final isIn = type == 1 || type == '1';
              _tasks.add({
                'id': record['id'],
                'type': isIn ? 'in' : 'out',
                'title': (record['recordNo'] ?? record['orderNo'])?.toString() ?? '#${record['id']}',
                'material': record['materialName'] ?? '',
                'quantity': record['quantity']?.toString() ?? '-',
                'time': _formatTime(record['createTime']),
              });
            }
            _tasks.sort((a, b) => (b['time'] ?? '').compareTo(a['time'] ?? ''));
          }
        });
      }
    } catch (e) {
      debugPrint('工作台-加载任务失败: $e');
    } finally {
      if (mounted) setState(() => _tasksLoading = false);
    }
  }

  // ========== 最近操作 ==========
  Future<void> _loadRecentOps() async {
    setState(() => _opsLoading = true);
    try {
      final res = await WarehouseApi.listRecords(pageNum: 1, pageSize: 10);
      if (mounted) {
        setState(() {
          if (res.isSuccess && res.data != null) {
            final rows = res.data!['rows'] as List<dynamic>? ?? [];
            _recentOps.clear();
            for (final item in rows) {
              final record = item as Map<String, dynamic>;
              final type = record['recordType'];
              final isIn = type == 1 || type == '1';
              _recentOps.add({
                'id': 'op_${record['id']}',
                'type': isIn ? 'in' : 'out',
                'material': record['materialName'] ?? '',
                'quantity': record['quantity']?.toString() ?? '-',
                'operator': (record['operator'] ?? record['createBy'] ?? '管理员').toString(),
                'time': _formatTime(record['createTime']),
              });
            }
            _recentOps.sort((a, b) => (b['time'] ?? '').compareTo(a['time'] ?? ''));
          }
        });
      }
    } catch (e) {
      debugPrint('工作台-加载最近操作失败: $e');
    } finally {
      if (mounted) setState(() => _opsLoading = false);
    }
  }

  String _formatTime(dynamic time) {
    if (time == null) return '-';
    var s = time.toString().trim();
    if (s.isEmpty) return '-';
    // 兼容 RFC3339（2026-11-07T10:10:35+08:00）：先把 T 换成空格再截到分
    if (s.contains('T')) s = s.replaceFirst('T', ' ');
    s = s.length >= 16 ? s.substring(0, 16) : s;
    // Go time.Time 零值（无数据时返回 0001-01-01）
    if (s.startsWith('0001-01-01') || s.startsWith('0000-00-00')) return '-';
    return s;
  }

  // ========== 构建 ==========
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _darkStatusBar
          ? SystemUiOverlayStyle.dark
          : const SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: Brightness.light,
              statusBarBrightness: Brightness.dark,
            ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        body: SafeArea(
          top: false, // 沉浸式：内容延伸到状态栏后面
          bottom: false, // 内容滚到屏幕底部，Dock 下方不留背景带
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              // 滚动越过头部卡片后切深色状态栏文字，回到顶部切白色（带滞回避免抖动）
              if (n.metrics.pixels > 160 && !_darkStatusBar) {
                setState(() => _darkStatusBar = true);
              } else if (n.metrics.pixels < 90 && _darkStatusBar) {
                setState(() => _darkStatusBar = false);
              }
              return false;
            },
            child: RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                // 底部避让 Dock：滚动到底最后信息不被遮挡
                padding: const EdgeInsets.only(bottom: 140),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 顶部与屏幕间距：避让灵动岛/信号/时间（滚动时随内容上移，沉浸无背景带）
                    SizedBox(height: MediaQuery.of(context).padding.top + 8),
                    _buildUserHeader(),
                    // 用户卡片与快捷操作间距收紧
                    const SizedBox(height: 8),
                    _buildQuickActions(),
                    // 快捷操作与仓库概览间距收紧
                    const SizedBox(height: 8),
                    _buildStatsGrid(),
                    // 仓库概览与待处理任务间距（4→12，卡片上下留出呼吸空间）
                    const SizedBox(height: 12),
                    _buildPendingTasks(),
                    const SizedBox(height: 16),
                    _buildRecentOperations(),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ========== 用户头部 ==========
  Widget _buildUserHeader() {
    final now = DateTime.now();
    final weekdays = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
    final weekday = weekdays[now.weekday % 7];
    final dateStr = '${now.month}月${now.day}日';
    final day = now.day.toString();
    final months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    final month = months[now.month - 1];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: kInfoColor.withOpacity(0.2), blurRadius: 32, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 左侧：问候+日期
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$weekday好，',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w300,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _userName.isNotEmpty ? _userName : '仓库管理员',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      dateStr,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              // 右侧：日期卡片
              Container(
                width: 64,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      day,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      month,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ========== 快捷操作 ==========
  Widget _buildQuickActions() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, 4)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildAction('🚚', '收货单', () => context.push('/warehouse/submit-list')),
            _buildAction('📦', '入库登记', () => context.push('/warehouse/inbound-list')),
            _buildAction('📋', '领料管理', () => context.push('/warehouse/requisition-list')),
            _buildAction('📤', '出库记录', () => context.push('/warehouse/outbound-list')),
          ],
        ),
      ),
    );
  }

  Widget _buildAction(String icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: kInfoColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(child: Text(icon, style: const TextStyle(fontSize: 22))),
            ),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kTextPrimary)),
          ],
        ),
      ),
    );
  }

  // ========== 仓库统计（2x2 渐变卡片） ==========
  Widget _buildStatsGrid() {
    final stats = [
      _StatItem(icon: '📦', label: '在库物料', value: '$_inStockCount', unit: '种',
        colors: const [Color(0xFF409EFF), Color(0xFF337ECC)]),
      _StatItem(icon: '⚠️', label: '低库存', value: '$_lowStockCount', unit: '种',
        colors: const [Color(0xFFE6A23C), Color(0xFFC78D2E)]),
      _StatItem(icon: '🚫', label: '缺货', value: '$_outStockCount', unit: '种',
        colors: const [Color(0xFFF56C6C), Color(0xFFD85656)]),
      _StatItem(icon: '📊', label: '库存总量', value: '$_totalStock', unit: '',
        colors: const [Color(0xFF67C23A), Color(0xFF529B2E)]),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('📊', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
              const Text('仓库概览',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: kTextPrimary)),
            ],
          ),
          // 标题与下方统计卡片间距（4→12，卡片上下留出呼吸空间）
          const SizedBox(height: 12),
          if (_statsLoading)
            _buildLoadingCard()
          else
            // GridView 在 shrinkWrap 下第一行卡片前有异常空白，改用手动 Row/Column 布局（间距精确可控）
            Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _buildStatCard(stats[0])),
                    const SizedBox(width: 10),
                    Expanded(child: _buildStatCard(stats[1])),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _buildStatCard(stats[2])),
                    const SizedBox(width: 10),
                    Expanded(child: _buildStatCard(stats[3])),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildStatCard(_StatItem item) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: item.colors,
        ),
        boxShadow: [
          BoxShadow(
            color: item.colors[0].withOpacity(0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(item.icon, style: const TextStyle(fontSize: 28)),
          const SizedBox(height: 8),
          Text(
            '${item.value}${item.unit}',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            item.label,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withOpacity(0.85),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingCard() {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }

  // ========== 待处理任务 ==========
  Widget _buildPendingTasks() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.6),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, 4)),
          ],
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Text('📋', style: TextStyle(fontSize: 16)),
                    SizedBox(width: 6),
                    Text('待处理任务', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
                  ],
                ),
                GestureDetector(
                  onTap: () => context.push('/warehouse/inbound-list'),
                  child: const Text('查看全部 >', style: TextStyle(fontSize: 13, color: kTextSecondary)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_tasksLoading)
              _buildLoadingRow()
            else if (_tasks.isEmpty)
              _buildEmptyRow('📦', '暂无待处理任务')
            else
              ...List.generate(_tasks.length > 5 ? 5 : _tasks.length, (i) {
                final task = _tasks[i];
                final isIn = task['type'] == 'in';
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: i > 0
                      ? const BoxDecoration(
                          border: Border(top: BorderSide(color: Color(0x0A000000), width: 0.5)))
                      : null,
                  child: Row(
                    children: [
                      // 类型标签
                      Container(
                        width: 60,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: (isIn ? kInfoColor : kWarningColor).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: (isIn ? kInfoColor : kWarningColor).withOpacity(0.3),
                            width: 0.5,
                          ),
                        ),
                        child: Text(
                          isIn ? '入库' : '出库',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isIn ? kInfoColor : kWarningColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // 信息
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              task['title'] ?? '',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kTextPrimary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Text(
                                  task['material'] ?? '',
                                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  task['quantity'] ?? '',
                                  style: const TextStyle(fontSize: 12, color: kInfoColor, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        task['time'] ?? '',
                        style: const TextStyle(fontSize: 11, color: kTextTertiary),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  // ========== 最近操作 ==========
  Widget _buildRecentOperations() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.6),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, 4)),
          ],
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Text('🕐', style: TextStyle(fontSize: 16)),
                SizedBox(width: 6),
                Text('最近操作', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
              ],
            ),
            const SizedBox(height: 12),
            if (_opsLoading)
              _buildLoadingRow()
            else if (_recentOps.isEmpty)
              _buildEmptyRow('📋', '暂无操作记录')
            else
              ...List.generate(_recentOps.length > 5 ? 5 : _recentOps.length, (i) {
                final op = _recentOps[i];
                final isIn = op['type'] == 'in';
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: i > 0
                      ? const BoxDecoration(
                          border: Border(top: BorderSide(color: Color(0x0A000000), width: 0.5)))
                      : null,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 类型标签
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (isIn ? kInfoColor : kWarningColor).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: (isIn ? kInfoColor : kWarningColor).withOpacity(0.2),
                            width: 0.5,
                          ),
                        ),
                        child: Text(
                          isIn ? '入库' : '出库',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isIn ? kInfoColor : kWarningColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // 信息
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    op['material'] ?? '',
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: kTextPrimary),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  op['quantity'] ?? '',
                                  style: const TextStyle(fontSize: 13, color: kInfoColor, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Text(
                                  op['operator'] ?? '',
                                  style: const TextStyle(fontSize: 11, color: kTextSecondary),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  op['time'] ?? '',
                                  style: const TextStyle(fontSize: 11, color: kTextTertiary),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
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

}

class _StatItem {
  final String icon;
  final String label;
  final String value;
  final String unit;
  final List<Color> colors;

  const _StatItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.colors,
  });
}
