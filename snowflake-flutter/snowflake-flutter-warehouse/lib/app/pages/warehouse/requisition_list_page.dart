import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';

/// 领料单列表页 — 状态机（0待审核→1已审核→3已领料→4已完成 / 2驳回 / 9取消）
class RequisitionListPage extends StatefulWidget {
  const RequisitionListPage({super.key});

  @override
  State<RequisitionListPage> createState() => _RequisitionListPageState();
}

class _RequisitionListPageState extends State<RequisitionListPage> {
  List<dynamic> _list = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 10;
  String _searchKeyword = '';

  // 筛选（对齐 uniapp：筛选面板 + chips）
  String _filterWarehouseId = '';
  String _filterWarehouseName = '';
  String _filterStatus = '';
  bool _hasFilter = false;
  bool _showFilterPanel = false;

  /// 当前筛选面板里展示的仓库候选（首项固定为「全部仓库」）
  List<Map<String, dynamic>> get _warehouseOptions => [
    {'id': '', 'whName': '全部仓库'},
    ..._warehouseList,
  ];

  List<Map<String, dynamic>> _warehouseList = [];

  // 状态 chips（对齐 uniapp：全部/待审核/已审核/已领料）
  final List<Map<String, String>> _filterStatusList = const [
    {'value': '', 'text': '全部', 'icon': ''},
    {'value': '0', 'text': '待审核', 'icon': '⏳'},
    {'value': '1', 'text': '已审核', 'icon': '✅'},
    {'value': '3', 'text': '已领料', 'icon': '📦'},
  ];

  // 新建领料单已拆为独立页面（requisition_create_page），本页只保留筛选状态

  @override
  void initState() {
    super.initState();
    _loadWarehouses();
    _loadList(reset: true);
  }

  Future<void> _loadWarehouses() async {
    final res = await WarehouseApi.listWarehouses();
    if (res.isSuccess && res.data != null) {
      final opts = res.data!
          .whereType<Map<String, dynamic>>()
          .map(
            (e) => {
              'id': e['id']?.toString() ?? '',
              'whName': e['whName'] ?? '未知仓库',
            },
          )
          .toList();
      setState(() => _warehouseList = opts);
    }
  }

