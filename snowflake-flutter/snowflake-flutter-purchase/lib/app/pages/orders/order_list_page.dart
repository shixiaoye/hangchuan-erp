import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../../common/utils/tab_refresh.dart';
import '../../api/purchase_api.dart';

/// 采购订单列表（Tab 页）— 复刻小程序 purchase-order/list.vue
class OrderListPage extends StatefulWidget {
  const OrderListPage({super.key});

  @override
  State<OrderListPage> createState() => _OrderListPageState();
}

class _OrderListPageState extends State<OrderListPage> {
  String _currentTab = '';
  final List<Map<String, dynamic>> _orders = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 20;

  // 统计
  int _totalCount = 0;
  int _pendingCount = 0;
  int _approvedCount = 0;
  int _completedCount = 0;

  static const _statusTabs = [
    _StatusTab(key: '', name: '全部', icon: '📋'),
    _StatusTab(key: '0', name: '待审核', icon: '⏳'),
    _StatusTab(key: '1', name: '已审批', icon: '✅'),
    _StatusTab(key: '3', name: '执行中', icon: '🚚'),
    _StatusTab(key: '4', name: '部分到货', icon: '📦'),
    _StatusTab(key: '6', name: '已完成', icon: '🎉'),
    _StatusTab(key: '9', name: '已取消', icon: '❌'),
  ];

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

  @override
  void initState() {
    super.initState();
    // 读取首页/我的传递的筛选条件
    final filter = Storage.getString('purchaseOrderFilter');
    if (filter != null && filter.isNotEmpty) {
      _currentTab = filter;
      Storage.remove('purchaseOrderFilter');
    }
    _loadData();
    // 切换 Tab 回到采购单时刷新
    TabRefresh.register(1, _loadData);
  }

  @override
  void dispose() {
    TabRefresh.unregister(1);
    super.dispose();
  }

  String statusName(dynamic status) => _statusNames['${status ?? ''}'] ?? '未知';

  Color statusColor(String status) {
    switch (status) {
      case '1':
      case '5':
        return kSuccessColor;
      case '2':
        return kErrorColor;
      case '3':
        return kInfoColor;
      case '4':
        return kPurpleColor;
      case '6':
        return kSuccessColor;
      case '9':
        return kTextTertiary;
      default:
        return kWarningColor;
    }
  }

  Future<void> _loadData() async {
    await Future.wait([_loadStats(), _loadOrders()]);
  }

