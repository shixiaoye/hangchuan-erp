import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';

/// 入库单列表页 — 单据级状态机（0待审核→1审核通过→2已入库 / 9已取消）
class InboundListPage extends StatefulWidget {
  const InboundListPage({super.key});

  @override
  State<InboundListPage> createState() => _InboundListPageState();
}

class _InboundListPageState extends State<InboundListPage> {
  List<dynamic> _list = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 10;
  String _searchKeyword = '';

  // 统计数据
  Map<String, dynamic> _stats = {};

  // 筛选（对齐 uniapp：仓库 + 状态，底部面板）
  String _filterStatus = '';
  String _filterStatusText = '';
  String _filterStatusIcon = '';
  String _filterWarehouseId = '';
  String _filterWarehouseName = '';
  bool _hasFilter = false;
  bool _showFilterPanel = false;

  // 状态选项（对齐 uniapp 筛选：全部/待审核/已审核）
  final List<Map<String, String>> _statusList = const [
    {'value': '', 'text': '全部'},
    {'value': '0', 'text': '⏳ 待审核'},
    {'value': '1', 'text': '✅ 已审核'},
  ];

  // FAB 展开菜单
  bool _fabMenuOpen = false;

  // 手动入库已拆为独立页面（manual_inbound_page），本页只保留仓库下拉选项
  List<Map<String, dynamic>> _warehouseOptions = [
    {'id': null, 'whName': '全部仓库'},
  ];

  @override
  void initState() {
    super.initState();
    _loadWarehouses();
    _loadStats();
    _loadList(reset: true);
  }

  Future<void> _loadWarehouses() async {
    final res = await WarehouseApi.listWarehouses();
    if (res.isSuccess && res.data != null) {
      final opts = [
        {'id': null, 'whName': '请选择仓库'},
        ...res.data!.map(
          (e) => {'id': e['id'], 'whName': e['whName'] ?? '未知仓库'},
        ),
      ];
      setState(() => _warehouseOptions = opts.cast<Map<String, dynamic>>());
    }
  }