  Future<void> _loadList({bool reset = false}) async {
    if (_loading) return;
    if (reset) {
      _pageNum = 1;
      _list = [];
      _hasMore = true;
    }
    setState(() => _loading = true);

    final res = await WarehouseApi.listRequisitions(
      pageNum: _pageNum,
      pageSize: _pageSize,
      whId: _filterWarehouseId.isNotEmpty ? _filterWarehouseId : null,
      status: _filterStatus.isNotEmpty ? _filterStatus : null,
      keyword: _searchKeyword.isNotEmpty ? _searchKeyword : null,
    );

    if (res.isSuccess && res.data != null) {
      final rows = res.data!['rows'] as List<dynamic>? ?? [];
      setState(() {
        _list = reset ? rows : [..._list, ...rows];
        _hasMore = rows.length >= _pageSize;
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String v) {
    _searchKeyword = v;
    _loadList(reset: true);
  }

  void _onRefresh() {
    _loadList(reset: true);
  }

  // ---- 筛选面板 ----
  void _openFilterPanel() {
    setState(() => _showFilterPanel = true);
  }

  void _selectFilterStatus(String v) {
    setState(() => _filterStatus = v);
  }

  void _resetFilter() {
    setState(() {
      _filterWarehouseId = '';
      _filterWarehouseName = '';
      _filterStatus = '';
      _hasFilter = false;
    });
    _loadList(reset: true);
  }

  void _confirmFilter() {
    setState(() {
      _showFilterPanel = false;
      _hasFilter = _filterWarehouseId.isNotEmpty || _filterStatus.isNotEmpty;
    });
    _loadList(reset: true);
  }

  void _clearWarehouseFilter() {
    setState(() {
      _filterWarehouseId = '';
      _filterWarehouseName = '';
      _hasFilter = _filterStatus.isNotEmpty;
    });
    _loadList(reset: true);
  }

  void _clearStatusFilter() {
    setState(() {
      _filterStatus = '';
      _hasFilter = _filterWarehouseId.isNotEmpty;
    });
    _loadList(reset: true);
  }

  // ---- 仓库选择（底部抽屉） ----
  Future<void> _openWhPicker() async {
    final idx = await showAppPickerSheet(
      context,
      title: '📍 选择仓库',
      options: [
        for (final w in _warehouseOptions)
          AppPickerOption(label: w['whName'] as String? ?? ''),
      ],
      selectedIndex: _warehouseOptions.indexWhere(
        (w) => w['id'] == _filterWarehouseId,
      ),
    );
    if (idx == null || !mounted) return;
    setState(() {
      _filterWarehouseId = _warehouseOptions[idx]['id'] as String? ?? '';
      _filterWarehouseName =
          _warehouseOptions[idx]['whName'] as String? ?? '全部仓库';
    });
  }

  // ---- 新建领料单：明细由用户动态添加，改为独立页面 ----
  Future<void> _openCreatePage() async {
    final msg = await context.push<String>('/warehouse/requisition-create');
    if (!mounted) return;
    _onRefresh();
    if (msg != null) _toast(msg);
  }

  // ---- 详情：改为独立页面（明细行数由数据决定，浮层一屏装不下且没有系统返回） ----
  Future<void> _openDetail(Map<String, dynamic> item) async {
    final id = (item['id'] as num?)?.toInt() ?? 0;
    await context.push('/warehouse/requisition-detail?id=$id');
    if (!mounted) return;
    // 详情页里可能审核/领料/取消，回来必须刷新列表
    _onRefresh();
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  // ---- 状态样式（对齐 uniapp：0黄/1绿/2红/3蓝/4绿/9灰） ----
  Color _statusColor(String? status) {
    switch (status) {
      case '0':
        return const Color(0xFFFF9500);
      case '1':
        return const Color(0xFF34C759);
      case '2':
        return const Color(0xFFFF3B30);
      case '3':
        return const Color(0xFF5AC8FA);
      case '4':
        return const Color(0xFF34C759);
      case '9':
        return const Color(0xFF8E8E93);
      default:
        return const Color(0xFF8E8E93);
    }
  }

  String _statusText(String? status) {
    switch (status) {
      case '0':
        return '⏳ 待审核';
      case '1':
        return '✅ 已审核';
      case '2':
        return '❌ 已驳回';
      case '3':
        return '📦 已领料';
      case '4':
        return '✔️ 已完成';
      case '9':
        return '🚫 已取消';
      default:
        return '❓ 未知';
    }
  }

  String _filterStatusIcon() {
    for (final s in _filterStatusList) {
      if (s['value'] == _filterStatus) return s['icon']!;
    }
    return '';
  }

  String _filterStatusText() {
    for (final s in _filterStatusList) {
      if (s['value'] == _filterStatus) return s['text']!;
    }
    return '';
  }

  /// 年月日时分（兼容 RFC3339，过滤 Go 零值 0001-01-01）
  String _dateText(dynamic v) {
    if (v == null) return '-';
    var s = v.toString().trim();
    if (s.isEmpty) return '-';
    // 兼容 RFC3339（2026-05-31T11:15:35+08:00）与常规格式
    if (s.contains('T')) s = s.replaceFirst('T', ' ');
    s = s.length >= 16 ? s.substring(0, 16) : s;
    // Go time.Time 零值（无数据时返回 0001-01-01）
    if (s.startsWith('0001-01-01') || s.startsWith('0000-00-00')) return '-';
    return s;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                const NavBar(title: '领料记录'),
                // 搜索 + 筛选按钮（与入库记录一致：白底白框 + 浅蓝筛选）
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  color: Colors.white.withOpacity(0.93),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          // 搜索框：白底 + 白色外边框 + 白色内边框 + 淡阴影
                          Expanded(
                            child: Container(
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1,
                                ),
                                // 淡阴影与白卡片区分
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
                                  const Padding(
                                    padding: EdgeInsets.only(left: 12),
                                    child: Text(
                                      '🔍',
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: kTextSecondary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      // 文本选择工具条强制中文
                                      contextMenuBuilder: buildZhContextMenu,
                                      decoration: InputDecoration(
                                        hintText: '搜索领料单号或生产订单号...',
                                        hintStyle: const TextStyle(
                                          color: Color(0xFFC7C7CC),
                                          fontSize: 15,
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Colors.white,
                                            width: 1,
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Colors.white,
                                            width: 1,
                                          ),
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                        isDense: true,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 15,
                                        color: kTextPrimary,
                                      ),
                                      onChanged: _onSearchChanged,
                                    ),
                                  ),
                                  if (_searchKeyword.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 12),
                                      child: GestureDetector(
                                        onTap: () => _onSearchChanged(''),
                                        child: const Text(
                                          '✕',
                                          style: TextStyle(
                                            fontSize: 20,
                                            color: kTextSecondary,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // ⚙️ 筛选按钮（浅蓝底 + 蓝描边 + 蓝字，红点 badge）
                          GestureDetector(
                            onTap: _openFilterPanel,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  height: 36,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: kInfoColor.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: kInfoColor.withOpacity(0.25),
                                      width: 0.5,
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '⚙️',
                                        style: TextStyle(fontSize: 16),
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        '筛选',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          color: kInfoColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_hasFilter)
                                  Positioned(
                                    top: -3,
                                    right: -3,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: kErrorColor,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // 激活筛选标签（对齐 uniapp）
                if (_hasFilter)
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    color: Colors.white.withOpacity(0.95),
                    child: Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (_filterWarehouseName.isNotEmpty)
                                _buildFilterTag(
                                  '📍',
                                  _filterWarehouseName,
                                  _clearWarehouseFilter,
                                ),
                              if (_filterStatus.isNotEmpty)
                                _buildFilterTag(
                                  _filterStatusIcon(),
                                  _filterStatusText(),
                                  _clearStatusFilter,
                                ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: _resetFilter,
                          child: const Text(
                            '清空',
                            style: TextStyle(
                              fontSize: 13,
                              color: kErrorColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                // 列表
                Expanded(
                  child: _list.isEmpty && !_loading
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          onRefresh: () async => _onRefresh(),
                          child: NotificationListener<ScrollNotification>(
                            onNotification: (s) {
                              if (s is ScrollEndNotification &&
                                  !_loading &&
                                  _hasMore) {
                                final pos = s.metrics.pixels;
                                final max = s.metrics.maxScrollExtent;
                                if (pos >= max - 100) {
                                  _pageNum++;
                                  _loadList();
                                }
                              }
                              return false;
                            },
                            child: ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: _list.length + 1,
                              itemBuilder: (_, i) {
                                if (i == _list.length) return _buildLoadMore();
                                return _buildItem(
                                  _list[i] as Map<String, dynamic>,
                                );
                              },
                            ),
                          ),
                        ),
                ),
              ],
            ),
            // FAB ➕（对齐 uniapp）
            Positioned(
              right: 24,
              bottom: 40,
              child: GestureDetector(
                onTap: _openCreatePage,
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: kInfoColor.withOpacity(0.4),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text(
                      '➕',
                      style: TextStyle(fontSize: 24, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            // 弹窗
            if (_showFilterPanel) _buildFilterPanel(),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('📋', style: TextStyle(fontSize: 64)),
          const SizedBox(height: 12),
          const Text(
            '暂无领料单',
            style: TextStyle(fontSize: 16, color: kTextSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(Map<String, dynamic> item) {
    // 对齐 uniapp：毛玻璃卡片 + 带边框状态徽标 + 蓝底 stats 区
    final no = (item['requisitionNo'] ?? '-').toString();
    final wh = (item['whName'] ?? item['warehouseName'] ?? '-').toString();
    final productionNo = item['productionOrderNo']?.toString() ?? '';
    final applicant = (item['applicantName'] ?? '-').toString();
    final variety = item['totalVariety'] ?? item['totalItems'] ?? 0;
    final quantity = item['totalQuantity'] ?? 0;
    final date = _dateText(item['createTime'] ?? item['applicationDate']);
    final purpose = item['purpose']?.toString() ?? '';
    final status = item['status']?.toString();

    return GestureDetector(
      onTap: () => _openDetail(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.6),
          borderRadius: BorderRadius.circular(24),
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
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 单号 + 带边框状态徽标
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    no,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: kTextPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor(status).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _statusColor(status).withOpacity(0.3),
                    ),
                  ),
                  child: Text(
                    _statusText(status),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _statusColor(status),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (productionNo.isNotEmpty)
              _buildInfoRow('🏭', '生产订单：', productionNo),
            _buildInfoRow('📍', '仓库：', wh),
            _buildInfoRow('👤', '申请人：', applicant),
            // 蓝底 stats 区（对齐 uniapp）
            Container(
              margin: const EdgeInsets.only(top: 4, bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              decoration: BoxDecoration(
                color: kInfoColor.withOpacity(0.05),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        const Text(
                          '物料种类',
                          style: TextStyle(fontSize: 12, color: kTextSecondary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$variety',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: kTextPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 0.5,
                    height: 30,
                    color: Colors.black.withOpacity(0.1),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        const Text(
                          '总数量',
                          style: TextStyle(fontSize: 12, color: kTextSecondary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$quantity',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: kErrorColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 0.5,
                    height: 30,
                    color: Colors.black.withOpacity(0.1),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        const Text(
                          '申请时间',
                          style: TextStyle(fontSize: 12, color: kTextSecondary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          date,
                          style: const TextStyle(
                            fontSize: 12,
                            color: kInfoColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // footer：创建时间 + 用途 + ›
            Container(
              padding: const EdgeInsets.only(top: 8),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: Color(0x0D000000), width: 0.5),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '创建时间：${_dateText(item['createTime'])}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: kTextSecondary,
                      ),
                    ),
                  ),
                  if (purpose.isNotEmpty) ...[const SizedBox(width: 8)],
                  if (purpose.isNotEmpty)
                    Flexible(
                      child: Text(
                        '用途：$purpose',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: kTextSecondary,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  const Text(
                    '›',
                    style: TextStyle(
                      fontSize: 20,
                      color: Color(0xFFC7C7CC),
                      fontWeight: FontWeight.w300,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(icon, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(fontSize: 14, color: kTextSecondary),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF3C3C43),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadMore() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (!_hasMore && _list.isNotEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: Text(
            '没有更多了',
            style: TextStyle(fontSize: 13, color: kTextSecondary),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildFilterTag(String icon, String text, VoidCallback onClear) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0x1A007AFF), Color(0x1A5AC8FA)],
        ),
        border: Border.all(color: kInfoColor.withOpacity(0.3)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(icon, style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              color: kInfoColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 2),
          GestureDetector(
            onTap: onClear,
            child: const Text(
              '✕',
              style: TextStyle(fontSize: 14, color: kInfoColor),
            ),
          ),
        ],
      ),
    );
  }

  // ---- 筛选面板（对齐 uniapp 底部弹出） ----
  Widget _buildFilterPanel() {
    return GestureDetector(
      onTap: () => setState(() => _showFilterPanel = false),
      child: Container(
        color: Colors.black.withOpacity(0.4),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: GestureDetector(
            onTap: () {},
            child: Container(
              width: double.infinity,
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.7,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 头部
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 20,
                    ),
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: Color(0x0D000000),
                          width: 0.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Text('📊', style: TextStyle(fontSize: 20)),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            '筛选条件',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: kTextPrimary,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => setState(() => _showFilterPanel = false),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.05),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              size: 16,
                              color: kTextSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(16),
                      children: [
                        // 仓库
                        const Row(
                          children: [
                            Text('📍', style: TextStyle(fontSize: 16)),
                            SizedBox(width: 6),
                            Text(
                              '仓库',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: kTextPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        GestureDetector(
                          onTap: _openWhPicker,
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 44),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.8),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _filterWarehouseName.isEmpty
                                        ? '全部仓库'
                                        : _filterWarehouseName,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: _filterWarehouseName.isEmpty
                                          ? const Color(0xFFC7C7CC)
                                          : kTextPrimary,
                                    ),
                                  ),
                                ),
                                const Text(
                                  '↓',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: kTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        // 状态 chips
                        const Row(
                          children: [
                            Text('📊', style: TextStyle(fontSize: 16)),
                            SizedBox(width: 6),
                            Text(
                              '状态',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: kTextPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: _filterStatusList.map((s) {
                            final active = _filterStatus == s['value'];
                            return Expanded(
                              child: GestureDetector(
                                onTap: () => _selectFilterStatus(s['value']!),
                                child: Container(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? const Color(0xFF007AFF)
                                        : const Color(0xFFF2F2F7),
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: active
                                        ? [
                                            BoxShadow(
                                              color: kInfoColor.withOpacity(
                                                0.3,
                                              ),
                                              blurRadius: 12,
                                              offset: const Offset(0, 4),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (s['icon']!.isNotEmpty) ...[
                                        Text(
                                          s['icon']!,
                                          style: const TextStyle(fontSize: 16),
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                      Text(
                                        s['text']!,
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: active
                                              ? Colors.white
                                              : kTextPrimary,
                                          fontWeight: active
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  // footer
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: Color(0x0D000000), width: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: _resetFilter,
                            style: TextButton.styleFrom(
                              backgroundColor: const Color(0xFFF2F2F7),
                              foregroundColor: kTextPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: const Text(
                              '🔄 重置',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextButton(
                            onPressed: _confirmFilter,
                            style: TextButton.styleFrom(
                              backgroundColor: kInfoColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: const Text(
                              '✔️ 确定',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
