import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';

/// 盘点管理页 — 复刻微信小程序 pkgWarehouse/stock-check
class StockCheckPage extends StatefulWidget {
  const StockCheckPage({super.key});

  @override
  State<StockCheckPage> createState() => _StockCheckPageState();
}

class _StockCheckPageState extends State<StockCheckPage> {
  List<dynamic> _list = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 20;

  // 统计数据
  Map<String, dynamic> _stats = {};

  // 筛选
  String _filterWhId = '';
  String _filterWhName = '全部仓库';
  String _filterStatus = '';
  String _filterStatusText = '全部状态';
  List<Map<String, dynamic>> _warehouseOptions = [
    {'id': '', 'whName': '全部仓库'},
  ];

  // 状态机：0待盘点 1盘点中 2待审核 3已完成 9已取消（与 Go 服务一致）
  final List<Map<String, String>> _statusList = const [
    {'value': '', 'text': '全部状态'},
    {'value': '0', 'text': '⏳ 待盘点'},
    {'value': '1', 'text': '🔍 盘点中'},
    {'value': '2', 'text': '📋 待审核'},
    {'value': '3', 'text': '✅ 已完成'},
    {'value': '9', 'text': '❌ 已取消'},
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
    final res = await WarehouseApi.checkStats();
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

    final res = await WarehouseApi.listChecks(
      pageNum: _pageNum,
      pageSize: _pageSize,
      whId: _filterWhId.isNotEmpty ? _filterWhId : null,
      status: _filterStatus.isNotEmpty ? _filterStatus : null,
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

  void _onRefresh() {
    _loadStats();
    _loadList(reset: true);
  }

  // ---- 筛选（底部单选抽屉） ----
  Future<void> _openWhPicker() async {
    final idx = await showAppPickerSheet(
      context,
      title: '📍 选择仓库',
      options: [
        for (final w in _warehouseOptions)
          AppPickerOption(label: w['whName'] as String? ?? ''),
      ],
      selectedIndex: _warehouseOptions.indexWhere(
        (w) => w['id'] == _filterWhId,
      ),
    );
    if (idx == null || !mounted) return;
    final wh = _warehouseOptions[idx];
    setState(() {
      _filterWhId = wh['id'] as String? ?? '';
      _filterWhName = wh['whName'] as String? ?? '全部仓库';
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
    final s = _statusList[idx];
    setState(() {
      _filterStatus = s['value']!;
      _filterStatusText = s['text']!;
    });
    _loadList(reset: true);
  }

  // ---- 创建盘点单 ----
  String _dateText(dynamic v) {
    if (v == null) return '';
    final s = v.toString();
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  Future<void> _openCreateSheet() async {
    final warehouses = _warehouseOptions
        .where((w) => (w['id'] as String? ?? '').isNotEmpty)
        .toList();
    if (warehouses.isEmpty) {
      AppToast.show(context, '暂无可用仓库');
      return;
    }

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      // 弹层里有仓库/类型选择，别让下拉或遮罩把已选内容静默丢掉
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CreateCheckSheet(warehouses: warehouses),
    );
    if (created != true || !mounted) return;
    AppToast.show(context, '创建成功', type: AppToastType.success);
    _onRefresh();
  }

  // ---- 状态样式 ----
  Color _statusColor(String? status) {
    switch (status) {
      case '0':
        return kWarningColor;
      case '1':
        return kInfoColor;
      case '2':
        return const Color(0xFFAF52DE);
      case '3':
        return kSuccessColor;
      case '9':
        return kErrorColor;
      default:
        return kTextSecondary;
    }
  }

  String _statusText(String? status) {
    switch (status) {
      case '0':
        return '⏳ 待盘点';
      case '1':
        return '🔍 盘点中';
      case '2':
        return '📋 待审核';
      case '3':
        return '✅ 已完成';
      case '9':
        return '❌ 已取消';
      default:
        return '❓ 未知';
    }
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
                const NavBar(title: '盘点管理'),
                // 筛选栏
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  color: Colors.white.withOpacity(0.9),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: _openWhPicker,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF2F2F7),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('🏢', style: TextStyle(fontSize: 14)),
                              const SizedBox(width: 4),
                              Text(
                                _filterWhName,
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
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF2F2F7),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('📋', style: TextStyle(fontSize: 14)),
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
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                              itemCount: _list.length + 1,
                              itemBuilder: (_, i) {
                                if (i == _list.length) return _buildLoadMore();
                                return _buildCheckItem(
                                  _list[i] as Map<String, dynamic>,
                                );
                              },
                            ),
                          ),
                        ),
                ),
              ],
            ),
            // FAB
            Positioned(
              right: 24,
              bottom: 40,
              child: GestureDetector(
                onTap: _openCreateSheet,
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
                      '+',
                      style: TextStyle(fontSize: 28, color: Colors.white),
                    ),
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
    final total = _stats['total'] ?? 0;
    final pending = _stats['pending'] ?? 0;
    final checking = _stats['checking'] ?? 0;
    final completed = _stats['completed'] ?? 0;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          _buildStatItem('📋', '$total', '总盘点单'),
          _buildStatItem('⏳', '$pending', '待盘点'),
          _buildStatItem('🔍', '$checking', '盘点中'),
          _buildStatItem('✅', '$completed', '已完成'),
        ],
      ),
    );
  }

  Widget _buildStatItem(String icon, String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(icon, style: const TextStyle(fontSize: 12)),
              const SizedBox(width: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: kInfoColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: kTextSecondary),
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
          const Text('📋', style: TextStyle(fontSize: 64)),
          const SizedBox(height: 12),
          const Text(
            '暂无盘点记录',
            style: TextStyle(fontSize: 16, color: kTextSecondary),
          ),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: _openCreateSheet,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('创建盘点单'),
            style: TextButton.styleFrom(
              backgroundColor: kInfoColor.withOpacity(0.1),
              foregroundColor: kInfoColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckItem(Map<String, dynamic> item) {
    return GestureDetector(
      onTap: () {
        context.push('/warehouse/stock-check-detail?id=${item['id']}');
      },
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
            // 头部：单号+状态
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  item['checkNo'] ?? item['check_no'] ?? '-',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor(
                      item['status']?.toString(),
                    ).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _statusText(item['status']?.toString()),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: _statusColor(item['status']?.toString()),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // 信息行
            _buildInfoRow(
              '🏢',
              '盘点仓库',
              item['warehouseName'] ?? item['wh_name'] ?? '-',
            ),
            _buildInfoRow(
              '📦',
              '物料种类',
              '${item['materialTypes'] ?? item['material_types'] ?? 0} 种',
            ),
            if ((item['diffQty'] ?? item['diff_qty'] ?? 0) > 0)
              _buildInfoRow(
                '⚠️',
                '差异项',
                '${item['diffQty'] ?? item['diff_qty'] ?? 0} 项',
              ),
            const SizedBox(height: 8),
            // 底部
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _dateText(
                    item['checkDate'] ??
                        item['check_date'] ??
                        item['createTime'],
                  ),
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
                if ((item['checkerName'] ?? item['checker']) != null &&
                    (item['checkerName'] ?? item['checker'])
                        .toString()
                        .isNotEmpty)
                  Text(
                    '盘点人: ${item['checkerName'] ?? item['checker']}',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text(icon, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 4),
          Text(
            '$label：',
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

/// 创建盘点单底部弹层。
///
/// 仓库、类型、盘点人三个状态都活在弹层自己的 State 里：showModalBottomSheet
/// 的 builder 只构建一次，父页面 setState 触不到它，选完仓库必须在这里刷。
class _CreateCheckSheet extends StatefulWidget {
  const _CreateCheckSheet({required this.warehouses});

  final List<Map<String, dynamic>> warehouses;

  @override
  State<_CreateCheckSheet> createState() => _CreateCheckSheetState();
}

class _CreateCheckSheetState extends State<_CreateCheckSheet> {
  static const List<Map<String, String>> _checkTypes = [
    {'value': '0', 'text': '全盘'},
    {'value': '1', 'text': '抽盘'},
    {'value': '2', 'text': '循环盘点'},
  ];

  String _whId = '';
  String _whName = '';
  String _checkType = '0'; // 0全盘 1抽盘 2循环盘点
  bool _submitting = false;
  final TextEditingController _checkerCtrl = TextEditingController();

  @override
  void dispose() {
    _checkerCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickWarehouse() async {
    final idx = await showAppPickerSheet(
      context,
      title: '🏢 选择仓库',
      options: [
        for (final w in widget.warehouses)
          AppPickerOption(label: w['whName'] as String? ?? ''),
      ],
      selectedIndex: widget.warehouses.indexWhere(
        (w) => (w['id'] as String? ?? '') == _whId,
      ),
    );
    if (idx == null || !mounted) return;
    final wh = widget.warehouses[idx];
    setState(() {
      _whId = wh['id'] as String? ?? '';
      _whName = wh['whName'] as String? ?? '';
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (_whId.isEmpty) {
      AppToast.show(context, '请选择仓库', type: AppToastType.error);
      return;
    }
    setState(() => _submitting = true);

    final res = await WarehouseApi.generateCheck(
      whId: int.parse(_whId),
      checkType: _checkType,
      checker: _checkerCtrl.text.trim(),
    );
    if (!mounted) return;
    if (res.isSuccess) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _submitting = false);
      AppToast.show(context, res.msg ?? '创建失败', type: AppToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    // 键盘弹起时上推面板，并留出至少能放下表单的高度
    var maxH = mq.size.height * 0.8 - mq.viewInsets.bottom;
    if (maxH < 280) maxH = 280;

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 10),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE0E0E5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 16, 0),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '📋 创建盘点单',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: kTextPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(false),
                      icon: const Icon(
                        Icons.close,
                        color: kTextSecondary,
                        size: 24,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '系统将自动生成该仓库的盘点清单，包含所有库存物料',
                        style: TextStyle(fontSize: 13, color: kTextSecondary),
                      ),
                      const SizedBox(height: 16),
                      _field(
                        label: '盘点仓库',
                        required: true,
                        child: GestureDetector(
                          onTap: _pickWarehouse,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF2F2F7),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _whName.isEmpty ? '请选择仓库' : _whName,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: _whName.isEmpty
                                          ? kTextTertiary
                                          : kTextPrimary,
                                    ),
                                  ),
                                ),
                                const Text(
                                  '›',
                                  style: TextStyle(
                                    fontSize: 18,
                                    color: Color(0xFFC7C7CC),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      _field(
                        label: '盘点类型',
                        required: true,
                        child: Row(
                          children: [
                            for (var i = 0; i < _checkTypes.length; i++) ...[
                              if (i > 0) const SizedBox(width: 8),
                              _typeChip(_checkTypes[i]),
                            ],
                          ],
                        ),
                      ),
                      _field(
                        label: '盘点人',
                        child: AppSheetInput(
                          controller: _checkerCtrl,
                          hint: '请输入盘点人姓名（可选）',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: GestureDetector(
                  onTap: _submitting ? null : _submit,
                  child: Container(
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: kInfoColor.withOpacity(0.4),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Text(
                      _submitting ? '创建中...' : '确认创建',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field({
    required String label,
    required Widget child,
    bool required = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                if (required) ...[
                  const Text(
                    '*',
                    style: TextStyle(fontSize: 14, color: kErrorColor),
                  ),
                  const SizedBox(width: 2),
                ],
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }

  Widget _typeChip(Map<String, String> item) {
    final active = _checkType == item['value'];
    return GestureDetector(
      onTap: () => setState(() => _checkType = item['value']!),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: active ? kInfoColor.withOpacity(0.1) : const Color(0xFFF2F2F7),
          borderRadius: BorderRadius.circular(12),
          border: active
              ? Border.all(color: kInfoColor.withOpacity(0.3))
              : null,
        ),
        child: Text(
          item['text']!,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: active ? kInfoColor : kTextSecondary,
          ),
        ),
      ),
    );
  }
}
