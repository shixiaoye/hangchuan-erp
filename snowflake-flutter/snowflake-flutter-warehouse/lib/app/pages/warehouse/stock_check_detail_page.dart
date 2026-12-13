import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';

/// 盘点详情页 — 状态机操作（0待盘点→1盘点中→2待审核→3已完成 / 9已取消）
class StockCheckDetailPage extends StatefulWidget {
  final int id;
  const StockCheckDetailPage({super.key, required this.id});

  @override
  State<StockCheckDetailPage> createState() => _StockCheckDetailPageState();
}

class _StockCheckDetailPageState extends State<StockCheckDetailPage> {
  Map<String, dynamic>? _check;
  List<dynamic> _details = [];
  List<dynamic> _logs = [];
  bool _loading = true;
  bool _submitting = false;

  // 实盘数量编辑
  final Map<int, TextEditingController> _qtyCtrls = {};

  // 操作弹窗
  bool _showLog = false;
  final TextEditingController _remarkCtrl = TextEditingController();
  final TextEditingController _reasonCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _remarkCtrl.dispose();
    _reasonCtrl.dispose();
    for (final c in _qtyCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await WarehouseApi.getCheck(widget.id);
    if (res.isSuccess && res.data != null) {
      setState(() {
        _check = res.data!;
        _details = (res.data!['detailList'] as List<dynamic>?) ?? [];
        _logs = (res.data!['logList'] as List<dynamic>?) ?? [];
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
      _toast(res.msg ?? '加载失败');
    }
  }

  String get _status => _check?['status']?.toString() ?? '';

  // ==================== 操作 ====================

  Future<void> _startCheck() async {
    setState(() => _submitting = true);
    final res = await WarehouseApi.startCheck(
      widget.id,
      checkerName: _check?['checkerName']?.toString() ?? '',
    );
    setState(() => _submitting = false);
    if (res.isSuccess) {
      _toast('已开始盘点');
      _load();
    } else {
      _toast(res.msg ?? '操作失败');
    }
  }

  Future<void> _completeCheck() async {
    // 校验实盘数量
    final detailList = <Map<String, dynamic>>[];
    for (final d in _details) {
      final id = (d['id'] as num?)?.toInt() ?? 0;
      final ctrl = _qtyCtrls[id];
      final text = ctrl?.text ?? '';
      final qty =
          double.tryParse(text) ?? (d['actualQty'] as num?)?.toDouble() ?? 0;
      if (qty < 0) {
        _toast('实盘数量不能为负数');
        return;
      }
      detailList.add({'id': id, 'actualQty': qty});
    }
    setState(() => _submitting = true);
    final res = await WarehouseApi.completeCheck(
      id: widget.id,
      detailList: detailList,
    );
    setState(() => _submitting = false);
    if (res.isSuccess) {
      _toast('已完成盘点，待审核');
      _load();
    } else {
      _toast(res.msg ?? '操作失败');
    }
  }

  /// 审核提交：返回 true 让底部弹层自己关掉，false 则留在弹层里重试
  Future<bool> _review() async {
    final res = await WarehouseApi.reviewCheck(
      widget.id,
      remark: _remarkCtrl.text.trim(),
      reviewer: _check?['checkerName']?.toString() ?? '',
    );
    if (res.isSuccess) {
      _toast('审核通过，库存已按差异调整');
      _remarkCtrl.clear();
      _load();
      return true;
    }
    _toast(res.msg ?? '操作失败');
    return false;
  }

  Future<bool> _cancel() async {
    final res = await WarehouseApi.cancelCheck(
      widget.id,
      reason: _reasonCtrl.text.trim(),
      operator: _check?['checkerName']?.toString() ?? '',
    );
    if (res.isSuccess) {
      _toast('已取消盘点');
      _reasonCtrl.clear();
      _load();
      return true;
    }
    _toast(res.msg ?? '操作失败');
    return false;
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg, type: AppToastType.success);
  }

  // ==================== UI 辅助 ====================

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

  String _checkTypeText(String? t) {
    switch (t) {
      case '1':
        return '抽盘';
      case '2':
        return '循环盘点';
      default:
        return '全盘';
    }
  }

  String _diffTypeText(String? t) {
    switch (t) {
      case '1':
        return '盘盈';
      case '2':
        return '盘亏';
      default:
        return '无差异';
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

  /// 年月日时分（兼容 RFC3339，过滤 Go 零值 0001-01-01）
  String _dateTimeText(dynamic v) {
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

  bool get _isChecking => _status == '1';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                const NavBar(title: '盘点详情'),
                Expanded(
                  child: _loading
                      ? const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : _check == null
                      ? _buildError()
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                            children: [
                              _buildInfoCard(),
                              const SizedBox(height: 12),
                              _buildSummaryCard(),
                              const SizedBox(height: 12),
                              _buildDetailTitle(),
                              ...List.generate(
                                _details.length,
                                (i) => _buildDetailItem(
                                  _details[i] as Map<String, dynamic>,
                                ),
                              ),
                              const SizedBox(height: 12),
                              _buildLogEntry(),
                            ],
                          ),
                        ),
                ),
              ],
            ),

