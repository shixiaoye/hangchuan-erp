import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/purchase_api.dart';

/// 采购申请列表 — 复刻小程序 purchase-request/list.vue
class RequestListPage extends StatefulWidget {
  const RequestListPage({super.key});

  @override
  State<RequestListPage> createState() => _RequestListPageState();
}

class _RequestListPageState extends State<RequestListPage> {
  String _currentTab = '';
  final List<Map<String, dynamic>> _requests = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 20;

  // 统计
  int _totalCount = 0;
  int _pendingCount = 0;
  int _approvedCount = 0;
  int _convertedCount = 0;

  static const _statusTabs = [
    _StatusTab(key: '', name: '全部', icon: '📋'),
    _StatusTab(key: '0', name: '待审核', icon: '⏳'),
    _StatusTab(key: '1', name: '已审核', icon: '✅'),
    _StatusTab(key: '2', name: '已驳回', icon: '❌'),
    _StatusTab(key: '3', name: '已转单', icon: '🔄'),
  ];

  static const _statusNames = {
    '0': '待审核',
    '1': '已审核',
    '2': '已驳回',
    '3': '已转单',
  };

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  String statusName(dynamic status) => _statusNames['${status ?? ''}'] ?? '未知';

  Color statusColor(String status) {
    switch (status) {
      case '1':
        return kSuccessColor;
      case '2':
        return kErrorColor;
      case '3':
        return kInfoColor;
      default:
        return kWarningColor;
    }
  }

  String priorityName(dynamic priority) {
    switch ('${priority ?? ''}') {
      case '1':
        return '紧急';
      case '2':
        return '重要';
      default:
        return '一般';
    }
  }

  Color priorityColor(dynamic priority) {
    switch ('${priority ?? ''}') {
      case '1':
        return kErrorColor;
      case '2':
        return kWarningColor;
      default:
        return kTextSecondary;
    }
  }

  Future<void> _loadData() async {
    await Future.wait([_loadStats(), _loadRequests()]);
  }

  Future<void> _loadStats() async {
    try {
      final res = await PurchaseApi.requestStatistics();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _totalCount = (res.data!['total'] as num?)?.toInt() ?? 0;
          _pendingCount = (res.data!['pending'] as num?)?.toInt() ?? 0;
          _approvedCount = (res.data!['approved'] as num?)?.toInt() ?? 0;
          _convertedCount = (res.data!['converted'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (e) {
      debugPrint('申请列表-加载统计失败: $e');
    }
  }

  Future<void> _loadRequests() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final res = await PurchaseApi.listRequests(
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
            _requests
              ..clear()
              ..addAll(rows);
          } else {
            _requests.addAll(rows);
          }
          _hasMore = rows.length >= _pageSize;
        });
      }
    } catch (e) {
      debugPrint('申请列表-加载失败: $e');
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
    _loadRequests();
  }

  void _switchTab(String key) {
    if (_currentTab == key) return;
    setState(() {
      _currentTab = key;
      _pageNum = 1;
      _hasMore = true;
      _requests.clear();
    });
    _loadRequests();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: NavBar(
        title: '采购申请',
        actions: [
          // 新建按钮（对齐小程序右上"新建"）
          GestureDetector(
            onTap: () => context.push('/requests/create'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: kPrimaryColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, size: 16, color: kPrimaryColor),
                  SizedBox(width: 2),
                  Text('新建', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: kPrimaryColor)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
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
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: _requests.length + (_loading || _hasMore ? 1 : 0) + 1,
                  itemBuilder: (context, index) {
                    if (index == 0 && _requests.isEmpty && !_loading) {
                      return _buildEmpty();
                    }
                    if (index < _requests.length) {
                      return _buildRequestCard(_requests[index]);
                    }
                    if (index == _requests.length && _hasMore) {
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
    );
  }

  // ========== 统计卡片 ==========
  Widget _buildStatsCard() {
    final stats = [
      _StatItem(label: '全部', value: '$_totalCount', color: kTextPrimary, filter: ''),
      _StatItem(label: '待审核', value: '$_pendingCount', color: kWarningColor, filter: '0'),
      _StatItem(label: '已审核', value: '$_approvedCount', color: kSuccessColor, filter: '1'),
      _StatItem(label: '已转单', value: '$_convertedCount', color: kInfoColor, filter: '3'),
    ];

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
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

  // ========== 申请卡片 ==========
  Widget _buildRequestCard(Map<String, dynamic> req) {
    final status = '${req['status']}';
    final color = statusColor(status);
    final priority = req['priority'];

    return GestureDetector(
      onTap: () => context.push('/requests/${req['id']}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: _glassDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 头部：申请号 + 状态
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    req['requestNo']?.toString() ?? '#${req['id']}',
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
                    statusName(status),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // 信息行
            _buildInfoRow('生产订单', req['productionOrderNo']?.toString() ?? '-'),
            _buildInfoRow('申请人', (req['applicantName'] ?? req['createBy'] ?? '-').toString()),
            _buildInfoRow('申请时间', _formatTime(req['applicationDate'] ?? req['createTime'])),
            _buildInfoRow('物料种类', '${req['totalItems'] ?? '0'} 种'),
            const SizedBox(height: 10),
            // 底部：优先级 + 金额
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0x0A000000), width: 0.5)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: priorityColor(priority).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      priorityName(priority),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: priorityColor(priority)),
                    ),
                  ),
                  Text(
                    '预估 ¥${((req['estimatedAmount'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kWarningColor),
                  ),
                ],
              ),
            ),
            // 已审核：拆单分配供应商（一键生成采购订单下发）
            if (status == '1')
              GestureDetector(
                onTap: () => context.push('/requests/${req['id']}/split'),
                child: Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: kInfoColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.call_split, size: 14, color: kInfoColor),
                      SizedBox(width: 4),
                      Text('拆单分配供应商', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: kInfoColor)),
                    ],
                  ),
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
          Text('📝', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text('暂无采购申请数据', style: TextStyle(fontSize: 14, color: kTextSecondary)),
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
