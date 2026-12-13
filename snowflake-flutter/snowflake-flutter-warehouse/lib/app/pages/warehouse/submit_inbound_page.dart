import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';

/// 确认入库页 —— 原详情页内「确认入库」居中弹窗改为独立页面
///
/// 弹窗形态下的实测问题：26 行 × 5 个输入，弹窗限高 85%，软键盘弹起后可见区域只剩 3 行，
/// 且放不下提交前摘要，仓管员只能滚动着一行行盲填、盲提交。独立页面拿到整屏空间，
/// 并承载弹窗里做不下的三件事：
///   1) 底部常驻摘要（实收合计/差异/涉及行数/金额影响），提交前能自查
///   2) 只看有改动 + 全部重置：26 行里只改 3 行时不必逐行翻
///   3) 返回时脏数据二次确认：原来按返回键会把已录入的内容静默丢掉
///
/// status=4（处理差异）复用本页：差异行的实收在录入当时已入库，这里只确认关闭差异，
/// 故明细为只读、不初始化输入（与改造前的弹窗口径一致，避免把既有实收当改动重新提交）。
/// Go 状态机：2已审核 →(本页提交) 3已入库 / 有差异 → 4；4 →(本页确认完成) 3
class SubmitInboundPage extends StatefulWidget {
  final int id;
  const SubmitInboundPage({super.key, required this.id});

  @override
  State<SubmitInboundPage> createState() => _SubmitInboundPageState();
}

/// 底部摘要数据（每次输入变化重算）
class _Summary {
  final int rowCount;
  final double submitTotal;
  final double receiptTotal;
  final int changedRows; // 实收数量与送货数量不一致的行数
  final int reasonRows; // 填了不合格原因的行数
  final int weightRows; // 改过单重/总重的行数
  final double amountImpact; // 差异带来的金额影响（差异数量 × 单价）
  const _Summary({
    this.rowCount = 0,
    this.submitTotal = 0,
    this.receiptTotal = 0,
    this.changedRows = 0,
    this.reasonRows = 0,
    this.weightRows = 0,
    this.amountImpact = 0,
  });

  double get diffTotal => receiptTotal - submitTotal;

  /// 是否有人工改动（决定返回时是否需要二次确认）
  bool get hasRowEdits => changedRows > 0 || reasonRows > 0 || weightRows > 0;
}

class _SubmitInboundPageState extends State<SubmitInboundPage> {
  Map<String, dynamic>? _detail;
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _submitting = false;
  bool _onlyChanged = false;

  // 已决定离开（提交成功 / 用户确认放弃）时放行返回键，绕开脏数据拦截
  bool _allowPop = false;

  final Map<int, TextEditingController> _receiptCtrls = {};
  final Map<int, TextEditingController> _qualityCtrls = {};
  final Map<int, TextEditingController> _reasonCtrls = {};
  final Map<int, TextEditingController> _weightCtrls = {};
  final Map<int, TextEditingController> _totalWeightCtrls = {};
  final TextEditingController _keeperCtrl = TextEditingController();
  final TextEditingController _inspectorCtrl = TextEditingController();
  final TextEditingController _remarkCtrl = TextEditingController();

  // 合格数量是否被手工改过：未改过时跟随实收自动带出，
  // 避免出现「实收 8 / 合格 26」这种靠后端截断兜底的假数据
  final Set<int> _qualityTouched = {};
  bool _syncingQuality = false;

  // 总重同理跟随 单重×实收；这个集合还决定提交时发不发 totalWeight 覆盖
  // （自动带出的值不能发出去，详见 _syncTotalWeight）
  final Set<int> _totalWeightTouched = {};
  bool _syncingTotalWeight = false;

  // 重置等批量赋值期间屏蔽 touched 记录，否则程序性写 .text 会被当成用户手工改过
  bool _bulkUpdating = false;