            // 底部操作栏
            if (!_loading && _check != null) _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('📋', style: TextStyle(fontSize: 56)),
          const SizedBox(height: 12),
          const Text(
            '盘点单不存在',
            style: TextStyle(fontSize: 16, color: kTextSecondary),
          ),
          const SizedBox(height: 16),
          TextButton(onPressed: () => context.pop(), child: const Text('返回')),
        ],
      ),
    );
  }

  // ---- 基本信息卡片 ----
  Widget _buildInfoCard() {
    final check = _check!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  check['checkNo'] ?? '-',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: kTextPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _statusColor(_status).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _statusText(_status),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _statusColor(_status),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _infoRow('🏢', '盘点仓库', check['warehouseName'] ?? '-'),
          _infoRow(
            '📋',
            '盘点类型',
            _checkTypeText(check['checkType']?.toString()),
          ),
          _infoRow('👤', '盘点人', (check['checkerName'] ?? '-').toString()),
          _infoRow('🗓️', '盘点日期', _dateText(check['checkDate'])),
          if (check['reviewRemark'] != null &&
              check['reviewRemark'].toString().isNotEmpty)
            _infoRow('📝', '审核备注', check['reviewRemark'].toString()),
          if (check['remark'] != null && check['remark'].toString().isNotEmpty)
            _infoRow('📝', '备注', check['remark'].toString()),
        ],
      ),
    );
  }

  Widget _infoRow(String icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(icon, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 6),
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

  // ---- 统计卡片 ----
  Widget _buildSummaryCard() {
    final check = _check!;
    final profit = check['profitItems'] ?? 0;
    final loss = check['lossItems'] ?? 0;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          _sumItem('📦', '${check['materialTypes'] ?? 0}', '物料种类'),
          Container(
            width: 0.5,
            height: 30,
            color: Colors.black.withOpacity(0.08),
          ),
          _sumItem('📈', '$profit', '盘盈'),
          Container(
            width: 0.5,
            height: 30,
            color: Colors.black.withOpacity(0.08),
          ),
          _sumItem('📉', '$loss', '盘亏'),
          Container(
            width: 0.5,
            height: 30,
            color: Colors.black.withOpacity(0.08),
          ),
          _sumItem('⚠️', '${check['diffQty'] ?? 0}', '差异项'),
        ],
      ),
    );
  }

  Widget _sumItem(String icon, String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text(
            '$icon $value',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: kTextPrimary,
            ),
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

  // ---- 明细标题 ----
  Widget _buildDetailTitle() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          const Text('📦', style: TextStyle(fontSize: 15)),
          const SizedBox(width: 6),
          const Text(
            '盘点明细',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: kTextPrimary,
            ),
          ),
          const Spacer(),
          Text(
            '${_details.length} 项',
            style: const TextStyle(fontSize: 12, color: kTextSecondary),
          ),
          if (_isChecking)
            TextButton(
              onPressed: () {
                // 快速填入账面数量
                for (final d in _details) {
                  final id = (d['id'] as num?)?.toInt() ?? 0;
                  _qtyCtrls[id]?.text =
                      (d['bookQty'] as num?)?.toString() ?? '0';
                }
                setState(() {});
              },
              child: const Text('按账面填写', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }

  // ---- 明细项 ----
  Widget _buildDetailItem(Map<String, dynamic> d) {
    final id = (d['id'] as num?)?.toInt() ?? 0;
    final bookQty = (d['bookQty'] as num?)?.toDouble() ?? 0;
    final diffQty = (d['diffQty'] as num?)?.toDouble() ?? 0;
    final diffType = d['diffType']?.toString();
    final hasDiff = diffQty != 0;

    _qtyCtrls[id] ??= TextEditingController(
      text: (d['actualQty'] as num?)?.toString() ?? '',
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hasDiff
              ? kErrorColor.withOpacity(0.25)
              : Colors.white.withOpacity(0.8),
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  d['materialName'] ?? '-',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
              ),
              if (hasDiff)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: (diffType == '1' ? kSuccessColor : kErrorColor)
                        .withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _diffTypeText(diffType),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: diffType == '1' ? kSuccessColor : kErrorColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  '编号：${d['materialNo'] ?? '-'}',
                  style: const TextStyle(fontSize: 12, color: kInfoColor),
                ),
              ),
              if (d['spec'] != null && d['spec'].toString().isNotEmpty)
                Text(
                  '规格：${d['spec']}',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // 账面数量
              Expanded(
                child: _qtyBox('账面', bookQty.toString(), kTextSecondary),
              ),
              const SizedBox(width: 8),
              // 实盘数量（盘点中可编辑，白底+白边框+淡阴影，与入库记录一致）
              Expanded(
                child: _isChecking
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.06),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: TextField(
                          controller: _qtyCtrls[id],
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          // 文本选择工具条强制中文
                          contextMenuBuilder: buildZhContextMenu,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: kTextPrimary,
                          ),
                          decoration: InputDecoration(
                            labelText: '实盘',
                            labelStyle: const TextStyle(
                              fontSize: 11,
                              color: kTextSecondary,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Colors.white,
                                width: 1,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Colors.white,
                                width: 1,
                              ),
                            ),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                            ),
                          ),
                        ),
                      )
                    : _qtyBox(
                        '实盘',
                        (d['actualQty'] as num?)?.toString() ?? '0',
                        kTextPrimary,
                      ),
              ),
              if (!_isChecking) ...[
                const SizedBox(width: 8),
                // 差异
                Expanded(
                  child: _qtyBox(
                    '差异',
                    diffQty.toString(),
                    diffType == '1' ? kSuccessColor : kErrorColor,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _qtyBox(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7FA),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10, color: kTextSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ---- 操作日志：直接展开在本页，不再套浮层 ----
  // 日志条数由数据决定，原来 480 高的居中弹窗一多就要在弹窗里再滚一层；
  // 本页本身就是整屏详情页，内联展开即可，不必再加一层容器。
  Widget _buildLogEntry() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          GestureDetector(
            onTap: () => setState(() => _showLog = !_showLog),
            child: Row(
              children: [
                const Text('🕐', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                const Text(
                  '操作日志',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  _showLog ? '收起 ▲' : '展开 ${_logs.length} 条 ▼',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
          if (_showLog) ...[
            const Divider(height: 24),
            if (_logs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '暂无操作日志',
                  style: TextStyle(fontSize: 13, color: kTextSecondary),
                ),
              )
            else
              ..._logs.map((l) => _buildLogRow(l as Map<String, dynamic>)),
          ],
        ],
      ),
    );
  }

  Widget _buildLogRow(Map<String, dynamic> log) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: kInfoColor.withOpacity(0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: Text('📌', style: TextStyle(fontSize: 14)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  log['operateContent']?.toString() ??
                      log['operateType']?.toString() ??
                      '-',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${log['operatorName'] ?? '-'} · ${_dateTimeText(log['operateTime'])}',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- 审核/取消：只有 1 个输入项，走底部弹层 ----

  void _showReviewSheet() {
    _remarkCtrl.clear();
    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: '✅ 审核通过',
        hint: '审核通过后，系统将按差异数量自动调整库存',
        children: [AppSheetInput(controller: _remarkCtrl, hint: '审核备注（可选）')],
        confirmText: '确认通过',
        confirmColor: kSuccessColor,
        onConfirm: _review,
        dismissible: false,
      ),
    );
  }

  void _showCancelSheet() {
    _reasonCtrl.clear();
    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: '❌ 取消盘点',
        hint: '取消后该盘点单不可恢复',
        children: [AppSheetInput(controller: _reasonCtrl, hint: '取消原因（可选）')],
        confirmText: '确认取消',
        confirmColor: kErrorColor,
        onConfirm: _cancel,
        dismissible: false,
      ),
    );
  }

  // ---- 底部操作栏（按状态机） ----
  Widget _buildBottomBar() {
    if (_status == '3' || _status == '9') return const SizedBox.shrink();

    final List<Widget> actions = [];

    if (_status == '0') {
      actions.add(
        _bottomBtn('▶️ 开始盘点', kInfoColor, _submitting ? null : _startCheck),
      );
    } else if (_status == '1') {
      actions.add(
        _bottomBtn(
          '✅ 完成盘点',
          kSuccessColor,
          _submitting ? null : _completeCheck,
        ),
      );
    } else if (_status == '2') {
      actions.add(
        Expanded(
          child: _bottomBtn(
            '❌ 取消',
            kTextSecondary,
            _submitting ? null : _showCancelSheet,
          ),
        ),
      );
      const SizedBox(width: 12);
      actions.add(
        Expanded(
          child: _bottomBtn(
            '✅ 审核通过',
            kSuccessColor,
            _submitting ? null : _showReviewSheet,
          ),
        ),
      );
    }

    return Positioned(
      left: 16,
      right: 16,
      bottom: 16,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(children: actions),
      ),
    );
  }

  Widget _bottomBtn(String text, Color color, VoidCallback? onTap) {
    return Expanded(
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          disabledBackgroundColor: color.withOpacity(0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
        child: Text(
          text,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
