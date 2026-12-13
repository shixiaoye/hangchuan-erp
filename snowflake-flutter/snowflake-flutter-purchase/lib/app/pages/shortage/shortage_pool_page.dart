import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/purchase_api.dart';

/// 缺料待办 — 缺料池一键闭环（勾选 → 合并生成采购申请）
class ShortagePoolPage extends StatefulWidget {
  const ShortagePoolPage({super.key});

  @override
  State<ShortagePoolPage> createState() => _ShortagePoolPageState();
}

class _ShortagePoolPageState extends State<ShortagePoolPage> {
  // 筛选
  String _currentTab = '';
  String _keyword = '';
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchTimer;

  // 列表
  final List<Map<String, dynamic>> _rows = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 20;

  // 统计
  int _totalCount = 0;
  int _pendingCount = 0;
  int _inPurchaseCount = 0;
  int _resolvedCount = 0;
  int _heldCount = 0;

  // 选择模式
  bool _selectMode = false;
  final Set<int> _selectedIds = {};

  static const _statusNames = {
    '0': '待采购',
    '1': '采购中',
    '2': '已解决',
    '3': '已挂起',
  };

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  String statusName(dynamic status) => _statusNames['${status ?? ''}'] ?? '未知';

  Color statusColor(String status) {
    switch (status) {
      case '1':
        return kInfoColor;
      case '2':
        return kSuccessColor;
      case '3':
        return kTextSecondary;
      default:
        return kErrorColor;
    }
  }

  // 可选页签（仅待采购/已挂起可勾选合并；全部页签不显示选择按钮，避免无可选行的困惑）
  bool get _canSelect => _currentTab == '0' || _currentTab == '3';

  // ========== 数据加载 ==========

  Future<void> _loadData() async {
    await Future.wait([_loadSummary(), _loadList()]);
  }

