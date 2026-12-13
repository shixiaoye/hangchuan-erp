import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/purchase_api.dart';

/// 拆单分配供应商 — 采购申请（已审核）→ 按供应商分组生成采购订单并下发
/// 流程：自动按首选供应商分组展示 → 未分配明细人工指定供应商（支持批量）→ 生成订单
class SplitPage extends StatefulWidget {
  final int id;

  const SplitPage({super.key, required this.id});

  @override
  State<SplitPage> createState() => _SplitPageState();
}

class _SplitPageState extends State<SplitPage> {
  bool _loading = true;
  bool _splitting = false;
  String? _error;
  Map<String, dynamic>? _preview;

  // 供应商选项（下拉分配用）
  List<Map<String, dynamic>> _suppliers = [];

  // 人工分配：itemId -> supplierId
  final Map<int, int> _assign = {};
  // 勾选的明细（批量应用到勾选，未分配区与分组批量改配共用）
  final Set<int> _selected = {};
  // 批量指定供应商
  int? _batchSupplierId;
  // 分组批量改配模式：当前处于批量模式的分组 supplierId（null=未开启）
  int? _batchGroupId;

  // 拆单成功结果（弹窗展示生成订单号）
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  // ========== 数据加载 ==========

  Future<void> _loadPreview() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await PurchaseApi.splitPreview(widget.id);
      if (!mounted) return;
      if (res.isSuccess && res.data != null) {
        setState(() {
          _preview = res.data;
          // 初始化未分配明细的分配记录
          for (final it in _unassigned) {
            final itemId = (it['itemId'] as num?)?.toInt() ?? 0;
            if (itemId > 0 && !_assign.containsKey(itemId)) {
              _assign[itemId] = 0;
            }
          }
        });
      } else {
        setState(() => _error = res.msg ?? '加载失败');
      }
    } catch (e) {
      if (mounted) setState(() => _error = '网络请求失败');
      debugPrint('拆单预览-加载失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSuppliers() async {
    try {
      final res = await PurchaseApi.supplierOptions();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _suppliers = res.data!
              .map((e) => e as Map<String, dynamic>)
              .toList();
        });
      }
    } catch (e) {
      debugPrint('拆单-供应商选项加载失败: $e');
    }
  }

  // ========== 解析预览数据 ==========

  List<Map<String, dynamic>> get _groups =>
      ((_preview?['groups'] as List<dynamic>?) ?? [])
          .map((e) => e as Map<String, dynamic>)
          .toList();

  List<Map<String, dynamic>> get _unassigned =>
      ((_preview?['unassigned'] as List<dynamic>?) ?? [])
          .map((e) => e as Map<String, dynamic>)
          .toList();

  int get _unassignedCount =>
      ((_preview?['unassignedCount'] as num?)?.toInt()) ?? _unassigned.length;

  /// 明细在原分组中的默认供应商（未分配明细返回 null）
  int? _defaultSupplierOf(int itemId) {
    for (final g in _groups) {
      final gid = (g['supplierId'] as num?)?.toInt() ?? 0;
      for (final it in ((g['items'] as List<dynamic>?) ?? [])) {
        final m = it as Map<String, dynamic>;
        if (((m['itemId'] as num?)?.toInt() ?? 0) == itemId) return gid;
      }
    }
    return null;
  }

  /// 已改配明细（原分组内但已人工改到其他供应商）
  List<Map<String, dynamic>> get _reassigned {
    final result = <Map<String, dynamic>>[];
    for (final g in _groups) {
      final gid = (g['supplierId'] as num?)?.toInt() ?? 0;
      for (final it in ((g['items'] as List<dynamic>?) ?? [])) {
        final m = it as Map<String, dynamic>;
        final itemId = (m['itemId'] as num?)?.toInt() ?? 0;
        if (itemId > 0 && (_assign[itemId] ?? 0) > 0 && _assign[itemId] != gid) {
          result.add(m);
        }
      }
    }
    return result;
  }

  /// 待分配明细总数（未分配 + 改配）
  int get _pendingCount => _unassigned.length + _reassigned.length;

  String _supplierName(int supplierId) {
    for (final s in _suppliers) {
      if ((s['id'] as num?)?.toInt() == supplierId) {
        return s['supplierName']?.toString() ?? '供应商$supplierId';
      }
    }
    return '';
  }

  String _fmtAmount(dynamic v) {
    final d = (v as num?)?.toDouble() ?? 0;
    return d.toStringAsFixed(2);
  }

  // ========== 供应商选择 ==========

  /// 底部单选抽屉选择供应商，返回 supplierId；defaultSupplierId 不为空时提供「恢复原分组」选项（返回 -1）
  ///
  /// 供应商名称不可预测且可能超过 8 家，改用带搜索的统一抽屉；
  /// 「恢复原分组」占第 0 项，其余下标换算回 _suppliers。
  Future<int?> _pickSupplier({int? defaultSupplierId}) async {
    if (_suppliers.isEmpty) await _loadSuppliers();
    if (!mounted) return null;
    final canRestore = defaultSupplierId != null && defaultSupplierId > 0;
    final idx = await showAppPickerSheet(
      context,
      title: '选择供应商',
      searchable: true,
      searchHint: '搜索供应商',
      emptyText: '暂无供应商',
      options: [
        if (canRestore)
          const AppPickerOption(label: '恢复原分组', subtitle: '回到首选供应商'),
        for (final s in _suppliers)
          AppPickerOption(
            label: s['supplierName']?.toString() ??
                '供应商${(s['id'] as num?)?.toInt() ?? 0}',
            subtitle: (s['contactPerson']?.toString() ?? '').isEmpty
                ? null
                : s['contactPerson'].toString(),
          ),
      ],
    );
    if (idx == null) return null;
    if (canRestore && idx == 0) return -1;
    final i = canRestore ? idx - 1 : idx;
    if (i < 0 || i >= _suppliers.length) return null;
    return (_suppliers[i]['id'] as num?)?.toInt();
  }

  // ========== 人工分配操作 ==========

  Future<void> _assignSupplier(int itemId, {int? defaultSupplierId}) async {
    final sid = await _pickSupplier(defaultSupplierId: defaultSupplierId);
    if (sid == null || !mounted) return;
    setState(() {
      if (sid == -1) {
        // 恢复原分组（首选供应商）
        _assign.remove(itemId);
      } else {
        _assign[itemId] = sid;
      }
    });
  }

  void _applyToSelected() {
    if (_batchSupplierId == null || _batchSupplierId == 0 || _selected.isEmpty) return;
    setState(() {
      for (final id in _selected) {
        _assign[id] = _batchSupplierId!;
      }
      _selected.clear();
    });
  }

  void _applyToAll() {
    if (_batchSupplierId == null || _batchSupplierId == 0) return;
    setState(() {
      for (final it in _unassigned) {
        final itemId = (it['itemId'] as num?)?.toInt() ?? 0;
        if (itemId > 0) _assign[itemId] = _batchSupplierId!;
      }
      _selected.clear();
    });
  }

  // ========== 执行拆单 ==========

  /// 一键自动拆单：按首选供应商生成订单并下发
  Future<void> _autoSplit() async {
    // 执行前二次确认，避免误触
    final confirmed = await _confirmSplit(
      '确认一键拆单下发？',
      '将按各物料首选供应商生成 ${_groups.length} 张采购订单并下发，供应商端立即可见接单。\n\n拆单后申请将变为「已转单」，且无法撤销。',
    );
    if (!confirmed || !mounted) return;
    setState(() => _splitting = true);
    try {
      final res = await PurchaseApi.splitRequest(widget.id);
      if (!mounted) return;
      if (res.isSuccess && res.data != null) {
        setState(() {
          _result = res.data;
          _preview = null;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showResultSheet();
        });
      } else {
        _showError(res.msg ?? '拆单失败');
      }
    } catch (e) {
      if (mounted) _showError('网络请求失败');
      debugPrint('自动拆单-失败: $e');
    } finally {
      if (mounted) setState(() => _splitting = false);
    }
  }

  /// 人工指定供应商拆单（含分组改配，按最终归属生成订单）
  Future<void> _manualSplit() async {
    // 收集所有明细的最终归属：组内默认归组供应商，改配/未分配按 _assign
    final finalAssign = <int, int>{};
    for (final g in _groups) {
      final gid = (g['supplierId'] as num?)?.toInt() ?? 0;
      if (gid <= 0) continue;
      for (final it in ((g['items'] as List<dynamic>?) ?? [])) {
        final m = it as Map<String, dynamic>;
        final itemId = (m['itemId'] as num?)?.toInt() ?? 0;
        if (itemId <= 0) continue;
        final custom = _assign[itemId] ?? 0;
        finalAssign[itemId] = custom > 0 ? custom : gid;
      }
    }
    var pending = 0;
    for (final it in _unassigned) {
      final itemId = (it['itemId'] as num?)?.toInt() ?? 0;
      if (itemId <= 0) continue;
      final custom = _assign[itemId] ?? 0;
      if (custom > 0) {
        finalAssign[itemId] = custom;
      } else {
        pending++;
      }
    }
    if (pending > 0) {
      _showError('还有 $pending 条明细未指定供应商');
      return;
    }
    if (finalAssign.isEmpty) {
      _showError('请先为明细选择供应商');
      return;
    }
    // 按供应商分组
    final bySupplier = <int, List<int>>{};
    finalAssign.forEach((itemId, sid) {
      if (sid > 0) bySupplier.putIfAbsent(sid, () => []).add(itemId);
    });
    final assignments = bySupplier.entries
        .map((e) => {'supplierId': e.key, 'itemIds': e.value})
        .toList();

    // 执行前二次确认，避免误触
    final confirmed = await _confirmSplit(
      '确认生成订单下发？',
      '将按最终归属生成 ${assignments.length} 张采购订单并下发，供应商端立即可见接单。\n\n拆单后申请将变为「已转单」，且无法撤销。',
    );
    if (!confirmed || !mounted) return;

    setState(() => _splitting = true);
    try {
      final res = await PurchaseApi.splitManual(widget.id, assignments);
      if (!mounted) return;
      if (res.isSuccess && res.data != null) {
        setState(() {
          _result = res.data;
          _preview = null;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showResultSheet();
        });
      } else {
        _showError(res.msg ?? '分配失败');
      }
    } catch (e) {
      if (mounted) _showError('网络请求失败');
      debugPrint('人工拆单-失败: $e');
    } finally {
      if (mounted) setState(() => _splitting = false);
    }
  }

  void _showError(String msg) {
    AppToast.show(context, msg, type: AppToastType.error);
  }

  void _closeResult() {
    setState(() => _result = null);
    if (mounted) context.pop(true);
  }

  // ========== UI ==========

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: const NavBar(title: '拆单分配供应商'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _error != null
              ? _buildError()
              : RefreshIndicator(
                  onRefresh: _loadPreview,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSummaryCard(),
                        if (_groups.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          const Text('将生成的订单（按首选供应商分组）',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
                          const SizedBox(height: 8),
                          for (final g in _groups) ...[
                            _buildGroupCard(g),
                            const SizedBox(height: 12),
                          ],
                        ],
                        if (_unassigned.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          _buildUnassignedCard(),
                        ],
                      ],
                    ),
                  ),
                ),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('⚠️', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              _error ?? '加载失败',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: kTextSecondary),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _loadPreview, child: const Text('重试')),
        ],
      ),
    );
  }

  // ========== 概览卡片 ==========
  Widget _buildSummaryCard() {
    final groupCount = (_preview?['groupCount'] as num?)?.toInt() ?? _groups.length;
    final totalItems = (_preview?['totalItems'] as num?)?.toInt() ?? 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _preview?['requestNo']?.toString() ?? '申请 #${widget.id}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _buildSummaryItem('共 $totalItems 条明细'),
              _buildSummaryItem('生成 $groupCount 张订单', highlight: groupCount > 0),
              _buildSummaryItem('待分配 $_pendingCount 条', highlight: _pendingCount > 0, warn: _pendingCount > 0),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '系统按物料-供应商映射自动分组；分组明细可改配，待分配明细需人工指定供应商（自动记忆，下次自动分配）',
            style: TextStyle(fontSize: 11, color: kTextSecondary, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(String text, {bool highlight = false, bool warn = false}) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: warn
              ? kWarningColor.withOpacity(0.12)
              : highlight
                  ? kSuccessColor.withOpacity(0.1)
                  : const Color(0x0F007AFF),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: warn
                ? kWarningColor
                : highlight
                    ? kSuccessColor
                    : Color(0xFF1C1C1E),
          ),
        ),
      ),
    );
  }

  // ========== 分组卡片（每个供应商一张） ==========
  Widget _buildGroupCard(Map<String, dynamic> group) {
    final supplierName = group['supplierName']?.toString() ?? '供应商';
    final gid = (group['supplierId'] as num?)?.toInt() ?? 0;
    final leadTime = (group['leadTime'] as num?)?.toInt() ?? 0;
    // 已改配的明细从原组移出（进入待分配区展示）
    final items = ((group['items'] as List<dynamic>?) ?? [])
        .map((e) => e as Map<String, dynamic>)
        .where((it) {
          final itemId = (it['itemId'] as num?)?.toInt() ?? 0;
          return (_assign[itemId] ?? 0) == 0 || _assign[itemId] == gid;
        })
        .toList();
    final itemCount = items.length;
    final totalAmount = _fmtAmount(group['totalAmount']);

    return Container(
      width: double.infinity,
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 组头：供应商 + 金额
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF007AFF), Color(0xFF00C7BE)]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Text(
                      supplierName.isNotEmpty ? supplierName.substring(0, 1) : '?',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        supplierName,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '$itemCount 项物料 · 交期 ${leadTime > 0 ? '$leadTime 天' : '默认'}',
                        style: const TextStyle(fontSize: 12, color: kTextSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '¥$totalAmount',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kWarningColor),
                ),
                const SizedBox(width: 8),
                // 批量改配模式开关
                GestureDetector(
                  onTap: () => setState(() {
                    if (_batchGroupId == gid) {
                      _batchGroupId = null;
                    } else {
                      _batchGroupId = gid;
                      _selected.clear();
                      _batchSupplierId = null;
                    }
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: _batchGroupId == gid ? kSuccessColor.withOpacity(0.12) : kInfoColor.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _batchGroupId == gid ? Icons.done : Icons.checklist,
                          size: 13,
                          color: _batchGroupId == gid ? kSuccessColor : kInfoColor,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          _batchGroupId == gid ? '完成' : '批量改配',
                          style: TextStyle(
                            fontSize: 11,
                            color: _batchGroupId == gid ? kSuccessColor : kInfoColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 0.5, color: Color(0x0A000000)),
          // 物料明细
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 0.5, color: Color(0x05000000)),
            _buildGroupItem(items[i], groupSupplierId: gid, batchMode: _batchGroupId == gid),
          ],
          // 批量改配工具栏
          if (_batchGroupId == gid) ...[   
            const Divider(height: 0.5, color: Color(0x0A000000)),
            _buildGroupBatchBar(group),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupItem(Map<String, dynamic> item, {required int groupSupplierId, bool batchMode = false}) {
    final itemId = (item['itemId'] as num?)?.toInt() ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          // 批量模式：勾选
          if (batchMode) ...[   
            SizedBox(
              width: 34,
              child: IconButton(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _selected.contains(itemId) ? Icons.check_box : Icons.check_box_outline_blank,
                  size: 22,
                  color: _selected.contains(itemId) ? kInfoColor : kTextTertiary,
                ),
                onPressed: () {
                  setState(() {
                    if (_selected.contains(itemId)) {
                      _selected.remove(itemId);
                    } else {
                      _selected.add(itemId);
                    }
                  });
                },
              ),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['materialName']?.toString() ?? '-',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if ((item['specification']?.toString() ?? '').isNotEmpty)
                  Text(
                    item['specification'].toString(),
                    style: const TextStyle(fontSize: 11, color: kTextSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${item['requiredQuantity'] ?? '-'} ${item['unit'] ?? ''}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 76,
            child: Text(
              '¥${_fmtAmount(item['amount'])}',
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12, color: kTextSecondary),
            ),
          ),
          const SizedBox(width: 6),
          // 改配：人工改选其他供应商
          GestureDetector(
            onTap: () => _assignSupplier(itemId, defaultSupplierId: groupSupplierId),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: kInfoColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.swap_horiz, size: 13, color: kInfoColor),
                  SizedBox(width: 2),
                  Text('改配', style: TextStyle(fontSize: 11, color: kInfoColor)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ========== 待分配明细卡片（含未分配 + 分组改配，人工指定供应商） ==========
  Widget _buildUnassignedCard() {
    final rows = [..._unassigned, ..._reassigned];
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: kWarningColor.withOpacity(0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kWarningColor.withOpacity(0.3), width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('⚠️', style: TextStyle(fontSize: 15)),
                    const SizedBox(width: 6),
                    Text(
                      '待分配明细（${rows.length} 条）',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kWarningColor),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  '无供应商配置的物料与已改配明细在此人工指定供应商（分配过的组合将自动记忆，下次自动分配）',
                  style: TextStyle(fontSize: 11, color: kTextSecondary, height: 1.5),
                ),
              ],
            ),
          ),
          const Divider(height: 0.5, color: Color(0x0A000000)),
          // 批量工具栏
          _buildBatchBar(),
          const Divider(height: 0.5, color: Color(0x0A000000)),
          // 明细行
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 0.5, color: Color(0x05000000)),
            _buildUnassignedRow(rows[i]),
          ],
        ],
      ),
    );
  }

  // 批量工具栏：批量供应商 + 应用到勾选 / 应用到全部
  Widget _buildBatchBar() {
    final batchName = _batchSupplierId == null ? '' : _supplierName(_batchSupplierId!);
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () async {
                final sid = await _pickSupplier();
                if (sid != null && mounted) setState(() => _batchSupplierId = sid);
              },
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 0.5),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        batchName.isEmpty ? '批量指定供应商' : batchName,
                        style: TextStyle(
                          fontSize: 12,
                          color: batchName.isEmpty ? kTextSecondary : Color(0xFF1C1C1E),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, size: 18, color: kTextSecondary),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _batchButton(
            '应用到勾选${_selected.isNotEmpty ? '(${_selected.length})' : ''}',
            onTap: _applyToSelected,
            enabled: _batchSupplierId != null && _selected.isNotEmpty,
          ),
          const SizedBox(width: 8),
          _batchButton(
            '全部(${_unassigned.length})',
            onTap: _applyToAll,
            enabled: _batchSupplierId != null,
          ),
        ],
      ),
    );
  }

  Widget _batchButton(String text, {required VoidCallback onTap, required bool enabled}) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? const Color(0x1A007AFF) : const Color(0x0A000000),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: enabled ? kInfoColor : kTextTertiary,
          ),
        ),
      ),
    );
  }

  /// 分组内批量改配工具栏：选供应商 → 应用到勾选 / 全部
  Widget _buildGroupBatchBar(Map<String, dynamic> group) {
    final gid = (group['supplierId'] as num?)?.toInt() ?? 0;
    final rows = ((group['items'] as List<dynamic>?) ?? [])
        .map((e) => e as Map<String, dynamic>)
        .where((it) {
          final itemId = (it['itemId'] as num?)?.toInt() ?? 0;
          return (_assign[itemId] ?? 0) == 0 || _assign[itemId] == gid;
        })
        .toList();
    final batchName = _batchSupplierId == null ? '' : _supplierName(_batchSupplierId!);
    final selectedInGroup =
        _selected.where((id) => rows.any((it) => (it['itemId'] as num?)?.toInt() == id)).toList();

    void finish() {
      _selected.clear();
      _batchSupplierId = null;
      _batchGroupId = null;
    }

    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () async {
                    final sid = await _pickSupplier();
                    if (sid != null && mounted) setState(() => _batchSupplierId = sid);
                  },
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white, width: 0.5),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            batchName.isEmpty ? '批量改配到' : batchName,
                            style: TextStyle(
                              fontSize: 12,
                              color: batchName.isEmpty ? kTextSecondary : Color(0xFF1C1C1E),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down, size: 18, color: kTextSecondary),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _batchButton(
                '应用到勾选${selectedInGroup.isNotEmpty ? '(${selectedInGroup.length})' : ''}',
                onTap: () {
                  if (_batchSupplierId == null || selectedInGroup.isEmpty) return;
                  setState(() {
                    for (final id in selectedInGroup) {
                      _assign[id] = _batchSupplierId!;
                    }
                    finish();
                  });
                },
                enabled: _batchSupplierId != null && selectedInGroup.isNotEmpty,
              ),
              const SizedBox(width: 8),
              _batchButton(
                '全部(${rows.length})',
                onTap: () {
                  if (_batchSupplierId == null || rows.isEmpty) return;
                  setState(() {
                    for (final it in rows) {
                      final itemId = (it['itemId'] as num?)?.toInt() ?? 0;
                      if (itemId > 0) _assign[itemId] = _batchSupplierId!;
                    }
                    finish();
                  });
                },
                enabled: _batchSupplierId != null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '勾选组内明细可批量改配到同一供应商，改配后自动进入待分配区',
            style: TextStyle(fontSize: 11, color: kTextSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildUnassignedRow(Map<String, dynamic> item) {
    final itemId = (item['itemId'] as num?)?.toInt() ?? 0;
    final sid = _assign[itemId] ?? 0;
    final assigned = sid > 0;
    final sname = assigned ? _supplierName(sid) : '';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          // 勾选（批量操作）
          SizedBox(
            width: 34,
            child: IconButton(
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              icon: Icon(
                _selected.contains(itemId) ? Icons.check_box : Icons.check_box_outline_blank,
                size: 22,
                color: _selected.contains(itemId) ? kInfoColor : kTextTertiary,
              ),
              onPressed: () {
                setState(() {
                  if (_selected.contains(itemId)) {
                    _selected.remove(itemId);
                  } else {
                    _selected.add(itemId);
                  }
                });
              },
            ),
          ),
          // 物料信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['materialName']?.toString() ?? '-',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${item['specification']?.toString() ?? ''}  ${item['requiredQuantity'] ?? '-'} ${item['unit'] ?? ''}'.trim(),
                  style: const TextStyle(fontSize: 11, color: kTextSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // 指定供应商
          GestureDetector(
            onTap: () => _assignSupplier(itemId, defaultSupplierId: _defaultSupplierOf(itemId)),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 140),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: assigned ? kSuccessColor.withOpacity(0.12) : const Color(0x0F007AFF),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: assigned ? kSuccessColor.withOpacity(0.4) : kInfoColor.withOpacity(0.25),
                  width: 0.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      assigned ? sname : '选择供应商',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: assigned ? FontWeight.w600 : FontWeight.w400,
                        color: assigned ? kSuccessColor : kInfoColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (assigned) ...[
                    const SizedBox(width: 3),
                    const Icon(Icons.check_circle, size: 13, color: kSuccessColor),
                  ],
                ],
              ),
            ),
          ),
          // 改配条目：还原到原分组
          if (_defaultSupplierOf(itemId) != null && _assign[itemId] != _defaultSupplierOf(itemId))
            IconButton(
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.undo, size: 18, color: kTextTertiary),
              tooltip: '还原到原分组',
              onPressed: () => setState(() => _assign.remove(itemId)),
            ),
        ],
      ),
    );
  }

  // ========== 底部操作按钮 ==========
  Widget? _buildBottomBar() {
    if (_loading || _error != null || _preview == null) return null;
    final hasGroups = _groups.isNotEmpty;
    // 有人工指定（未分配指定 或 分组改配）→ 走人工按最终归属生成订单
    final hasManual = _assign.isNotEmpty;
    final canAuto = hasGroups && !hasManual;

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.92),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, -4)),
          ],
        ),
        child: Row(
          children: [
            if (canAuto) ...[
              Expanded(
                child: _primaryButton(
                  text: _splitting ? '拆单中…' : '一键拆单下发',
                  hint: '按首选供应商生成订单',
                  gradient: const [Color(0xFF007AFF), Color(0xFF00C7BE)],
                  onTap: _splitting ? null : _autoSplit,
                ),
              ),
            ],
            if (hasManual) ...[
              Expanded(
                child: _primaryButton(
                  text: _splitting ? '拆单中…' : '生成订单下发',
                  hint: hasGroups ? '按最终归属（含改配）' : '按人工指定供应商',
                  gradient: const [Color(0xFFFF9500), Color(0xFFFF6B00)],
                  onTap: _splitting ? null : _manualSplit,
                ),
              ),
            ],
            if (!canAuto && !hasManual && _unassignedCount > 0)
              Expanded(
                child: _primaryButton(
                  text: '生成订单下发',
                  hint: '请先为明细选择供应商',
                  gradient: const [Color(0xFFFF9500), Color(0xFFFF6B00)],
                  onTap: _splitting ? null : _manualSplit,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _primaryButton({
    required String text,
    required String hint,
    required List<Color> gradient,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: gradient),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: gradient.last.withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 4)),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              text,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white),
            ),
            const SizedBox(height: 1),
            Text(
              hint,
              style: const TextStyle(fontSize: 10, color: Colors.white70),
            ),
          ],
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
        BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
      ],
    );
  }

  // ========== 拆单成功弹窗 ==========

  /// 拆单执行前二次确认弹窗（“再想想”可取消，避免误触下发）
  Future<bool> _confirmSplit(String title, String desc) async {
    if (!mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.info_outline, color: kWarningColor, size: 26),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ],
        ),
        content: Text(desc, style: const TextStyle(fontSize: 13, height: 1.5, color: Color(0xFF1C1C1E))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('再想想', style: TextStyle(color: kTextSecondary)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kInfoColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认下发'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  /// 拆单结果底部弹层。
  ///
  /// 订单号条数由拆单结果决定（动态行），居中 AlertDialog 兜不住会直接溢出；
  /// 改为底部弹层 + 列表可滚。保持原来「必须选一个去向」的语义，禁用遮罩与下滑关闭。
  void _showResultSheet() {
    final result = _result;
    if (result == null || !mounted) return;
    final orders = ((result['orders'] as List<dynamic>?) ?? [])
        .map((e) => e.toString())
        .toList();
    final count = (result['orderCount'] as num?)?.toInt() ?? orders.length;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.75,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 拖拽条（已禁用下滑手势，仅作与统一弹层一致的视觉提示）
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
                    const Icon(Icons.check_circle, color: kSuccessColor, size: 22),
                    const SizedBox(width: 8),
                    const Text(
                      '拆单成功',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1C1C1E)),
                    ),
                    const Spacer(),
                    Text('$count 张',
                        style: const TextStyle(
                            fontSize: 13, color: kTextSecondary)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '已生成 $count 张采购订单，状态「已审核」，供应商端立即可见接单。',
                  style: const TextStyle(
                      fontSize: 13, height: 1.5, color: Color(0xFF1C1C1E)),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final no in orders)
                          Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0x0F007AFF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              no,
                              style: const TextStyle(
                                  fontSize: 12,
                                  color: kInfoColor,
                                  fontWeight: FontWeight.w500),
                            ),
                          ),
                        const SizedBox(height: 4),
                        const Text('供应商确认后订单进入执行中，全程无需采购人工干预。',
                            style: TextStyle(
                                fontSize: 11, color: kTextSecondary)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: kTextSecondary,
                          backgroundColor: const Color(0x0A000000),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _closeResult();
                        },
                        child: const Text('返回申请',
                            style: TextStyle(fontSize: 15)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: kInfoColor,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          context.go('/orders');
                        },
                        child: const Text('查看采购订单',
                            style: TextStyle(fontSize: 15)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
