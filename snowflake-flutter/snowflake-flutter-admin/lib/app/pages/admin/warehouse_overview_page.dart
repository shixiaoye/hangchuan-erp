import 'package:flutter/material.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/empty_state.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';

/// 管理端：仓库物料概览（库存统计 + 全部库存 + 低库存预警）
class WarehouseOverviewPage extends StatefulWidget {
  const WarehouseOverviewPage({super.key});

  @override
  State<WarehouseOverviewPage> createState() => _WarehouseOverviewPageState();
}

class _WarehouseOverviewPageState extends State<WarehouseOverviewPage> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  int _pageNum = 1;
  int _total = 0;
  bool _loading = false;
  bool _hasMore = true;
  List<dynamic> _list = [];
  Map<String, dynamic>? _stats;
  List<dynamic> _warningList = [];
  int _tabIndex = 0; // 0=全部库存 1=低库存预警

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadStats();
    _loadWarning();
    _load(refresh: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadStats() async {
    final res = await WarehouseApi.inventoryStats();
    if (res.isSuccess && res.data != null && mounted) {
      setState(() => _stats = res.data);
    }
  }

  Future<void> _loadWarning() async {
    final res = await WarehouseApi.inventoryWarning();
    if (res.isSuccess && res.data != null && mounted) {
      setState(() => _warningList = res.data!);
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _load(refresh: false);
    }
  }

  Future<void> _load({required bool refresh}) async {
    if (_loading) return;
    if (!refresh && !_hasMore) return;
    _loading = true;
    if (refresh) setState(() {});

    final res = await WarehouseApi.inventory(
      pageNum: refresh ? 1 : _pageNum + 1,
      pageSize: 20,
      keyword: _searchController.text.trim().isEmpty
          ? null
          : _searchController.text.trim(),
    );
    if (!mounted) return;

    if (res.isSuccess && res.data != null) {
      final data = res.data!;
      final rows = data['rows'] ?? data['list'];
      final total = data['total'];
      setState(() {
        final newRows = rows is List ? rows : <dynamic>[];
        _list = refresh ? newRows : [..._list, ...newRows];
        _total = total is num ? total.toInt() : _list.length;
        _pageNum = refresh ? 1 : _pageNum + 1;
        _hasMore = _list.length < _total;
      });
    } else {
      AppToast.show(context, res.msg ?? '加载失败', type: AppToastType.error);
    }
    _loading = false;
  }

  int _intOf(dynamic v) => v is num ? v.toInt() : 0;
  double _numOf(dynamic v) => v is num ? v.toDouble() : 0;

  String _fmtQty(dynamic v) {
    final n = _numOf(v);
    return n % 1 == 0 ? n.toStringAsFixed(0) : n.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final warnCount = _intOf(_stats?['warningCount']);
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('仓库物料'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          TextButton(
            onPressed: () {
              _loadStats();
              _loadWarning();
              _load(refresh: true);
            },
            child: const Text('刷新'),
          ),
        ],
      ),
      body: Column(
        children: [
          // 统计卡
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                _statItem('物料种类', _intOf(_stats?['materialTypeCount']),
                    kInfoColor),
                _statItem('总库存量', _numOf(_stats?['totalQuantity']),
                    kPrimaryColor),
                _statItem('低库存预警', warnCount,
                    warnCount > 0 ? kErrorColor : kSuccessColor),
              ],
            ),
          ),
          // Tab 切换
          Container(
            color: Colors.white,
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                for (final (i, name) in ['全部库存', '低库存预警'].indexed)
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _tabIndex = i);
                        if (i == 1) _loadWarning();
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: _tabIndex == i
                              ? kPrimaryColor.withOpacity(0.12)
                              : kBackgroundColor,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          i == 0 ? name : '$name($warnCount)',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: _tabIndex == i
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: _tabIndex == i
                                ? kPrimaryColor
                                : kTextSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // 搜索（仅全部库存）
          if (_tabIndex == 0)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _load(refresh: true),
                decoration: InputDecoration(
                  hintText: '搜索物料名称 / 编号',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            _load(refresh: true);
                          },
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: kBackgroundColor,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
          // 列表
          Expanded(
            child: _tabIndex == 0
                ? RefreshIndicator(
                    onRefresh: () => _load(refresh: true),
                    child: _list.isEmpty
                        ? ListView(children: const [
                            SizedBox(height: 120),
                            EmptyState(message: '暂无库存数据'),
                          ])
                        : ListView.builder(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            // 底部预留 Dock 悬浮导航高度（82+12+余量），避免最后一条被遮挡
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
                            itemCount: _list.length + (_hasMore ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index >= _list.length) {
                                return const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    ),
                                  ),
                                );
                              }
                              return _buildInventoryCard(_list[index], false);
                            },
                          ),
                  )
                : RefreshIndicator(
                    onRefresh: () => _loadWarning(),
                    child: _warningList.isEmpty
                        ? ListView(children: const [
                            SizedBox(height: 120),
                            EmptyState(message: '暂无低库存预警，库存充足'),
                          ])
                        : ListView.builder(
                            // 底部预留 Dock 悬浮导航高度（82+12+余量），避免最后一条被遮挡
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
                            itemCount: _warningList.length,
                            itemBuilder: (context, index) =>
                                _buildInventoryCard(_warningList[index], true),
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statItem(String label, num value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value is double && value % 1 != 0
                ? value.toStringAsFixed(0)
                : '$value',
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(fontSize: 12, color: kTextSecondary)),
        ],
      ),
    );
  }

  Widget _buildInventoryCard(Map<String, dynamic> inv, bool isWarning) {
    final name = inv['materialName'] as String? ?? '未知物料';
    final no = inv['materialNo'] as String? ?? '';
    final spec = (inv['specification'] as String? ?? '')
            .isNotEmpty
        ? inv['specification'] as String
        : (inv['spec'] as String? ?? '');
    final whName = (inv['warehouseName'] as String? ?? '')
            .isNotEmpty
        ? inv['warehouseName'] as String
        : (inv['whName'] as String? ?? '');
    final qty = inv['quantity'];
    final available = inv['availableQuantity'];
    final unit = inv['unit'] as String? ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: isWarning
            ? Border.all(color: kErrorColor.withOpacity(0.4))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: (isWarning ? kErrorColor : kPrimaryColor)
                      .withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isWarning
                      ? Icons.warning_amber_rounded
                      : Icons.inventory_2_outlined,
                  color: isWarning ? kErrorColor : kPrimaryColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(name,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              if (isWarning)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: kErrorColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text('库存不足',
                      style: TextStyle(fontSize: 11, color: kErrorColor)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (no.isNotEmpty || spec.isNotEmpty)
            Text('${no.isEmpty ? '' : '$no '}${spec.isEmpty ? '' : spec}',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          if (whName.isNotEmpty)
            Text('仓库：$whName',
                style: const TextStyle(fontSize: 12, color: kTextTertiary)),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('库存：${_fmtQty(qty)}$unit',
                  style: const TextStyle(fontSize: 13, color: kTextPrimary)),
              const SizedBox(width: 16),
              Text('可用：${_fmtQty(available)}$unit',
                  style: TextStyle(
                      fontSize: 13,
                      color: isWarning ? kErrorColor : kSuccessColor)),
            ],
          ),
        ],
      ),
    );
  }
}
