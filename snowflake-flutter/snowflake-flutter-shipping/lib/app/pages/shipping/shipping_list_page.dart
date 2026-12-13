import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../api/shipping_api.dart';
import '../../providers/tab_provider.dart';

/// 发货单列表（Tab 页）— 状态筛选 + 关键字搜索 + 分页
class ShippingListPage extends StatefulWidget {
  const ShippingListPage({super.key});

  @override
  State<ShippingListPage> createState() => _ShippingListPageState();
}

class _ShippingListPageState extends State<ShippingListPage> {
  late final TabRefreshNotifier _tabRefreshNotifier;
  String _currentTab = '';
  final List<Map<String, dynamic>> _list = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 20;
  final _searchController = TextEditingController();

  // 统计
  int _totalCount = 0;
  int _pendingCount = 0;
  int _doneCount = 0;

  static const _statusTabs = [
    _StatusTab(key: '', name: '全部', icon: '📋'),
    _StatusTab(key: '0', name: '待发货', icon: '⏳'),
    _StatusTab(key: '1', name: '已发货', icon: '✅'),
    _StatusTab(key: '9', name: '已取消', icon: '❌'),
  ];

  static const _statusNames = {'0': '待发货', '1': '已发货', '9': '已取消'};

  String statusName(dynamic status) => _statusNames['${status ?? ''}'] ?? '未知';

  Color statusColor(String status) {
    switch (status) {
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
    final filter = Storage.getString('shippingFilter');
    if (filter != null && filter.isNotEmpty) {
      _currentTab = filter;
      Storage.remove('shippingFilter');
    }
    _loadData();
  }

  /// 切回发货单 Tab 时重新拉取统计与第一页列表；
  /// 同时读取工作台统计卡传递的状态筛选（页面已缓存时 initState 不会再执行）
  void _onTabRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final filter = Storage.getString('shippingFilter');
      if (filter != null && filter.isNotEmpty) {
        Storage.remove('shippingFilter');
        _currentTab = filter;
      }
      _pageNum = 1;
      _loadData();
    });
  }

  @override
  void dispose() {
    _tabRefreshNotifier.removeListener(_onTabRefresh);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    await Future.wait([_loadStats(), _loadList()]);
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
      debugPrint('发货单列表-加载统计失败: $e');
    }
  }

  Future<void> _loadList() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final res = await ShippingApi.list(
        pageNum: _pageNum,
        pageSize: _pageSize,
        status: _currentTab.isEmpty ? null : _currentTab,
        keyword: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
      );
      if (mounted && res.isSuccess && res.data != null) {
        final rows = (res.data!['rows'] as List<dynamic>? ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        setState(() {
          if (_pageNum == 1) {
            _list
              ..clear()
              ..addAll(rows);
          } else {
            _list.addAll(rows);
          }
          _hasMore = rows.length >= _pageSize;
        });
      }
    } catch (e) {
      debugPrint('发货单列表-加载失败: $e');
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
    _loadList();
  }

  void _switchTab(String key) {
    if (_currentTab == key) return;
    setState(() {
      _currentTab = key;
      _pageNum = 1;
      _hasMore = true;
      _list.clear();
    });
    _loadList();
  }

  Future<void> _onSearch() async {
    _pageNum = 1;
    await _loadList();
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
            const Center(
              child: Text(
                '发货单',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1C1C1E),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _buildStatsCard(),
            const SizedBox(height: 12),
            _buildStatusTabs(),
            const SizedBox(height: 8),
            _buildSearchBar(),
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
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 140),
                    itemCount:
                        _list.length + (_loading || _hasMore ? 1 : 0) + 1,
                    itemBuilder: (context, index) {
                      if (index == 0 && _list.isEmpty && !_loading) {
                        return _buildEmpty();
                      }
                      if (index < _list.length) {
                        return _buildCard(_list[index]);
                      }
                      if (index == _list.length && _hasMore) {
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

  Widget _buildStatsCard() {
    final stats = [
      _StatItem(
        label: '全部',
        value: '$_totalCount',
        color: kTextPrimary,
        filter: '',
      ),
      _StatItem(
        label: '待发货',
        value: '$_pendingCount',
        color: kWarningColor,
        filter: '0',
      ),
      _StatItem(
        label: '已发货',
        value: '$_doneCount',
        color: kSuccessColor,
        filter: '1',
      ),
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
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: item.color,
                      ),
                    ),
                    const SizedBox(height: 2),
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
        ],
      ),
    );
  }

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

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFD1D1D6), width: 0.5),
        ),
        child: Row(
          children: [
            const Icon(Icons.search, size: 20, color: kTextTertiary),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _onSearch(),
                decoration: const InputDecoration(
                  hintText: '搜索单号/订单号/车牌/客户',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(Map<String, dynamic> item) {
    final status = '${item['status']}';
    final color = statusColor(status);
    return GestureDetector(
      onTap: () async {
        await context.push('/shipping/${item['id']}');
        // 从详情页返回后刷新，避免状态变更后列表/统计仍是旧数据
        if (mounted) _onRefresh();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: _glassDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    item['shippingNo']?.toString() ?? '#${item['id']}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C1C1E),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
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
              ],
            ),
            const SizedBox(height: 12),
            _buildInfoRow('订单', item['productionOrderNo']?.toString() ?? '-'),
            _buildInfoRow('项目', item['projectName']?.toString() ?? '-'),
            _buildInfoRow(
              '车辆',
              '${item['licensePlate'] ?? '-'} ${item['driverName'] ?? ''}',
            ),
            _buildInfoRow('创建时间', _formatTime(item['createTime'])),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: Color(0x0A000000), width: 0.5),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${item['totalQuantity'] ?? 0} 件 · ${_formatTon(item['totalWeightTon'])} 吨',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                  ),
                  const Text(
                    '查看详情 ›',
                    style: TextStyle(fontSize: 13, color: kInfoColor),
                  ),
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
            width: 64,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: kTextSecondary),
            ),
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

  String _formatTon(dynamic v) {
    final d = (v as num?)?.toDouble() ?? 0;
    return d.toStringAsFixed(2);
  }

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: const Column(
        children: [
          Text('🚚', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text(
            '暂无发货单数据',
            style: TextStyle(fontSize: 14, color: kTextSecondary),
          ),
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
        child: Text(
          '— 没有更多了 —',
          style: TextStyle(fontSize: 13, color: kTextSecondary),
        ),
      ),
    );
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