  bool get _isDiff => _detail?['status']?.toString() == '4';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _disposeRowCtrls();
    _keeperCtrl.dispose();
    _inspectorCtrl.dispose();
    _remarkCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await WarehouseApi.getSubmit(widget.id);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      final rows = ((res.data!['detailList'] as List<dynamic>?) ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() {
        _detail = res.data!;
        _rows = rows;
        _loading = false;
      });
      _initRowCtrls();
    } else {
      setState(() {
        _loading = false;
        _detail = null;
      });
      _toast(res.msg ?? '加载失败');
    }
  }

  // ==================== 明细输入状态 ====================

  void _disposeRowCtrls() {
    for (final map in [
      _receiptCtrls,
      _qualityCtrls,
      _reasonCtrls,
      _weightCtrls,
      _totalWeightCtrls,
    ]) {
      for (final c in map.values) {
        c.dispose();
      }
      map.clear();
    }
    _qualityTouched.clear();
    _totalWeightTouched.clear();
  }

  /// 实收/合格默认=送货数量，重量默认带出理论值，原因留空（与改造前弹窗一致）
  void _initRowCtrls() {
    _disposeRowCtrls();
    for (final d in _rows) {
      final detailId = (d['id'] as num?)?.toInt() ?? 0;
      final submitQty = (d['submitQty'] as num?)?.toDouble() ?? 0;
      final unitWeight = (d['unitWeight'] as num?)?.toDouble() ?? 0;
      final totalWeight = (d['totalWeight'] as num?)?.toDouble() ?? 0;
      _receiptCtrls[detailId] = TextEditingController(text: _fmtQty(submitQty));
      _qualityCtrls[detailId] = TextEditingController(text: _fmtQty(submitQty));
      _reasonCtrls[detailId] = TextEditingController();
      _weightCtrls[detailId] = TextEditingController(
        text: unitWeight > 0 ? _fmtWeight(unitWeight) : '',
      );
      _totalWeightCtrls[detailId] = TextEditingController(
        text: totalWeight > 0 ? _fmtWeight(totalWeight) : '',
      );
      _bindListeners(detailId);
    }
  }

  void _bindListeners(int detailId) {
    _receiptCtrls[detailId]?.addListener(() {
      // 合格未被手工改过时跟随实收，保证「合格 ≤ 实收」始终成立
      if (!_qualityTouched.contains(detailId)) {
        final text = _receiptCtrls[detailId]?.text.trim() ?? '';
        if (_qualityCtrls[detailId]?.text != text) {
          _syncingQuality = true;
          _qualityCtrls[detailId]?.text = text;
          _syncingQuality = false;
        }
      }
      _syncTotalWeight(detailId);
      if (mounted) setState(() {});
    });
    _qualityCtrls[detailId]?.addListener(() {
      if (!_syncingQuality && !_bulkUpdating) _qualityTouched.add(detailId);
      if (mounted) setState(() {});
    });
    _reasonCtrls[detailId]?.addListener(() {
      if (mounted) setState(() {});
    });
    _weightCtrls[detailId]?.addListener(() {
      _syncTotalWeight(detailId);
      if (mounted) setState(() {});
    });
    _totalWeightCtrls[detailId]?.addListener(() {
      if (!_syncingTotalWeight && !_bulkUpdating) {
        _totalWeightTouched.add(detailId);
      }
      if (mounted) setState(() {});
    });
  }

  /// 总重跟随 单重×实收（后端写送货单明细 total_weight 用的就是这个口径），
  /// 用户手工改过总重后不再覆盖。
  /// 只改显示、不参与提交：后端写入库单明细用的是 单重×合格，把这个自动值当覆盖发过去
  /// 会连那个口径一起顶掉（有不合格品时入库重量会虚高），见 _submit 里的 totalWeight 条件。
  void _syncTotalWeight(int detailId) {
    if (_totalWeightTouched.contains(detailId)) return;
    final unit =
        double.tryParse(_weightCtrls[detailId]?.text.trim() ?? '') ?? 0;
    final receipt = double.tryParse(_receiptCtrls[detailId]?.text.trim() ?? '');
    if (unit <= 0 || receipt == null || receipt <= 0) return;
    final text = _fmtWeight(unit * receipt);
    if (_totalWeightCtrls[detailId]?.text != text) {
      _syncingTotalWeight = true;
      _totalWeightCtrls[detailId]?.text = text;
      _syncingTotalWeight = false;
    }
  }

  /// 全部重置回默认值（实收=送货、合格跟随、重量回理论值、原因清空）
  void _resetAll() {
    // 下面全是程序性赋值，不屏蔽掉的话会被各自 listener 记成"用户手工改过"，
    // 重置完的合格、总重就再也不跟随实收了（等于把重置功能废掉一半）
    _bulkUpdating = true;
    for (final d in _rows) {
      final detailId = (d['id'] as num?)?.toInt() ?? 0;
      final submitQty = (d['submitQty'] as num?)?.toDouble() ?? 0;
      final unitWeight = (d['unitWeight'] as num?)?.toDouble() ?? 0;
      final totalWeight = (d['totalWeight'] as num?)?.toDouble() ?? 0;
      _qualityTouched.remove(detailId);
      _totalWeightTouched.remove(detailId);
      _receiptCtrls[detailId]?.text = _fmtQty(submitQty);
      _qualityCtrls[detailId]?.text = _fmtQty(submitQty);
      _reasonCtrls[detailId]?.clear();
      _weightCtrls[detailId]?.text = unitWeight > 0
          ? _fmtWeight(unitWeight)
          : '';
      _totalWeightCtrls[detailId]?.text = totalWeight > 0
          ? _fmtWeight(totalWeight)
          : '';
    }
    _bulkUpdating = false;
    _keeperCtrl.clear();
    _inspectorCtrl.clear();
    _remarkCtrl.clear();
    setState(() {});
    _toast('已重置为默认全收');
  }

  // ==================== 摘要与校验 ====================

  _Summary _summary() {
    double submitTotal = 0, receiptTotal = 0, amountImpact = 0;
    int changedRows = 0, reasonRows = 0, weightRows = 0;
    for (final d in _rows) {
      final detailId = (d['id'] as num?)?.toInt() ?? 0;
      final submitQty = (d['submitQty'] as num?)?.toDouble() ?? 0;
      submitTotal += submitQty;
      if (_isDiff) {
        // 差异单只读：实收以单据既有值为准，不再计入人工改动
        receiptTotal += (d['receiptQty'] as num?)?.toDouble() ?? 0;
        continue;
      }
      final receipt = _parseQty(_receiptCtrls[detailId]?.text, submitQty);
      receiptTotal += receipt;
      final diff = receipt - submitQty;
      if (diff.abs() > 1e-9) {
        changedRows++;
        amountImpact += diff * ((d['unitPrice'] as num?)?.toDouble() ?? 0);
      }
      if ((_reasonCtrls[detailId]?.text.trim() ?? '').isNotEmpty) reasonRows++;
      if (_weightChanged(d)) weightRows++;
    }
    return _Summary(
      rowCount: _rows.length,
      submitTotal: submitTotal,
      receiptTotal: receiptTotal,
      changedRows: changedRows,
      reasonRows: reasonRows,
      weightRows: weightRows,
      amountImpact: amountImpact,
    );
  }

  bool get _hasEdits {
    if (_isDiff) {
      // 差异单没有明细录入，只看附加输入
      return _keeperCtrl.text.trim().isNotEmpty ||
          _remarkCtrl.text.trim().isNotEmpty;
    }
    return _summary().hasRowEdits ||
        _keeperCtrl.text.trim().isNotEmpty ||
        _inspectorCtrl.text.trim().isNotEmpty ||
        _remarkCtrl.text.trim().isNotEmpty;
  }

  /// 某行是否有人工改动（「只看有改动」筛选用）
  bool _rowChanged(Map<String, dynamic> d) {
    if (_isDiff) return true;
    final detailId = (d['id'] as num?)?.toInt() ?? 0;
    final submitQty = (d['submitQty'] as num?)?.toDouble() ?? 0;
    if ((_parseQty(_receiptCtrls[detailId]?.text, submitQty) - submitQty)
            .abs() >
        1e-9) {
      return true;
    }
    if ((_reasonCtrls[detailId]?.text.trim() ?? '').isNotEmpty) return true;
    return _weightChanged(d);
  }

  /// 重量是否被人工改过。总重只认手工输入：跟随实收自动带出的值不算改动，
  /// 判定条件与 _submit 里发不发 totalWeight 覆盖完全一致，避免
  /// 「摘要说有改动、提交时又什么都没带」这种对不上的情况
  bool _weightChanged(Map<String, dynamic> d) {
    final detailId = (d['id'] as num?)?.toInt() ?? 0;
    final origUnit = (d['unitWeight'] as num?)?.toDouble() ?? 0;
    final origTotal = (d['totalWeight'] as num?)?.toDouble() ?? 0;
    if ((_parseQty(_weightCtrls[detailId]?.text, origUnit) - origUnit).abs() >
        1e-9) {
      return true;
    }
    final curTotal = _parseQty(_totalWeightCtrls[detailId]?.text, origTotal);
    return _totalWeightTouched.contains(detailId) &&
        (curTotal - origTotal).abs() > 1e-9;
  }

  /// 提交前校验：返回错误提示，null 表示可提交（合格>实收 靠后端截断兜底，
  /// 但页面不能让用户带着错数据点提交）
  String? _validate(_Summary summary) {
    if (summary.rowCount == 0) return '该送货单没有明细，无法入库';
    if (_isDiff) return null;
    for (final d in _rows) {
      final detailId = (d['id'] as num?)?.toInt() ?? 0;
      final submitQty = (d['submitQty'] as num?)?.toDouble() ?? 0;
      final receipt = _parseQty(_receiptCtrls[detailId]?.text, submitQty);
      if (receipt < 0) {
        return '${d['materialName'] ?? '明细'}：实收数量不能为负数';
      }
      final qualifiedText = _qualityCtrls[detailId]?.text.trim() ?? '';
      final qualified = double.tryParse(qualifiedText);
      if (qualified != null && qualified - receipt > 1e-9) {
        return '${d['materialName'] ?? '明细'}：合格数量不能大于实收数量';
      }
    }
    return null;
  }

  // ==================== 提交与退出 ====================

  /// 与改造前弹窗完全一致的收集口径：只发送与默认值不同的项，
  /// 未修改的由后端按送货数量全收 / 理论单重推导
  Future<void> _submit() async {
    if (_submitting) return;
    final summary = _summary();
    final error = _validate(summary);
    if (error != null) {
      _toast(error);
      return;
    }
    final receiptQty = <int, double>{};
    final qualifiedQty = <int, double>{};
    final unqualifiedReasons = <int, String>{};
    final unitWeight = <int, double>{};
    final totalWeight = <int, double>{};
    if (!_isDiff) {
      for (final d in _rows) {
        final detailId = (d['id'] as num?)?.toInt() ?? 0;
        final submitQty = (d['submitQty'] as num?)?.toDouble() ?? 0;
        final qty = _parseQty(_receiptCtrls[detailId]?.text, submitQty);
        if ((qty - submitQty).abs() > 1e-9) receiptQty[detailId] = qty;
        final qq = double.tryParse(_qualityCtrls[detailId]?.text.trim() ?? '');
        if (qq != null && (qq - qty).abs() > 1e-9) qualifiedQty[detailId] = qq;
        final reason = _reasonCtrls[detailId]?.text.trim() ?? '';
        if (reason.isNotEmpty) unqualifiedReasons[detailId] = reason;
        final uw = double.tryParse(_weightCtrls[detailId]?.text.trim() ?? '');
        final origUw = (d['unitWeight'] as num?)?.toDouble() ?? 0;
        if (uw != null && uw > 0 && (uw - origUw).abs() > 1e-9) {
          unitWeight[detailId] = uw;
        }
        final tw = double.tryParse(
          _totalWeightCtrls[detailId]?.text.trim() ?? '',
        );
        final origTw = (d['totalWeight'] as num?)?.toDouble() ?? 0;
        // 必须带 touched 条件：跟随实收自动带出的总重虽然和单据既有值不同，
        // 但它只是显示值，发出去会顶掉后端 单重×合格 的入库口径
        if (_totalWeightTouched.contains(detailId) &&
            tw != null &&
            tw > 0 &&
            (tw - origTw).abs() > 1e-9) {
          totalWeight[detailId] = tw;
        }
      }
    }
    setState(() => _submitting = true);
    final res = await WarehouseApi.confirmSubmitInbound(
      widget.id,
      keeperName: _keeperCtrl.text.trim(),
      remark: _remarkCtrl.text.trim(),
      receiptQty: receiptQty.isEmpty ? null : receiptQty,
      qualifiedQty: qualifiedQty.isEmpty ? null : qualifiedQty,
      unqualifiedReasons: unqualifiedReasons.isEmpty
          ? null
          : unqualifiedReasons,
      unitWeight: unitWeight.isEmpty ? null : unitWeight,
      totalWeight: totalWeight.isEmpty ? null : totalWeight,
      qualityInspector: _inspectorCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (res.isSuccess) {
      _toast(res.msg ?? '已生成入库单，库存已更新');
      _exit(result: true);
    } else {
      _toast(res.msg ?? '操作失败');
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  /// 退出本页：canPop 由 _allowPop 控制，setState 后需等这一帧重建完成再 pop，
  /// 否则同一帧内直接 pop 会被仍为旧的 doNotPop 拦回来
  void _exit({Object? result}) {
    if (!mounted) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      GoRouter.of(context).pop(result);
    });
  }

  Future<void> _handleBack() async {
    if (_submitting) return;
    if (!_hasEdits) {
      _exit();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '确认离开？',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: Text(
          _isDiff ? '处理意见还没提交，离开后填写的内容将丢失。' : '已录入的实收/质检/重量修改还没提交，离开后这些内容会丢失。',
          style: const TextStyle(fontSize: 14, color: kTextSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('继续填写'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: kErrorColor),
            child: const Text('放弃修改'),
          ),
        ],
      ),
    );
    if (discard == true) _exit();
  }

  // ==================== 格式化 ====================

  double _parseQty(String? text, double fallback) {
    return double.tryParse((text ?? '').trim()) ?? fallback;
  }

  /// 数量展示：整数不带小数，其余最多保留 4 位并去掉末尾 0
  /// （直接 toString 会把浮点求和的尾差带出来，如 62762.899999999994）
  String _fmtQty(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-9) return v.round().toString();
    var s = v.toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
    return s == '-0' ? '0' : s;
  }

  String _fmtWeight(double v) {
    var s = v.toStringAsFixed(4);
    s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return s.isEmpty ? '0' : s;
  }

  String _fmtMoney(double v) => v.toStringAsFixed(2);

  // ==================== 页面 ====================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        bottomNavigationBar: _detail == null ? null : _buildBottomBar(),
        body: SafeArea(
          child: Column(
            children: [
              NavBar(title: _isDiff ? '处理差异' : '确认入库', onBack: _handleBack),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : _detail == null
                    ? _buildError()
                    : _buildContent(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('加载失败', style: TextStyle(color: kTextSecondary)),
          const SizedBox(height: 12),
          TextButton(onPressed: _load, child: const Text('重试')),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final summary = _summary();
    final visibleRows = _onlyChanged
        ? _rows.where(_rowChanged).toList()
        : _rows;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _buildHeadCard(summary),
        const SizedBox(height: 14),
        _buildToolbar(summary),
        const SizedBox(height: 10),
        if (visibleRows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Column(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 36,
                  color: kSuccessColor.withOpacity(0.5),
                ),
                const SizedBox(height: 10),
                const Text(
                  '没有改动过的明细行',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kTextSecondary, fontSize: 13),
                ),
              ],
            ),
          )
        else
          ...visibleRows.map(
            (d) => _isDiff ? _buildDiffRow(d) : _buildReceiptRow(d),
          ),
        const SizedBox(height: 12),
        _buildExtraInputs(),
      ],
    );
  }

  /// 顶部单据信息：单号/状态、供应商与仓库、三项关键数字
  Widget _buildHeadCard(_Summary summary) {
    final whName = (_detail?['whName'] as String?)?.isNotEmpty == true
        ? _detail!['whName'] as String
        : '未指定';
    final supplierName =
        (_detail?['supplierName'] as String?)?.isNotEmpty == true
            ? _detail!['supplierName'] as String
            : '-';
    final hasDiff = summary.diffTotal.abs() > 1e-9;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _detail?['submitNo']?.toString() ?? '-',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: kTextPrimary,
                  ),
                ),
              ),
              _tag(
                _isDiff ? '待确认差异' : '待入库',
                _isDiff ? kWarningColor : kInfoColor,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _iconText(Icons.business_outlined, supplierName),
          const SizedBox(height: 6),
          _iconText(Icons.warehouse_outlined, '收货仓库：$whName'),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F8FC),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _statBlock('物料项数', '${summary.rowCount}', '项'),
                _statDivider(),
                _statBlock('送货合计', _fmtQty(summary.submitTotal), ''),
                _statDivider(),
                _statBlock(
                  '实收合计',
                  _fmtQty(summary.receiptTotal),
                  '',
                  valueColor: hasDiff ? kWarningColor : kSuccessColor,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _isDiff
                ? '差异部分实收已入库，本页确认后关闭差异'
                : '实收默认等于送货数量，只需修改有出入的行',
            style: const TextStyle(fontSize: 12, color: kTextSecondary),
          ),
        ],
      ),
    );
  }

  Widget _tag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _iconText(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 14, color: kTextTertiary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, color: kTextSecondary),
          ),
        ),
      ],
    );
  }

  Widget _statBlock(
    String label,
    String value,
    String unit, {
    Color? valueColor,
  }) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: kTextSecondary),
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: valueColor ?? kTextPrimary,
                  ),
                ),
                if (unit.isNotEmpty)
                  TextSpan(
                    text: ' $unit',
                    style: const TextStyle(
                      fontSize: 11,
                      color: kTextSecondary,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _statDivider() => Container(
        width: 1,
        height: 28,
        color: kDividerColor,
      );

  Widget _buildToolbar(_Summary summary) {
    return Row(
      children: [
        const Text(
          '明细清单',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: kTextPrimary,
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: kPrimaryColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '${summary.rowCount}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: kPrimaryColor,
            ),
          ),
        ),
        const Spacer(),
        if (!_isDiff) ...[
          GestureDetector(
            onTap: () => setState(() => _onlyChanged = !_onlyChanged),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _onlyChanged
                    ? kPrimaryColor.withOpacity(0.1)
                    : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _onlyChanged
                      ? kPrimaryColor.withOpacity(0.5)
                      : kBorderColor.withOpacity(0.5),
                  width: 0.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.filter_alt_outlined,
                    size: 13,
                    color: _onlyChanged ? kPrimaryColor : kTextSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '有改动 ${summary.changedRows}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight:
                          _onlyChanged ? FontWeight.w600 : FontWeight.w400,
                      color: _onlyChanged ? kPrimaryColor : kTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          TextButton.icon(
            onPressed: _resetAll,
            style: TextButton.styleFrom(
              foregroundColor: kTextSecondary,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.refresh, size: 14),
            label: const Text('重置', style: TextStyle(fontSize: 11.5)),
          ),
        ],
      ],
    );
  }

  /// 入库员/质检员/备注（与改造前弹窗口径一致，放在明细之后）
  Widget _buildExtraInputs() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '其他信息',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: kTextPrimary,
            ),
          ),
          const SizedBox(height: 14),
          _labeledTextField(
            _isDiff ? '处理人' : '入库员',
            _keeperCtrl,
            hint: '可选',
          ),
          const SizedBox(height: 12),
          if (!_isDiff) ...[
            _labeledTextField(
              '质检员',
              _inspectorCtrl,
              hint: '可选，不填默认全部合格',
            ),
            const SizedBox(height: 12),
          ],
          _labeledTextField('备注', _remarkCtrl, hint: '可选'),
        ],
      ),
    );
  }

  /// 差异只读行（status=4：实收已在录入当时入库，这里不再让用户改）
  Widget _buildDiffRow(Map<String, dynamic> d) {
    final submitQty = (d['submitQty'] as num?)?.toDouble() ?? 0;
    final receiptQty = (d['receiptQty'] as num?)?.toDouble() ?? 0;
    final diffQty = (d['diffQty'] as num?)?.toDouble() ?? 0;
    final unit = (d['unit'] ?? '').toString();
    final materialNo = (d['materialNo'] ?? '-').toString();
    final spec = (d['spec'] ?? '').toString();
    final unitWeight = (d['unitWeight'] as num?)?.toDouble() ?? 0;
    final totalWeight = (d['totalWeight'] as num?)?.toDouble() ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kErrorColor.withOpacity(0.28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  d['materialName'] ?? '-',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
              ),
              _tag(
                '差异 ${diffQty > 0 ? '+' : ''}${_fmtQty(diffQty)}',
                kErrorColor,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$materialNo${spec.isNotEmpty ? ' · $spec' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: kTextSecondary),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F8FC),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _statBlock('送货', _fmtQty(submitQty), unit),
                _statDivider(),
                _statBlock(
                  '实收',
                  _fmtQty(receiptQty),
                  unit,
                  valueColor: kInfoColor,
                ),
                _statDivider(),
                _statBlock(
                  '差异',
                  '${diffQty > 0 ? '+' : ''}${_fmtQty(diffQty)}',
                  unit,
                  valueColor: kErrorColor,
                ),
              ],
            ),
          ),
          if (totalWeight > 0) ...[
            const SizedBox(height: 10),
            Text(
              '单重 ${_fmtWeight(unitWeight)} kg · 总重 ${_fmtWeight(totalWeight)} kg',
              style: const TextStyle(fontSize: 11.5, color: kTextSecondary),
            ),
          ],
        ],
      ),
    );
  }

  /// 单行录入：物料信息 + 送货基准 + 实收/合格/原因/重量
  Widget _buildReceiptRow(Map<String, dynamic> d) {
    final detailId = (d['id'] as num?)?.toInt() ?? 0;
    final submitQty = (d['submitQty'] as num?)?.toDouble() ?? 0;
    final receipt = _parseQty(_receiptCtrls[detailId]?.text, submitQty);
    final diff = receipt - submitQty;
    final hasDiff = diff.abs() > 1e-9;
    final unit = (d['unit'] ?? '').toString();
    final materialNo = (d['materialNo'] ?? '-').toString();
    final spec = (d['spec'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasDiff ? kWarningColor.withOpacity(0.45) : Colors.white,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            d['materialName'] ?? '-',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: kTextPrimary,
                            ),
                          ),
                        ),
                        if (hasDiff) ...[
                          const SizedBox(width: 6),
                          _tag('有差异', kWarningColor),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$materialNo${spec.isNotEmpty ? ' · $spec' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: kTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: kInfoColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '送货 ${_fmtQty(submitQty)}${unit.isEmpty ? '' : ' $unit'}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: kInfoColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _labeledNumInput(
                  '实收数量',
                  _receiptCtrls[detailId],
                  unit,
                  accent: kInfoColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _labeledNumInput(
                  '合格数量',
                  _qualityCtrls[detailId],
                  unit,
                  accent: kSuccessColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _labeledTextField(
            '不合格原因',
            _reasonCtrls[detailId],
            hint: '有不合格品时填写，可选',
          ),
          if (hasDiff) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color:
                    (diff < 0 ? kErrorColor : kWarningColor).withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 14,
                    color: diff < 0 ? kErrorColor : kWarningColor,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '差异 ${diff > 0 ? '+' : ''}${_fmtQty(diff)}'
                      '${unit.isEmpty ? '' : ' $unit'}'
                      ' · 入库金额影响 ${diff >= 0 ? '+' : '-'}¥${_fmtMoney((diff * ((d['unitPrice'] as num?)?.toDouble() ?? 0)).abs())}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: diff < 0 ? kErrorColor : kWarningColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _labeledNumInput(
                  '单重(kg)',
                  _weightCtrls[detailId],
                  '',
                  accent: kTextTertiary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _labeledNumInput(
                  '总重(kg)',
                  _totalWeightCtrls[detailId],
                  '',
                  accent: kTextTertiary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 底部常驻条：摘要 + 提交按钮（提交前自查就靠这一行）
  Widget _buildBottomBar() {
    final summary = _summary();
    final hasDiff = summary.diffTotal.abs() > 1e-9;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0x14000000), width: 0.5)),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _isDiff
                    ? '差异 ${summary.rowCount} 项已按实收入库'
                    : '实收 ${_fmtQty(summary.receiptTotal)} / 送货 ${_fmtQty(summary.submitTotal)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: kTextPrimary,
                ),
              ),
              if (!_isDiff)
                Text(
                  hasDiff
                      ? '差异 ${summary.diffTotal > 0 ? '+' : ''}${_fmtQty(summary.diffTotal)}（${summary.changedRows} 项）'
                      : '与送货一致，无差异',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: hasDiff ? kErrorColor : kSuccessColor,
                  ),
                ),
              if (!_isDiff && summary.amountImpact.abs() > 1e-9)
                Text(
                  '金额 ${summary.amountImpact > 0 ? '+' : '-'}¥${_fmtMoney(summary.amountImpact.abs())}',
                  style: TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              if (!_isDiff && hasDiff)
                const Text(
                  '· 提交后将标记为有差异',
                  style: TextStyle(fontSize: 11, color: kTextSecondary),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: _isDiff ? kWarningColor : kSuccessColor,
                disabledBackgroundColor:
                    (_isDiff ? kWarningColor : kSuccessColor).withOpacity(0.45),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(
                _submitting
                    ? '处理中...'
                    : (_isDiff
                          ? '确认完成'
                          : '确认入库（${summary.rowCount} 项）'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 输入控件 ====================

  /// 带标签的数字录入：小标题 + 右对齐数值 + 单位后缀
  ///
  /// 改造前是「占位符即标签」的方框，滚到中段后既看不出这一行填的是什么，
  /// 也分不清单位；把标签提到框外，长列表滚动时仍能对上号。
  Widget _labeledNumInput(
    String label,
    TextEditingController? ctrl,
    String unit, {
    Color accent = kTextTertiary,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: kTextSecondary),
        ),
        const SizedBox(height: 6),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: accent.withOpacity(0.25), width: 0.8),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: ctrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: false,
                    // 主题里给 InputDecorationTheme 统一加了白底+描边，
                    // 不逐个覆盖会在自绘的外框里再套一层圆角输入框
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: '0',
                    hintStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: Color(0xFFC7C7CC),
                    ),
                  ),
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: kTextSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// 带标签的文本录入（入库员/质检员/原因/备注）
  Widget _labeledTextField(
    String label,
    TextEditingController? ctrl, {
    String? hint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: kTextSecondary),
        ),
        const SizedBox(height: 6),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FC),
            borderRadius: BorderRadius.circular(10),
          ),
          child: TextField(
            controller: ctrl,
            contextMenuBuilder: buildZhContextMenu,
            style: const TextStyle(fontSize: 14, color: kTextPrimary),
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              // 同数字输入：抵扣主题的白底与描边，只保留外层容器
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              hintText: hint,
              hintStyle: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFFC7C7CC),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
