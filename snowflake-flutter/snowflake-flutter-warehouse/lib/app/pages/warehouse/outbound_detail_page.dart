import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';

/// 出库单详情页 — 由列表页卡片点击进入
///
/// 原为列表页内的手搓居中浮层（_buildDetailOverlay，明细/日志行数由数据决定），
/// 改为独立页面以获得：系统返回键/侧滑返回、键盘避让、整屏滚动空间。
/// Go 状态机：0待审核→1审核通过→2已出库 / 9已取消
class OutboundDetailPage extends StatefulWidget {
  final int id;
  const OutboundDetailPage({super.key, required this.id});

  @override
  State<OutboundDetailPage> createState() => _OutboundDetailPageState();
}

class _OutboundDetailPageState extends State<OutboundDetailPage> {
  Map<String, dynamic>? _detail;
  List<dynamic> _detailList = [];
  List<dynamic> _logList = [];
  bool _loading = true;
  bool _showLog = false;

  final TextEditingController _reviewerCtrl = TextEditingController();
  final TextEditingController _remarkCtrl = TextEditingController();
  final TextEditingController _personCtrl = TextEditingController();
  final TextEditingController _reasonCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reviewerCtrl.dispose();
    _remarkCtrl.dispose();
    _personCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await WarehouseApi.getOutbound(widget.id);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      setState(() {
        _detail = res.data!;
        _detailList = (res.data!['detailList'] as List<dynamic>?) ?? [];
        _logList = (res.data!['logList'] as List<dynamic>?) ?? [];
        _loading = false;
      });
    } else {
      setState(() {
        _detail = null;
        _detailList = [];
        _logList = [];
        _loading = false;
      });
      _toast(res.msg ?? '加载失败');
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  // ==================== 状态机操作 ====================

  /// 审核提交：返回 true 让底部弹层自己关掉，false 则留在弹层里重试
  Future<bool> _review({required bool pass}) async {
    final res = await WarehouseApi.reviewOutbound(
      widget.id,
      pass: pass,
      reviewer: _reviewerCtrl.text.trim(),
      remark: _remarkCtrl.text.trim(),
    );
    if (!mounted) return false;
    if (res.isSuccess) {
      _toast(pass ? '审核通过' : '已驳回');
      _remarkCtrl.clear();
      _reviewerCtrl.clear();
      _load();
      return true;
    }
    _toast(res.msg ?? '操作失败');
    return false;
  }

  Future<bool> _confirmOutbound() async {
    final res = await WarehouseApi.confirmOutbound(
      widget.id,
      outboundPerson: _personCtrl.text.trim(),
      remark: _remarkCtrl.text.trim(),
    );
    if (!mounted) return false;
    if (res.isSuccess) {
      _toast('已确认出库，库存已扣减');
      _personCtrl.clear();
      _remarkCtrl.clear();
      _load();
      return true;
    }
    _toast(res.msg ?? '操作失败');
    return false;
  }

  Future<bool> _cancelOrder() async {
    final res = await WarehouseApi.cancelOutbound(
      widget.id,
      reason: _reasonCtrl.text.trim(),
    );
    if (!mounted) return false;
    if (res.isSuccess) {
      _toast('已取消出库单');
      _reasonCtrl.clear();
      _load();
      return true;
    }
    _toast(res.msg ?? '操作失败');
    return false;
  }

  // ---- 审核/确认出库/取消：1~2 个输入项，走底部弹层 ----

  void _showReviewSheet() {
    _reviewerCtrl.clear();
    _remarkCtrl.clear();
    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: '✅ 审核出库单',
        hint: '通过后进入待出库状态，驳回将取消单据',
        children: [
          AppSheetInput(controller: _reviewerCtrl, hint: '审核人（可选）'),
          AppSheetInput(controller: _remarkCtrl, hint: '审核意见（可选）'),
        ],
        confirmText: '确认通过',
        confirmColor: kSuccessColor,
        onConfirm: () => _review(pass: true),
        secondaryText: '驳回',
        onSecondary: () => _review(pass: false),
        dismissible: false,
      ),
    );
  }

  void _showConfirmSheet() {
    _personCtrl.clear();
    _remarkCtrl.clear();
    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: '📤 确认出库',
        hint: '确认后将从仓库扣减库存',
        children: [
          AppSheetInput(controller: _personCtrl, hint: '出库人（可选）'),
          AppSheetInput(controller: _remarkCtrl, hint: '备注（可选）'),
        ],
        confirmText: '确认出库',
        onConfirm: _confirmOutbound,
        dismissible: false,
      ),
    );
  }

  void _showCancelSheet() {
    _reasonCtrl.clear();
    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: '❌ 取消出库单',
        hint: '取消后单据不可恢复',
        children: [AppSheetInput(controller: _reasonCtrl, hint: '取消原因（可选）')],
        confirmText: '确认取消',
        confirmColor: kErrorColor,
        onConfirm: _cancelOrder,
        dismissible: false,
      ),
    );
  }

  // ==================== UI ====================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      bottomNavigationBar: _detail == null ? null : _buildBottomBar(),
      body: SafeArea(
        child: Column(
          children: [
            NavBar(
              title: (_detail?['outboundNo'] as String?)?.isNotEmpty == true
                  ? _detail!['outboundNo']
                  : '出库单详情',
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : _detail == null
                  ? _buildError()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        children: [
                          _buildHeaderCard(),
                          _buildInfoCard(),
                          _buildDetailCard(),
                          _buildLogCard(),
                        ],
                      ),
                    ),
            ),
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
          const Text('📭', style: TextStyle(fontSize: 64)),
          const SizedBox(height: 12),
          const Text(
            '出库单不存在或已删除',
            style: TextStyle(fontSize: 14, color: kTextSecondary),
          ),
          const SizedBox(height: 16),
          TextButton(onPressed: () => context.pop(), child: const Text('返回')),
        ],
      ),
    );
  }

  /// 玻璃卡片容器（与列表页卡片同款视觉）
  Widget _card(List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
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
        children: children,
      ),
    );
  }

  Widget _cardTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: kTextPrimary,
        ),
      ),
    );
  }

  Widget _buildHeaderCard() {
    final status = _detail?['status']?.toString();
    final color = _statusColor(status);
    return _card([
      Row(
        children: [
          Expanded(
            child: Text(
              _detail?['outboundNo']?.toString() ?? '-',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: kTextPrimary,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _statusText(status),
              style: TextStyle(fontSize: 12, color: color),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _infoRow('仓库', _detail?['whName']?.toString() ?? '-'),
      _infoRow('类型', _typeText(_detail?['outboundType']?.toString())),
      _infoRow('申请日期', _dateText(_detail?['outboundDate'])),
    ]);
  }

  Widget _buildInfoCard() {
    final applicant = _detail?['applicantName']?.toString() ?? '';
    final reviewer = _detail?['reviewerName']?.toString() ?? '';
    final person = _detail?['outboundPersonName']?.toString() ?? '';
    final remark = _detail?['remark']?.toString() ?? '';
    return _card([
      _cardTitle('📋 单据信息'),
      if (applicant.isNotEmpty) _infoRow('申请人', applicant),
      if (reviewer.isNotEmpty) _infoRow('审核人', reviewer),
      if (person.isNotEmpty) _infoRow('出库人', person),
      if (remark.isNotEmpty) _infoRow('备注', remark),
    ]);
  }

  Widget _buildDetailCard() {
    return _card([
      _cardTitle('📦 明细（${_detailList.length} 项）'),
      ..._detailList.map((d) => _buildDetailRow(d as Map<String, dynamic>)),
    ]);
  }

  Widget _buildDetailRow(Map<String, dynamic> d) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7FA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d['materialName']?.toString() ?? '-',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
                Text(
                  '${d['materialNo'] ?? '-'}${d['spec'] != null && d['spec'].toString().isNotEmpty ? ' · ${d['spec']}' : ''}',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
          Text(
            '${d['requiredQty'] ?? 0}${d['unit'] ?? ''}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: kInfoColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogCard() {
    return _card([
      GestureDetector(
        onTap: () => setState(() => _showLog = !_showLog),
        child: Row(
          children: [
            _cardTitle('🕐 操作日志'),
            const Spacer(),
            Text(
              _showLog ? '收起 ▲' : '展开 ▼',
              style: const TextStyle(fontSize: 12, color: kInfoColor),
            ),
          ],
        ),
      ),
      if (_showLog) ...[
        if (_logList.isEmpty)
          const Text(
            '暂无日志',
            style: TextStyle(fontSize: 13, color: kTextSecondary),
          )
        else
          ..._logList.map((l) => _buildLogRow(l as Map<String, dynamic>)),
      ],
    ]);
  }

  Widget _buildLogRow(Map<String, dynamic> l) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('📌', style: TextStyle(fontSize: 12)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l['operateContent']?.toString() ??
                      l['operateType']?.toString() ??
                      '-',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: kTextPrimary,
                  ),
                ),
                Text(
                  '${l['operatorName'] ?? '-'} · ${_dateText(l['operateTime'])}',
                  style: const TextStyle(fontSize: 11, color: kTextSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    final status = _detail?['status']?.toString();
    final List<Widget> actions = [];

    if (status == '0') {
      actions.add(_barButton('审核', kSuccessColor, _showReviewSheet));
    } else if (status == '1') {
      actions.add(_barButton('确认出库', kInfoColor, _showConfirmSheet));
      actions.add(const SizedBox(width: 12));
      actions.add(
        _barButton('取消', kTextSecondary, _showCancelSheet, light: true),
      );
    }

    if (actions.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0x14000000), width: 0.5)),
      ),
      child: SafeArea(top: false, child: Row(children: actions)),
    );
  }

  Widget _barButton(
    String text,
    Color bg,
    VoidCallback onTap, {
    bool light = false,
  }) {
    return Expanded(
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: light ? const Color(0xFFF2F2F7) : bg,
          foregroundColor: light ? kTextSecondary : Colors.white,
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

  // ==================== 格式化 ====================

  Widget _infoRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            '$label：',
            style: const TextStyle(fontSize: 13, color: kTextSecondary),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 13, color: color ?? kTextPrimary),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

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
    if (s.contains('T')) s = s.replaceFirst('T', ' ');
    s = s.length >= 10 ? s.substring(0, 10) : s;
    if (s.startsWith('0001-01-01') || s.startsWith('0000-00-00')) return '-';
    return s;
  }
}