  Future<void> _loadSummary() async {
    try {
      final res = await PurchaseApi.shortageSummary();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _totalCount = (res.data!['total'] as num?)?.toInt() ?? 0;
          _pendingCount = (res.data!['pending'] as num?)?.toInt() ?? 0;
          _inPurchaseCount = (res.data!['inPurchase'] as num?)?.toInt() ?? 0;
          _resolvedCount = (res.data!['resolved'] as num?)?.toInt() ?? 0;
          _heldCount = (res.data!['held'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (e) {
      debugPrint('缺料池-加载统计失败: $e');
    }
  }

  Future<void> _loadList() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final res = await PurchaseApi.shortageList(
        pageNum: _pageNum,
        pageSize: _pageSize,
        status: _currentTab.isEmpty ? null : _currentTab,
        materialName: _keyword.isEmpty ? null : _keyword,
      );
      if (mounted && res.isSuccess && res.data != null) {
        final rows = (res.data!['rows'] as List<dynamic>? ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        setState(() {
          if (_pageNum == 1) {
            _rows
              ..clear()
              ..addAll(rows);
          } else {
            _rows.addAll(rows);
          }
          _hasMore = rows.length >= _pageSize;
        });
      }
    } catch (e) {
      debugPrint('缺料池-加载列表失败: $e');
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
      _rows.clear();
      _selectedIds.clear();
      _selectMode = false;
    });
    _loadList();
  }

  void _onKeywordChanged(String v) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 500), () {
      setState(() {
        _keyword = v.trim();
        _pageNum = 1;
        _hasMore = true;
      });
      _loadList();
    });
  }

  // ========== 选择与合并 ==========

  void _toggleSelectMode() {
    setState(() {
      _selectMode = !_selectMode;
      _selectedIds.clear();
    });
  }

  void _toggleRow(int id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _confirmMerge() async {
    if (_selectedIds.isEmpty) {
      _toast('请先勾选要合并的缺料记录');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('合并生成采购申请'),
        content: Text(
          '将选中的 ${_selectedIds.length} 条缺料记录合并生成一张采购申请单。\n'
          '同物料的缺料将按行保留，可追溯到原提料单。',
          style: const TextStyle(fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kPrimaryColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认合并'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final res = await PurchaseApi.mergeShortage(ids: _selectedIds.toList());
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      final prId = (res.data!['purchaseRequestId'] as num?)?.toInt() ?? 0;
      _toast('合并成功，已生成采购申请单');
      setState(() {
        _selectedIds.clear();
        _selectMode = false;
        _pageNum = 1;
      });
      await _loadData();
      if (prId > 0 && mounted) {
        context.push('/requests/$prId');
      }
    } else {
      _toast(res.msg ?? '合并失败');
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  // ========== UI ==========

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: NavBar(
        title: '缺料待办',
        actions: [
          if (_canSelect)
            GestureDetector(
              onTap: _toggleSelectMode,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: (_selectMode ? kPrimaryColor : kPrimaryColor.withOpacity(0.1)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _selectMode ? '取消' : '选择',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _selectMode ? Colors.white : kPrimaryColor),
                ),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: GestureDetector(
        // 点击空白处收起键盘
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Column(
          children: [
            const SizedBox(height: 12),
            _buildSearchBar(),
            const SizedBox(height: 12),
            _buildStatsCard(),
            const SizedBox(height: 12),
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
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                    itemCount: _rows.length + (_loading || _hasMore ? 1 : 0) + 1,
                    itemBuilder: (context, index) {
                      if (index == 0 && _rows.isEmpty && !_loading) {
                        return _buildEmpty();
                      }
                      if (index < _rows.length) {
                        return _buildShortageCard(_rows[index]);
                      }
                      if (index == _rows.length && _hasMore) {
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
      bottomNavigationBar: _selectMode
          ? Container(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, -4))],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '已选 ${_selectedIds.length} 条',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                        ),
                        const Text('合并后生成采购申请单', style: TextStyle(fontSize: 12, color: kTextSecondary)),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: kPrimaryColor,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    ),
                    onPressed: _confirmMerge,
                    child: const Text('合并生成采购申请'),
                  ),
                ],
              ),
            )
          : null,
    );
  }

  // ========== 搜索框（对齐供应商页：白底 + 白色外边框 + 淡阴影 + 防抖搜索） ==========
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
          BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2)),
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
              controller: _searchCtrl,
              onChanged: _onKeywordChanged,
              style: const TextStyle(fontSize: 15, color: kTextPrimary),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: '搜索物料名称',
                hintStyle: const TextStyle(color: Color(0xFFC7C7CC), fontSize: 15),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Colors.white, width: 1),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Colors.white, width: 1),
                ),
                contentPadding: EdgeInsets.zero,
                isDense: true,
              ),
              inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[^\u0000-\uFFFF]'))],
              contextMenuBuilder: buildZhContextMenu,
            ),
          ),
          if (_keyword.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchCtrl.clear();
                _onKeywordChanged('');
              },
              child: const Text(
                '✕',
                style: TextStyle(fontSize: 20, color: kTextSecondary),
              ),
            ),
        ],
      ),
    );
  }

  // ========== 统计卡片（点击切换状态筛选，选中项高亮背景，对齐供应商页） ==========
  Widget _buildStatsCard() {
    final stats = [
      _StatItem(label: '全部', value: '$_totalCount', color: kTextPrimary, filter: ''),
      _StatItem(label: '待采购', value: '$_pendingCount', color: kErrorColor, filter: '0'),
      _StatItem(label: '采购中', value: '$_inPurchaseCount', color: kInfoColor, filter: '1'),
      _StatItem(label: '已解决', value: '$_resolvedCount', color: kSuccessColor, filter: '2'),
      _StatItem(label: '已挂起', value: '$_heldCount', color: kTextSecondary, filter: '3'),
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
                    color: item.filter == _currentTab ? kInfoColor : Colors.transparent,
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

  // ========== 缺料卡片 ==========
  Widget _buildShortageCard(Map<String, dynamic> row) {
    final id = (row['id'] as num?)?.toInt() ?? 0;
    final status = '${row['status'] ?? ''}';
    final color = statusColor(status);
    final shortage = (row['shortageQuantity'] as num?)?.toDouble() ?? 0;
    final resolved = (row['resolvedQuantity'] as num?)?.toDouble() ?? 0;
    final selectable = _selectMode && (status == '0' || status == '3');
    final isSelected = _selectedIds.contains(id);

    return GestureDetector(
      onTap: () {
        if (_selectMode) {
          if (selectable) {
            _toggleRow(id);
          } else {
            _toast('仅待采购/已挂起的记录可勾选合并');
          }
        } else {
          _showDetailSheet(row);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: _glassDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (_selectMode) ...[
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected ? kPrimaryColor : Colors.transparent,
                      border: Border.all(
                        color: selectable ? (isSelected ? kPrimaryColor : kTextSecondary) : const Color(0x22000000),
                        width: 1.5,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(Icons.check, size: 14, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row['materialName']?.toString() ?? '-',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        row['specification']?.toString() ?? '-',
                        style: const TextStyle(fontSize: 12, color: kTextSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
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
            // 数量
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('缺口数量', style: TextStyle(fontSize: 11, color: kTextSecondary)),
                      const SizedBox(height: 2),
                      Text(
                        '${_fmtNum(shortage)} ${row['unit'] ?? ''}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kErrorColor),
                      ),
                    ],
                  ),
                ),
                if (resolved > 0)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('已回补', style: TextStyle(fontSize: 11, color: kTextSecondary)),
                        const SizedBox(height: 2),
                        Text(
                          '${_fmtNum(resolved)}',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kSuccessColor),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('来源提料单', style: TextStyle(fontSize: 11, color: kTextSecondary)),
                      const SizedBox(height: 2),
                      Text(
                        row['requisitionNo']?.toString() ?? '-',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF1C1C1E)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x0A000000), width: 0.5))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '生产订单：${row['productionOrderNo']?.toString() ?? '-'}',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    row['warehouseName']?.toString() ?? '-',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ========== 详情底部弹窗 ==========
  // 字段行最多 10 项（含 2 个条件项）+ 底部按钮，默认高度（9/16 屏）撞不下，
  // 所以开 isScrollControlled + 75% 屏高上限，字段区可滚，标题与按钮固定。
  void _showDetailSheet(Map<String, dynamic> row) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        final status = '${row['status'] ?? ''}';
        final color = statusColor(status);
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 拖拽条（与统一弹层一致）
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0E0E5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          row['materialName']?.toString() ?? '-',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                        child: Text(statusName(status), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(row['specification']?.toString() ?? '-', style: const TextStyle(fontSize: 13, color: kTextSecondary)),
                  const SizedBox(height: 14),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _detailRow('缺口数量', '${_fmtNum(row['shortageQuantity'])} ${row['unit'] ?? ''}'),
                          _detailRow('需求数量', '${_fmtNum(row['requiredQuantity'])} ${row['unit'] ?? ''}'),
                          _detailRow('当前库存', '${_fmtNum(row['currentStock'])} ${row['unit'] ?? ''}'),
                          _detailRow('已回补', '${_fmtNum(row['resolvedQuantity'])}'),
                          _detailRow('来源提料单', row['requisitionNo']?.toString() ?? '-'),
                          _detailRow('生产订单', row['productionOrderNo']?.toString() ?? '-'),
                          _detailRow('BOM编号', row['bomNo']?.toString() ?? '-'),
                          _detailRow('仓库', row['warehouseName']?.toString() ?? '-'),
                          if (row['transferAvailableQuantity'] != null && (row['transferAvailableQuantity'] as num) > 0)
                            _detailRow('可调拨', '${_fmtNum(row['transferAvailableQuantity'])}（其他仓库有货）'),
                          if (row['holdReason'] != null && '${row['holdReason']}'.isNotEmpty)
                            _detailRow('挂起原因', '${row['holdReason']}'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: kPrimaryColor, padding: const EdgeInsets.symmetric(vertical: 12)),
                      onPressed: () {
                        Navigator.pop(ctx);
                        if (status == '0' || status == '3') {
                          setState(() {
                            _selectMode = true;
                            _selectedIds.add((row['id'] as num).toInt());
                          });
                        }
                      },
                      child: Text(status == '0' || status == '3' ? '加入合并' : '该记录已进入采购流程'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 80, child: Text(label, style: const TextStyle(fontSize: 13, color: kTextSecondary))),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 13, color: Color(0xFF1C1C1E)), maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  String _fmtNum(dynamic v) {
    final d = (v as num?)?.toDouble() ?? 0;
    return d == d.roundToDouble() ? '${d.toInt()}' : d.toStringAsFixed(2);
  }

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: const [
          Text('📦', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text('暂无缺料记录', style: TextStyle(fontSize: 14, color: kTextSecondary)),
        ],
      ),
    );
  }

  Widget _buildLoadingFooter() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: const Center(
        child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      ),
    );
  }

  Widget _buildNoMore() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: const Center(child: Text('— 没有更多了 —', style: TextStyle(fontSize: 13, color: kTextSecondary))),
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
