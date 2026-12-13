import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';

/// 出库单列表页 — 单据级状态机（0待审核→1审核通过→2已出库 / 9已取消）
class OutboundListPage extends StatefulWidget {
  const OutboundListPage({super.key});

  @override
  State<OutboundListPage> createState() => _OutboundListPageState();
}

class _OutboundListPageState extends State<OutboundListPage> {
  List<dynamic> _list = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 10;
  String _searchKeyword = '';

  // 统计数据
  Map<String, dynamic> _stats = {};

  // 筛选
  String _filterWarehouseId = '';
  String _filterWarehouseName = '全部仓库';
  String _filterStatus = '';
  String _filterStatusText = '全部状态';

  List<Map<String, dynamic>> _warehouseOptions = [
    {'id': '', 'whName': '全部仓库'},
  ];

  // 状态机（与 Go 服务一致）
  final List<Map<String, String>> _statusList = const [
    {'value': '', 'text': '全部状态'},
    {'value': '0', 'text': '⏳ 待审核'},
    {'value': '1', 'text': '✅ 审核通过'},
    {'value': '2', 'text': '📤 已出库'},
    {'value': '9', 'text': '❌ 已取消'},
  ];

  // 仓库选择弹窗

  // 创建出库单已拆为独立页面（outbound_create_page），本页只保留筛选状态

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
        {'id': '', 'whName': '全部仓库'},
        ...res.data!.map(
          (e) => {
            'id': e['id']?.toString() ?? '',
            'whName': e['whName'] ?? '未知仓库',
          },
        ),
      ];
      setState(() => _warehouseOptions = opts.cast<Map<String, dynamic>>());
    }
  }

  Future<void> _loadStats() async {
    final res = await WarehouseApi.outboundStats();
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

    final res = await WarehouseApi.listOutbounds(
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

  // ---- 筛选选择器（底部抽屉） ----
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
    _loadList(reset: true);
  }

  Future<void> _openStatusPicker() async {
    final idx = await showAppPickerSheet(
      context,
      title: '📋 选择状态',
      options: [
        for (final s in _statusList) AppPickerOption(label: s['text']!),
      ],
      selectedIndex: _statusList.indexWhere((s) => s['value'] == _filterStatus),
    );
    if (idx == null || !mounted) return;
    setState(() {
      _filterStatus = _statusList[idx]['value']!;
      _filterStatusText = _statusList[idx]['text']!;
    });
    _loadList(reset: true);
  }

  // ---- 新建出库单：明细由用户动态添加，改为独立页面 ----
  Future<void> _openCreatePage() async {
    final msg = await context.push<String>('/warehouse/outbound-create');
    if (!mounted) return;
    _onRefresh();
    if (msg != null) _toast(msg);
  }

  // ---- 详情：改为独立页面（明细/日志行数由数据决定，浮层一屏装不下且没有系统返回） ----
  Future<void> _openDetail(Map<String, dynamic> item) async {
    final id = (item['id'] as num?)?.toInt() ?? 0;
    await context.push('/warehouse/outbound-detail?id=$id');
    if (!mounted) return;
    // 详情页里可能审核/出库/取消，回来必须刷新列表
    _onRefresh();
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  // ---- 状态样式（对齐 uniapp 色板：0橙/1蓝/2绿/9红） ----
  Color _statusColor(String? status) {
    switch (status) {
      case '0':
        return const Color(0xFFFF9500);
      case '1':
        return const Color(0xFF007AFF);
      case '2':
        return const Color(0xFF34C759);
      case '9':
        return const Color(0xFFFF3B30);
      default:
        return const Color(0xFF8E8E93);
    }
  }

  String _statusText(String? status) {
    switch (status) {
      case '0':
        return '⏳ 待审核';
      case '1':
        return '✅ 审核通过';
      case '2':
        return '📤 已出库';
      case '9':
        return '❌ 已取消';
      default:
        return '❓ 未知';
    }
  }

  String _typeText(String? t) {
    switch (t) {
      case '1':
        return '销售出库';
      case '2':
        return '调拨出库';
      case '3':
        return '盘亏出库';
      case '4':
        return '其他出库';
      default:
        return '领料出库';
    }
  }

  /// 年月日（兼容 RFC3339，过滤 Go 零值 0001-01-01）
  String _dateText(dynamic v) {
    if (v == null) return '-';
    var s = v.toString().trim();
    if (s.isEmpty) return '-';
    // 兼容 RFC3339（2026-05-31T11:15:35+08:00）与常规格式
    if (s.contains('T')) s = s.replaceFirst('T', ' ');
    s = s.length >= 10 ? s.substring(0, 10) : s;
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
                const NavBar(title: '出库记录'),
                // 搜索 + 筛选栏（对齐 uniapp）
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  color: Colors.white.withOpacity(0.93),
                  child: Column(
                    children: [
                      // 搜索框：白底 + 白色外边框 + 白色内边框 + 淡阴影（与入库记录一致）
                      Container(
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white, width: 1),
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
                                  hintText: '搜索出库单号...',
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
                                  contentPadding: const EdgeInsets.symmetric(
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
                      const SizedBox(height: 10),
                      // 筛选栏：仓库 + 状态 下拉 pill（对齐 uniapp）
                      Row(
                        children: [
                          GestureDetector(
                            onTap: _openWhPicker,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.06),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    '🏢',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _filterWarehouseName,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: kTextPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Text(
                                    '▼',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: kTextSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _openStatusPicker,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.06),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    '📋',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _filterStatusText,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: kTextPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Text(
                                    '▼',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: kTextSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                // 统计卡片
                _buildStatsCard(),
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
            // FAB 新建出库单（对齐 uniapp）
            Positioned(
              right: 20,
              bottom: 40,
              child: GestureDetector(
                onTap: _openCreatePage,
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
                  child: const Center(
                    child: Text(
                      '+',
                      style: TextStyle(fontSize: 24, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            // 弹窗

          ],
        ),
      ),
    );
  }

  Widget _buildStatsCard() {
    final total = _stats['total'] ?? 0;
    final pending = _stats['pendingReview'] ?? 0;
    final completed = _stats['outbound'] ?? 0;

    // 对齐 uniapp：白底圆角16 横条三项（总出库单蓝/待出库橙/已完成绿），数字 22px 无图标
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                Text(
                  '$total',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: kInfoColor,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '总出库单',
                  style: TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
          Container(
            width: 0.5,
            height: 36,
            color: Colors.black.withOpacity(0.1),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  '$pending',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: kWarningColor,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '待出库',
                  style: TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
          Container(
            width: 0.5,
            height: 36,
            color: Colors.black.withOpacity(0.1),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  '$completed',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: kSuccessColor,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '已完成',
                  style: TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('📤', style: TextStyle(fontSize: 64)),
          const SizedBox(height: 12),
          const Text(
            '暂无出库单',
            style: TextStyle(fontSize: 16, color: kTextSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(Map<String, dynamic> item) {
    // 对齐 uniapp：白底圆角16 + 纯色状态徽标 + 出库仓库/类型/生产订单/客户 + footer 数量
    final no = (item['outboundNo'] ?? '-').toString();
    final wh = (item['whName'] ?? item['warehouseName'] ?? '-').toString();
    final type = _typeText(item['outboundType']?.toString());
    final productionNo = item['productionOrderNo']?.toString() ?? '';
    final customerName = item['customerName']?.toString() ?? '';
    final variety = item['totalVariety'] ?? 0;
    final quantity = item['totalQuantity'] ?? 0;
    final date = _dateText(item['outboundDate'] ?? item['createTime']);
    final status = item['status']?.toString();

    return GestureDetector(
      onTap: () => _openDetail(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 单号 + 状态（纯色底白字）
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
                    color: _statusColor(status),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _statusText(status),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _buildInfoRow('🏢', '出库仓库：', wh),
            _buildInfoRow('📋', '出库类型：', type),
            if (productionNo.isNotEmpty)
              _buildInfoRow('🔧', '生产订单：', productionNo, highlight: true),
            if (customerName.isNotEmpty)
              _buildInfoRow('👤', '客户名称：', customerName),
            // footer：日期+N种物料 | 总数量（蓝大字）
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: Color(0x0D000000), width: 0.5),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        date,
                        style: const TextStyle(
                          fontSize: 12,
                          color: kTextSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '$variety种物料',
                        style: const TextStyle(
                          fontSize: 12,
                          color: kTextSecondary,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '$quantity',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: kInfoColor,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Padding(
                        padding: EdgeInsets.only(bottom: 2),
                        child: Text(
                          '总数量',
                          style: TextStyle(fontSize: 11, color: kTextSecondary),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(
    String icon,
    String label,
    String value, {
    bool highlight = false,
  }) {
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
              style: TextStyle(
                fontSize: 13,
                color: highlight ? kInfoColor : kTextPrimary,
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

}