  Future<void> _loadStats() async {
    try {
      final res = await PurchaseApi.orderStatistics();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _totalCount = (res.data!['total'] as num?)?.toInt() ?? 0;
          _pendingCount = (res.data!['pending'] as num?)?.toInt() ?? 0;
          _approvedCount = (res.data!['approved'] as num?)?.toInt() ?? 0;
          _completedCount = (res.data!['completed'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (e) {
      debugPrint('订单列表-加载统计失败: $e');
    }
  }

  Future<void> _loadOrders() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final res = await PurchaseApi.listOrders(
        pageNum: _pageNum,
        pageSize: _pageSize,
        status: _currentTab.isEmpty ? null : _currentTab,
      );
      if (mounted && res.isSuccess && res.data != null) {
        final rows = (res.data!['rows'] as List<dynamic>? ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        setState(() {
          if (_pageNum == 1) {
            _orders
              ..clear()
              ..addAll(rows);
          } else {
            _orders.addAll(rows);
          }
          _hasMore = rows.length >= _pageSize;
        });
      }
    } catch (e) {
      debugPrint('订单列表-加载失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onRefresh() async {
    _pageNum = 1;
    await _loadData();
  }

  void _onLoadMore() {
    if (!_hasMore || _loading) return;
    _pageNum++;
    _loadOrders();
  }

  void _switchTab(String key) {
    if (_currentTab == key) return;
    setState(() {
      _currentTab = key;
      _pageNum = 1;
      _hasMore = true;
      _orders.clear();
    });
    _loadOrders();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            SizedBox(height: MediaQuery.of(context).padding.top + 8),
            // 导航标题
            const Center(
              child: Text(
                '采购订单',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
              ),
            ),
            const SizedBox(height: 12),
            _buildStatsCard(),
            const SizedBox(height: 12),
            _buildStatusTabs(),
            const SizedBox(height: 4),
            // 列表
            Expanded(
              child: RefreshIndicator(
                onRefresh: _onRefresh,
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.pixels >= n.metrics.maxScrollExtent - 60) {
                      _onLoadMore();
                    }
                    return false;
                  },
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 140),
                    itemCount: _orders.length + (_loading || _hasMore ? 1 : 0) + 1,
                    itemBuilder: (context, index) {
                      if (index == 0 && _orders.isEmpty && !_loading) {
                        return _buildEmpty();
                      }
                      if (index < _orders.length) {
                        return _buildOrderCard(_orders[index]);
                      }
                      if (index == _orders.length && _hasMore) {
                        return _buildLoadingFooter();
                      }
                      return _buildNoMore();
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ========== 统计卡片 ==========
  Widget _buildStatsCard() {
    final stats = [
      _StatItem(label: '全部', value: '$_totalCount', color: kTextPrimary, filter: ''),
      _StatItem(label: '待审核', value: '$_pendingCount', color: kWarningColor, filter: '0'),
      _StatItem(label: '已审批', value: '$_approvedCount', color: kSuccessColor, filter: '1'),
      _StatItem(label: '已完成', value: '$_completedCount', color: kPurpleColor, filter: '6'),
    ];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: _glassDecoration(),
      child: Row(
        children: [
          for (final item in stats)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _switchTab(item.filter),
                child: Column(
                  children: [
                    Text(
                      item.value,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: item.color),
                    ),
                    const SizedBox(height: 2),
                    Text(item.label, style: const TextStyle(fontSize: 12, color: kTextSecondary)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ========== 状态 Tab ==========
  Widget _buildStatusTabs() {
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _statusTabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final tab = _statusTabs[index];
          final isActive = tab.key == _currentTab;
          return GestureDetector(
            onTap: () => _switchTab(tab.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: isActive ? kInfoColor : Colors.white.withOpacity(0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isActive ? kInfoColor : Colors.white.withOpacity(0.8),
                  width: 0.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tab.icon, style: const TextStyle(fontSize: 14)),
                  const SizedBox(width: 4),
                  Text(
                    tab.name,
                    style: TextStyle(
                      fontSize: 13,
                      color: isActive ? Colors.white : kTextSecondary,
                      fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ========== 订单卡片 ==========
  Widget _buildOrderCard(Map<String, dynamic> order) {
    final status = '${order['status']}';
    final name = statusName(status);
    final color = statusColor(status);

    return GestureDetector(
      onTap: () => context.push('/orders/${order['id']}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: _glassDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 头部：单号 + 状态
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    order['orderNo']?.toString() ?? '#${order['id']}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    name,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // 信息行
            _buildInfoRow('供应商', order['supplierName']?.toString() ?? '-'),
            _buildInfoRow('采购金额', _formatAmount(order['totalAmount'])),
            _buildInfoRow('创建时间', _formatTime(order['createTime'])),
            const SizedBox(height: 10),
            // 底部
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0x0A000000), width: 0.5)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      order['remark']?.toString() ?? '暂无备注',
                      style: const TextStyle(fontSize: 12, color: kTextSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text('查看详情 ›', style: TextStyle(fontSize: 13, color: kInfoColor)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 70,
            child: Text(label, style: const TextStyle(fontSize: 13, color: kTextSecondary)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, color: Color(0xFF1C1C1E)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  String _formatAmount(dynamic amount) {
    final v = (amount as num?)?.toDouble() ?? 0;
    return v == 0 ? '¥0.00' : '¥${v.toStringAsFixed(2)}';
  }

  String _formatTime(dynamic time) {
    if (time == null) return '-';
    final s = time.toString();
    if (s.length >= 19) return s.substring(0, 19).replaceAll('T', ' ');
    return s;
  }

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: const [
          Text('📋', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text('暂无采购订单数据', style: TextStyle(fontSize: 14, color: kTextSecondary)),
        ],
      ),
    );
  }

  Widget _buildLoadingFooter() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }

  Widget _buildNoMore() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: const Center(
        child: Text('— 没有更多了 —', style: TextStyle(fontSize: 13, color: kTextSecondary)),
      ),
    );
  }

  BoxDecoration _glassDecoration() {
    return BoxDecoration(
      color: Colors.white.withOpacity(0.6),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
      boxShadow: [
        BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
      ],
    );
  }
}

class _StatusTab {
  final String key;
  final String name;
  final String icon;

  const _StatusTab({required this.key, required this.name, required this.icon});
}

class _StatItem {
  final String label;
  final String value;
  final Color color;
  final String filter;

  const _StatItem({
    required this.label,
    required this.value,
    required this.color,
    required this.filter,
  });
}