  Future<void> _loadStats() async {
    final res = await WarehouseApi.inboundStats();
    if (res.isSuccess && res.data != null) {
      setState(() => _stats = res.data!);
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

    final res = await WarehouseApi.listInbounds(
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
    _loadStats();
    _loadList(reset: true);
  }

  // ---- 筛选面板（对齐 uniapp：底部面板 + 仓库/状态） ----
  void _openFilter() {
    setState(() => _showFilterPanel = true);
  }

  void _onStatusFilterChange(String status) {
    const map = {
      '0': ['⏳', '待审核'],
      '1': ['✅', '已审核'],
    };
    setState(() {
      _filterStatus = status;
      if (status.isEmpty) {
        _filterStatusText = '';
        _filterStatusIcon = '';
      } else {
        _filterStatusIcon = map[status]![0];
        _filterStatusText = map[status]![1];
      }
    });
  }

  void _confirmFilter() {
    setState(() {
      _hasFilter = _filterStatus.isNotEmpty || _filterWarehouseId.isNotEmpty;
      _showFilterPanel = false;
    });
    _loadList(reset: true);
  }

  void _resetFilterPanel() {
    setState(() {
      _filterStatus = '';
      _filterStatusText = '';
      _filterStatusIcon = '';
      _filterWarehouseId = '';
      _filterWarehouseName = '';
      _hasFilter = false;
      _showFilterPanel = false;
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
      _filterStatusText = '';
      _filterStatusIcon = '';
      _hasFilter = _filterWarehouseId.isNotEmpty;
    });
    _loadList(reset: true);
  }

  void _clearAllFilters() {
    setState(() {
      _filterStatus = '';
      _filterStatusText = '';
      _filterStatusIcon = '';
      _filterWarehouseId = '';
      _filterWarehouseName = '';
      _hasFilter = false;
    });
    _loadList(reset: true);
  }

  List<Map<String, dynamic>> get _filterWhOptions => [
    {'id': '', 'whName': '全部仓库'},
    ..._warehouseOptions.sublist(1),
  ];

  Future<void> _showWarehousePicker() async {
    final opts = _filterWhOptions;
    final idx = await showAppPickerSheet(
      context,
      title: '📍 选择仓库',
      options: [
        for (final w in opts)
          AppPickerOption(label: w['whName'] as String? ?? ''),
      ],
      selectedIndex: opts.indexWhere(
        (w) => (w['id']?.toString() ?? '') == _filterWarehouseId,
      ),
    );
    if (idx == null || !mounted) return;
    setState(() {
      _filterWarehouseId = opts[idx]['id']?.toString() ?? '';
      _filterWarehouseName = opts[idx]['whName'] as String? ?? '';
      _hasFilter = _filterStatus.isNotEmpty || _filterWarehouseId.isNotEmpty;
    });
    _loadList(reset: true);
  }

  // ==================== 详情 ====================

  /// 详情改为独立页面（明细行数由数据决定，浮层一屏装不下且没有系统返回）
  Future<void> _openDetail(Map<String, dynamic> item) async {
    final id = (item['id'] as num?)?.toInt() ?? 0;
    await context.push('/warehouse/inbound-detail?id=$id');
    if (!mounted) return;
    // 详情页里可能审核/入库/取消，回来必须刷新列表
    _onRefresh();
  }

  // ==================== 手动入库 ====================

  /// 明细行数由用户添加决定，从弹窗改为独立页面
  Future<void> _openManualPage() async {
    final msg = await context.push<String>('/warehouse/manual-inbound');
    if (!mounted) return;
    _onRefresh();
    if (msg != null) _toast(msg);
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  // ==================== UI ====================

  // 状态徽标（对齐 uniapp 底色+文字色）
  (Color, Color) _statusBadgeColors(String? status) {
    switch (status) {
      case '0':
        return (const Color(0xFFFFF3CD), kWarningColor); // 待审核 黄
      case '1':
        return (const Color(0xFFD4EDDA), kSuccessColor); // 已审核 绿
      case '2':
        return (const Color(0xFFE8F4FF), kInfoColor); // 已入库 蓝
      case '9':
        return (const Color(0xFFF8D7DA), kErrorColor); // 已取消 红
      default:
        return (const Color(0xFFF2F2F7), kTextSecondary);
    }
  }

  String _statusText(String? status) {
    switch (status) {
      case '0':
        return '✅ 待审核';
      case '1':
        return '✅ 已审核';
      case '2':
        return '📥 已入库';
      case '9':
        return '❌ 已取消';
      default:
        return '❓ 未知';
    }
  }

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

  String _dateOnlyText(dynamic v) {
    if (v == null) return '-';
    final s = v.toString().trim();
    if (s.isEmpty) return '-';
    final datePart = s.split(RegExp('[T ]')).first;
    // Go time.Time 零值（无数据时返回 0001-01-01）
    if (datePart.startsWith('0001-01-01') || datePart.startsWith('0000-00-00'))
      return '-';
    return datePart.length >= 10 ? datePart.substring(0, 10) : datePart;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        // 单击空白处隐藏软键盘
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: Stack(
            children: [
              Column(
                children: [
                  const NavBar(title: '入库记录'),
                  // 搜索 + 筛选按钮（对齐 uniapp）
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    color: Colors.white.withOpacity(0.93),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            // 搜索框：白底 + 白色外边框 + 白色内边框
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
                                          hintText: '搜索入库单号或供应商...',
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
                                        padding: const EdgeInsets.only(
                                          right: 12,
                                        ),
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
                            // 筛选按钮 + 红点 badge（浅蓝底，与列表页风格统一）
                            GestureDetector(
                              onTap: _openFilter,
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
                        // 激活筛选标签（对齐 uniapp）
                        if (_hasFilter)
                          Container(
                            padding: const EdgeInsets.only(top: 10, bottom: 10),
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
                                          _filterStatusIcon,
                                          _filterStatusText,
                                          _clearStatusFilter,
                                        ),
                                    ],
                                  ),
                                ),
                                GestureDetector(
                                  onTap: _clearAllFilters,
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      '清空',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: kErrorColor,
                                        fontWeight: FontWeight.w500,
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
                                  if (i == _list.length)
                                    return _buildLoadMore();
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
              // FAB 展开菜单（对齐 uniapp：扫描入库 / 手动记录）
              Positioned(
                right: 20,
                bottom: 40,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (_fabMenuOpen) ...[
                      GestureDetector(
                        onTap: () {
                          setState(() => _fabMenuOpen = false);
                          _openManualPage();
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.15),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('📷', style: TextStyle(fontSize: 16)),
                              SizedBox(width: 8),
                              Text(
                                '扫描入库',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: kTextPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          setState(() => _fabMenuOpen = false);
                          _openManualPage();
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.15),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('✏️', style: TextStyle(fontSize: 16)),
                              SizedBox(width: 8),
                              Text(
                                '手动记录',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: kTextPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    GestureDetector(
                      onTap: () => setState(() => _fabMenuOpen = !_fabMenuOpen),
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(26),
                          gradient: const LinearGradient(
                            colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: kInfoColor.withOpacity(0.4),
                              blurRadius: 20,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            _fabMenuOpen ? '✕' : '+',
                            style: const TextStyle(
                              fontSize: 24,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // 弹窗
              if (_showFilterPanel) _buildFilterPanel(),
            ],
          ),
        ),
      ),
    );
  }

  // ---- 激活筛选标签（对齐 uniapp） ----
  Widget _buildFilterTag(String icon, String text, VoidCallback onClose) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0x1A007AFF), Color(0x1A5AC8FA)],
        ),
        border: Border.all(color: kInfoColor.withOpacity(0.3), width: 1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(icon, style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 4),
          Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: kInfoColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onClose,
            child: Text(
              '✕',
              style: TextStyle(
                fontSize: 14,
                color: kInfoColor.withOpacity(0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- 筛选面板（底部弹出，对齐 uniapp） ----
  Widget _buildFilterPanel() {
    return GestureDetector(
      onTap: () => setState(() => _showFilterPanel = false),
      child: Container(
        color: Colors.black.withOpacity(0.4),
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
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0x0D000000), width: 0.5),
                    ),
                    gradient: LinearGradient(
                      colors: [Color(0xFFF8F9FA), Colors.white],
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
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Center(
                            child: Text(
                              '✕',
                              style: TextStyle(
                                fontSize: 16,
                                color: kTextSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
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
                          onTap: _showWarehousePicker,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            constraints: const BoxConstraints(minHeight: 44),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF9F9F9),
                              borderRadius: BorderRadius.circular(12),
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
                                          ? kTextTertiary
                                          : kTextPrimary,
                                    ),
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.only(right: 10),
                                  child: Text(
                                    '↓',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: kTextSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        // 状态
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
                          children: [
                            _buildStatusChip('', '全部'),
                            const SizedBox(width: 8),
                            _buildStatusChip('0', '⏳ 待审核'),
                            const SizedBox(width: 8),
                            _buildStatusChip('1', '✅ 已审核'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // 底部按钮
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
                          onPressed: _resetFilterPanel,
                          style: TextButton.styleFrom(
                            backgroundColor: const Color(0xFFF2F2F7),
                            foregroundColor: kTextPrimary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('🔄', style: TextStyle(fontSize: 16)),
                              SizedBox(width: 6),
                              Text(
                                '重置',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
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
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('✔️', style: TextStyle(fontSize: 16)),
                              SizedBox(width: 6),
                              Text(
                                '确定',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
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
    );
  }

  Widget _buildStatusChip(String value, String label) {
    final active = _filterStatus == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => _onStatusFilterChange(value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? kInfoColor : const Color(0xFFF2F2F7),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? kInfoColor : Colors.transparent,
              width: 1.5,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: kInfoColor.withOpacity(0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? Colors.white : kTextPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('📥', style: TextStyle(fontSize: 64)),
          const SizedBox(height: 12),
          const Text(
            '暂无入库单',
            style: TextStyle(fontSize: 16, color: kTextSecondary),
          ),
          const SizedBox(height: 4),
          const Text(
            '点击右下角按钮手动入库',
            style: TextStyle(fontSize: 13, color: kTextTertiary),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(Map<String, dynamic> item) {
    // 字段兼容 uniapp/Go
    final no = (item['receiptNo'] ?? item['inboundNo'] ?? '-').toString();
    final company = (item['companyName'] ?? item['supplierName'] ?? '-')
        .toString();
    final wh = (item['warehouseName'] ?? item['whName'] ?? '-').toString();
    final productCount = (item['productCount'] ?? item['totalVariety'] ?? 0)
        .toString();
    final totalAmount = (item['totalAmount'] ?? '0.00').toString();
    final receiptDate =
        (item['receiptDate'] ?? item['inboundDate'] ?? item['createTime']);
    final ticket = item['ticketNumber']?.toString() ?? '';
    final status = item['status']?.toString();
    final (bg, fg) = _statusBadgeColors(status);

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
            // 单号 + 状态
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    no,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: kTextPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _statusText(status),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // 供应商 + 仓库
            _buildInfoRow('🏢', '供应商：', company),
            _buildInfoRow('📍', '仓库：', wh),
            // 三项统计
            Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Colors.black.withOpacity(0.05),
                    width: 0.5,
                  ),
                  bottom: BorderSide(
                    color: Colors.black.withOpacity(0.05),
                    width: 0.5,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildCardStat('产品数', productCount, kTextPrimary),
                  ),
                  Container(
                    width: 0.5,
                    height: 30,
                    color: Colors.black.withOpacity(0.1),
                  ),
                  Expanded(
                    child: _buildCardStat('总金额', '¥$totalAmount', kErrorColor),
                  ),
                  Container(
                    width: 0.5,
                    height: 30,
                    color: Colors.black.withOpacity(0.1),
                  ),
                  Expanded(
                    child: _buildCardStat(
                      '入库日期',
                      _dateOnlyText(receiptDate),
                      kTextSecondary,
                      small: true,
                    ),
                  ),
                ],
              ),
            ),
            // footer：创建时间 + 票号 + 箭头
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '创建时间：${_dateText(item['createTime'])}',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                  ),
                ),
                if (ticket.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    '票号：$ticket',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                  ),
                ],
                const SizedBox(width: 8),
                const Text(
                  '›',
                  style: TextStyle(fontSize: 20, color: kTextTertiary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardStat(
    String label,
    String value,
    Color color, {
    bool small = false,
  }) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: kTextSecondary),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: small ? 12 : 14,
            fontWeight: small ? FontWeight.w400 : FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(String icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text(icon, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 13, color: kTextSecondary),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, color: kTextPrimary),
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
}
