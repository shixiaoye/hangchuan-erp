import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../../common/utils/tab_refresh.dart';
import '../../api/purchase_api.dart';

/// 供应商列表（Tab 页）— 复刻小程序 supplier/list.vue
class SupplierListPage extends StatefulWidget {
  const SupplierListPage({super.key});

  @override
  State<SupplierListPage> createState() => _SupplierListPageState();
}

class _SupplierListPageState extends State<SupplierListPage> {
  String _currentTab = '';
  final _searchController = TextEditingController();
  Timer? _searchTimer;
  final List<Map<String, dynamic>> _suppliers = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 20;

  // 统计
  int _totalCount = 0;
  int _activeCount = 0;
  int _inactiveCount = 0;

  @override
  void initState() {
    super.initState();
    // 读取我的页面传递的筛选条件
    final filter = Storage.getString('supplierFilter');
    if (filter != null && filter.isNotEmpty) {
      _currentTab = filter;
      Storage.remove('supplierFilter');
    }
    _loadData();
    // 切换 Tab 回到供应商时刷新
    TabRefresh.register(2, _loadData);
  }

  @override
  void dispose() {
    TabRefresh.unregister(2);
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    await Future.wait([_loadStats(), _loadSuppliers()]);
  }

  Future<void> _loadStats() async {
    try {
      final res = await PurchaseApi.supplierStatistics();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _totalCount = (res.data!['total'] as num?)?.toInt() ?? 0;
          _activeCount = (res.data!['active'] as num?)?.toInt() ?? 0;
          _inactiveCount = (res.data!['inactive'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (e) {
      debugPrint('供应商列表-加载统计失败: $e');
    }
  }

  Future<void> _loadSuppliers() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final res = await PurchaseApi.listSuppliers(
        pageNum: _pageNum,
        pageSize: _pageSize,
        status: _currentTab.isEmpty ? null : _currentTab,
        keyword: _searchController.text.trim().isEmpty ? null : _searchController.text.trim(),
      );
      if (mounted && res.isSuccess && res.data != null) {
        final rows = (res.data!['rows'] as List<dynamic>? ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        setState(() {
          if (_pageNum == 1) {
            _suppliers
              ..clear()
              ..addAll(rows);
          } else {
            _suppliers.addAll(rows);
          }
          _hasMore = rows.length >= _pageSize;
        });
      }
    } catch (e) {
      debugPrint('供应商列表-加载失败: $e');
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
    _loadSuppliers();
  }

  void _switchTab(String key) {
    if (_currentTab == key) return;
    setState(() {
      _currentTab = key;
      _pageNum = 1;
      _hasMore = true;
      _suppliers.clear();
    });
    _loadSuppliers();
  }

  /// 输入防抖 500ms 后搜索（对齐仓库端搜索栏）
  void _onSearchChanged(String value) {
    setState(() {}); // 立即刷新 ✕ 清除按钮显隐
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() {
        _pageNum = 1;
        _hasMore = true;
        _suppliers.clear();
      });
      _loadSuppliers();
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _searchTimer?.cancel();
    setState(() {
      _pageNum = 1;
      _hasMore = true;
      _suppliers.clear();
    });
    _loadSuppliers();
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
            // 导航标题 + 右上角新增按钮
            SizedBox(
              width: double.infinity,
              height: 36,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Text(
                    '供应商',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                  ),
                  Positioned(
                    right: 16,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: GestureDetector(
                        onTap: () async {
                          final created = await context.push<bool>('/suppliers/create');
                          if (created == true && mounted) {
                            _pageNum = 1;
                            _hasMore = true;
                            _suppliers.clear();
                            _loadSuppliers();
                          }
                        },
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
                              Text('新增', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: kPrimaryColor)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _buildSearchBar(),
            const SizedBox(height: 12),
            _buildStatsCard(),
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
                    itemCount: _suppliers.length + (_loading || _hasMore ? 1 : 0) + 1,
                    itemBuilder: (context, index) {
                      if (index == 0 && _suppliers.isEmpty && !_loading) {
                        return _buildEmpty();
                      }
                      if (index < _suppliers.length) {
                        return _buildSupplierCard(_suppliers[index]);
                      }
                      if (index == _suppliers.length && _hasMore) {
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

  // ========== 搜索框（对齐仓库端：白底 + 白色外边框 + 淡阴影 + 防抖搜索） ==========
  Widget _buildSearchBar() {
    return Container(
      height: 36,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          const Text(
            '🔍',
            style: TextStyle(fontSize: 16, color: kTextSecondary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              // 文本选择工具条强制中文
              contextMenuBuilder: buildZhContextMenu,
              decoration: InputDecoration(
                hintText: '搜索供应商名称 / 联系人 / 电话',
                hintStyle: const TextStyle(
                  color: Color(0xFFC7C7CC),
                  fontSize: 15,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: Colors.white,
                    width: 1,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: Colors.white,
                    width: 1,
                  ),
                ),
                contentPadding: EdgeInsets.zero,
                isDense: true,
              ),
              style: const TextStyle(
                fontSize: 15,
                color: kTextPrimary,
              ),
              onChanged: _onSearchChanged,
            ),
          ),
          if (_searchController.text.isNotEmpty)
            GestureDetector(
              onTap: _clearSearch,
              child: const Text(
                '✕',
                style: TextStyle(
                  fontSize: 20,
                  color: kTextSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ========== 统计卡片（点击切换状态筛选，选中项高亮背景） ==========
  Widget _buildStatsCard() {
    final stats = [
      _StatItem(label: '全部', value: '$_totalCount', color: kTextPrimary, filter: ''),
      _StatItem(label: '合作中', value: '$_activeCount', color: kSuccessColor, filter: '1'),
      _StatItem(label: '已停用', value: '$_inactiveCount', color: kTextTertiary, filter: '0'),
    ];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: _glassDecoration(),
      child: Row(
        children: [
          for (final item in stats)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _switchTab(item.filter),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: item.filter == _currentTab
                        ? kInfoColor
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Text(
                        item.value,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: item.filter == _currentTab ? Colors.white : item.color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 12,
                          color: item.filter == _currentTab ? Colors.white : kTextSecondary,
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

  // ========== 供应商卡片 ==========
  Widget _buildSupplierCard(Map<String, dynamic> supplier) {
    final status = '${supplier['status']}';
    final isActive = status == '1';
    final name = supplier['supplierName']?.toString() ?? '-';
    final phone = supplier['contactPhone']?.toString() ?? '';

    return GestureDetector(
      onTap: () => context.push('/suppliers/${supplier['id']}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: _glassDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 头部：头像 + 名称 + 状态
            Row(
              children: [
                // 头像（首字）
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isActive
                          ? const [Color(0xFF007AFF), Color(0xFF00C7BE)]
                          : const [Color(0xFFC7C7CC), Color(0xFF8E8E93)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Text(
                      name.isNotEmpty ? name.substring(0, 1) : '?',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                        decoration: BoxDecoration(
                          color: (isActive ? kSuccessColor : kTextTertiary).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isActive ? '合作中' : '已停用',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: isActive ? kSuccessColor : kTextTertiary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // 电话按钮
                if (phone.isNotEmpty)
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: kSuccessColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.call_outlined, size: 16, color: kSuccessColor),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // 信息行
            _buildInfoRow('联系人', supplier['contactPerson']?.toString() ?? '-'),
            _buildInfoRow('电话', phone.isEmpty ? '-' : phone),
            // 省市县（三段非空拼接展示）
            if ([supplier['province'], supplier['city'], supplier['district']]
                .any((e) => (e?.toString() ?? '').isNotEmpty))
              _buildInfoRow(
                '省市县',
                [supplier['province'], supplier['city'], supplier['district']]
                    .where((e) => (e?.toString() ?? '').isNotEmpty)
                    .map((e) => e.toString())
                    .join(' '),
              ),
            _buildInfoRow('地址', supplier['contactAddress']?.toString() ?? '-'),
            const SizedBox(height: 10),
            // 底部：查看详情
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0x0A000000), width: 0.5)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('查看详情 ›', style: TextStyle(fontSize: 13, color: kInfoColor)),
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

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: const [
          Text('🚚', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text('暂无供应商数据', style: TextStyle(fontSize: 14, color: kTextSecondary)),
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
