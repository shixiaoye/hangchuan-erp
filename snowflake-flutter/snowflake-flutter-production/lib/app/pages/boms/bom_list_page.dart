import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/production_api.dart';

/// BOM 清单（Tab 页）— 复刻小程序 bom-list/list.vue
class BomListPage extends StatefulWidget {
  const BomListPage({super.key});

  @override
  State<BomListPage> createState() => _BomListPageState();
}

class _BomListPageState extends State<BomListPage> {
  String _currentTab = '';
  final List<Map<String, dynamic>> _boms = [];
  bool _loading = false;

  // 统计
  int _totalCount = 0;
  int _draftCount = 0;
  int _pendingCount = 0;
  int _approvedCount = 0;

  static const _statusTabs = [
    _StatusTab(key: '', name: '全部', icon: '📋'),
    _StatusTab(key: '0', name: '草稿', icon: '📝'),
    _StatusTab(key: '1', name: '待审核', icon: '⏳'),
    _StatusTab(key: '2', name: '已通过', icon: '✅'),
    _StatusTab(key: '3', name: '已驳回', icon: '❌'),
  ];

  static const _statusNames = {
    '0': '草稿',
    '1': '待审核',
    '2': '已通过',
    '3': '已驳回',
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
        return kWarningColor;
      case '2':
        return kSuccessColor;
      case '3':
        return kErrorColor;
      default:
        return kTextTertiary;
    }
  }

  Future<void> _loadData() async {
    await Future.wait([_loadStats(), _loadBoms()]);
  }

  Future<void> _loadStats() async {
    try {
      final res = await ProductionApi.bomStatistics();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _totalCount = (res.data!['total'] as num?)?.toInt() ?? 0;
          _draftCount = (res.data!['draftCount'] as num?)?.toInt() ?? 0;
          _pendingCount = (res.data!['pendingReviewCount'] as num?)?.toInt() ?? 0;
          _approvedCount = (res.data!['approvedCount'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (e) {
      debugPrint('BOM列表-加载统计失败: $e');
    }
  }

  Future<void> _loadBoms() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final res = await ProductionApi.listBoms(
        status: _currentTab.isEmpty ? null : _currentTab,
      );
      if (mounted && res.isSuccess && res.data != null) {
        final rows = (res.data as List<dynamic>)
            .map((e) => e as Map<String, dynamic>)
            .toList();
        setState(() {
          _boms
            ..clear()
            ..addAll(rows);
        });
      }
    } catch (e) {
      debugPrint('BOM列表-加载失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onRefresh() async {
    await _loadData();
  }

  void _switchTab(String key) {
    if (_currentTab == key) return;
    setState(() {
      _currentTab = key;
      _boms.clear();
    });
    _loadBoms();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            SizedBox(height: MediaQuery.of(context).padding.top + 8),
            const Center(
              child: Text(
                'BOM清单',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: kTextPrimary),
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
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 140),
                  itemCount: _boms.length + 1,
                  itemBuilder: (context, index) {
                      if (index == 0 && _boms.isEmpty && !_loading) {
                        return _buildEmpty();
                      }
                      if (index < _boms.length) {
                        return _buildBomCard(_boms[index]);
                      }
                      return _buildNoMore();
                    },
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
      _StatItem(label: '草稿', value: '$_draftCount', color: kTextTertiary, filter: '0'),
      _StatItem(label: '待审核', value: '$_pendingCount', color: kWarningColor, filter: '1'),
      _StatItem(label: '已通过', value: '$_approvedCount', color: kSuccessColor, filter: '2'),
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

  // ========== BOM 卡片 ==========
  Widget _buildBomCard(Map<String, dynamic> bom) {
    final status = '${bom['status']}';
    final color = statusColor(status);

    return GestureDetector(
      onTap: () => context.push('/boms/${bom['id']}'),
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
                    bom['bomNo']?.toString() ?? 'BOM-${bom['id']}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kTextPrimary),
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
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '工程: ${bom['projectName']?.toString() ?? '-'}',
                    style: const TextStyle(fontSize: 13, color: kTextSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '编号: ${bom['bomNo']?.toString() ?? '-'}',
                  style: const TextStyle(fontSize: 13, color: kTextSecondary),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _fmtTime(bom['createTime']),
              style: const TextStyle(fontSize: 12, color: kTextTertiary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: const [
          Text('📦', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text('暂无BOM清单数据', style: TextStyle(fontSize: 14, color: kTextSecondary)),
        ],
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

  String _fmtTime(dynamic time) {
    if (time == null) return '-';
    final s = time.toString();
    if (s.length >= 19) return s.substring(0, 19).replaceAll('T', ' ');
    return s;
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
