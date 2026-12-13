import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';

/// 领料单详情页 — 由列表页卡片点击进入
///
/// 原为列表页内的手搓居中浮层（_buildDetailOverlay，明细行数由数据决定），
/// 改为独立页面以获得：系统返回键/侧滑返回、键盘避让、整屏滚动空间。
/// Go 状态机：0待审核→1已审核→3已领料→4已完成 / 2已驳回 / 9已取消
class RequisitionDetailPage extends StatefulWidget {
  final int id;
  const RequisitionDetailPage({super.key, required this.id});

  @override
  State<RequisitionDetailPage> createState() => _RequisitionDetailPageState();
}

class _RequisitionDetailPageState extends State<RequisitionDetailPage> {
  Map<String, dynamic>? _detail;
  List<dynamic> _detailList = [];
  bool _loading = true;
  bool _showLog = false;

  final TextEditingController _reviewerCtrl = TextEditingController();
  final TextEditingController _remarkCtrl = TextEditingController();
  final TextEditingController _pickerCtrl = TextEditingController();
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
    _pickerCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await WarehouseApi.getRequisition(widget.id);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      setState(() {
        _detail = res.data!;
        _detailList = (res.data!['detailList'] as List<dynamic>?) ?? [];
        _loading = false;
      });
    } else {
      setState(() {
        _detail = null;
        _detailList = [];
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
    final res = await WarehouseApi.reviewRequisition(
      widget.id,
      pass: pass,
      reviewer: _reviewerCtrl.text.trim(),
      remark: _remarkCtrl.text.trim(),
    );
    if (!mounted) return false;
    if (res.isSuccess) {
      _toast(pass ? '审核通过' : '已驳回');
      _reviewerCtrl.clear();
      _remarkCtrl.clear();
      _load();
      return true;
    }
    _toast(res.msg ?? '操作失败');
    return false;
  }

  Future<bool> _confirmPick() async {
    final res = await WarehouseApi.confirmPick(
      widget.id,
      pickPerson: _pickerCtrl.text.trim(),
      remark: _remarkCtrl.text.trim(),
    );
    if (!mounted) return false;
    if (res.isSuccess) {
      _toast('已确认领料，库存已扣减');
      _pickerCtrl.clear();
      _remarkCtrl.clear();
      _load();
      return true;
    }
    _toast(res.msg ?? '操作失败');
    return false;
  }

  Future<bool> _cancelOrder() async {
    final res = await WarehouseApi.cancelRequisition(
      widget.id,
      reason: _reasonCtrl.text.trim(),
    );
    if (!mounted) return false;
    if (res.isSuccess) {
      _toast('已取消');
      _reasonCtrl.clear();
      _load();
      return true;
    }
    _toast(res.msg ?? '操作失败');
    return false;
  }

  Future<void> _complete() async {
    final res = await WarehouseApi.completeRequisition(widget.id);
    if (!mounted) return;
    if (res.isSuccess) {
      _toast('已完成');
      _load();
    } else {
      _toast(res.msg ?? '操作失败');
    }
  }

  // ---- 审核/确认领料/取消：1~2 个输入项，走底部弹层 ----

  void _showReviewSheet() {
    _reviewerCtrl.clear();
    _remarkCtrl.clear();
    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: '✅ 审核领料单',
        hint: '通过后进入待领料状态，驳回将进入已驳回状态',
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

  void _showPickSheet() {
    _pickerCtrl.clear();
    _remarkCtrl.clear();
    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: '📤 确认领料',
        hint: '确认后将扣减仓库库存，缺料物料将被标记',
        children: [
          AppSheetInput(controller: _pickerCtrl, hint: '领料人（可选）'),
          AppSheetInput(controller: _remarkCtrl, hint: '备注（可选）'),
        ],
        confirmText: '确认领料',
        onConfirm: _confirmPick,
        dismissible: false,
      ),
    );
  }

  void _showCancelSheet() {
    _reasonCtrl.clear();
    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: '🚫 取消领料单',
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
              title: (_detail?['requisitionNo'] as String?)?.isNotEmpty == true
                  ? _detail!['requisitionNo']
                  : '领料单详情',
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
            '领料单不存在或已删除',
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
              _detail?['requisitionNo']?.toString() ?? '-',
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
      _infoRow('申请人', _detail?['applicantName']?.toString() ?? '-'),
      _infoRow('领料人', _detail?['pickPersonName']?.toString() ?? '-'),
    ]);
  }

  Widget _buildInfoCard() {
    final reviewer = _detail?['reviewerName']?.toString() ?? '';
    final productionNo = _detail?['productionOrderNo']?.toString() ?? '';
    final reviewRemark = _detail?['reviewRemark']?.toString() ?? '';
    final purpose = _detail?['purpose']?.toString() ?? '';
    final remark = _detail?['remark']?.toString() ?? '';
    return _card([
      _cardTitle('📋 单据信息'),
      if (reviewer.isNotEmpty) _infoRow('审核人', reviewer),
      if (productionNo.isNotEmpty) _infoRow('生产单', productionNo),
      _infoRow('申请时间', _dateText(_detail?['createTime'])),
      if (purpose.isNotEmpty) _infoRow('领用用途', purpose),
      if (remark.isNotEmpty) _infoRow('备注', remark),
      if (reviewRemark.isNotEmpty) _infoRow('审核意见', reviewRemark),
    ]);
  }

  Widget _buildDetailCard() {
    return _card([
      Row(
        children: [
          Text(
            '📦 明细（${_detailList.length} 项）',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: kTextPrimary,
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: () => setState(() => _showLog = !_showLog),
            child: Text(
              _showLog ? '收起日志 ▲' : '操作日志 ▼',
              style: const TextStyle(fontSize: 12, color: kInfoColor),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      ..._detailList.map((d) => _buildDetailRow(d as Map<String, dynamic>)),
      if (_showLog) ...[
        const Divider(height: 24),
        const Text(
          '🕐 操作日志',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: kTextPrimary,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          '日志需调用 requisition/logs 接口',
          style: TextStyle(fontSize: 12, color: kTextTertiary),
        ),
      ],
    ]);
  }

  Widget _buildDetailRow(Map<String, dynamic> d) {
    final insufficient = d['stockSufficient']?.toString() == '0';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7FA),
        borderRadius: BorderRadius.circular(12),
        border: insufficient
            ? Border.all(color: kErrorColor.withOpacity(0.3))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  d['materialName']?.toString() ?? '-',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
              ),
              if (insufficient)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: kErrorColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '缺料',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: kErrorColor,
                    ),
                  ),
                ),
            ],
          ),
          Text(
            '${d['materialNo'] ?? '-'}${d['spec'] != null && d['spec'].toString().isNotEmpty ? ' · ${d['spec']}' : ''}',
            style: const TextStyle(fontSize: 12, color: kTextSecondary),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '申请 ${d['requiredQty'] ?? 0}',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
              ),
              if (((d['actualQty'] as num?)?.toDouble() ?? 0) > 0) ...[
                const SizedBox(width: 10),
                Text(
                  '实领 ${d['actualQty']}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: kInfoColor,
                  ),
                ),
              ],
              const Spacer(),
              Text(
                '库存 ${d['currentStock'] ?? 0}',
                style: TextStyle(
                  fontSize: 12,
                  color: insufficient ? kErrorColor : kTextSecondary,
                  fontWeight: insufficient ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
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
      actions.add(_barButton('确认领料', kInfoColor, _showPickSheet));
      actions.add(const SizedBox(width: 12));
      actions.add(
        _barButton('取消', kTextSecondary, _showCancelSheet, light: true),
      );
    } else if (status == '3') {
      actions.add(_barButton('完成领料', kSuccessColor, _complete));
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
        return const Color(0xFF34C759);
      case '2':
        return const Color(0xFFFF3B30);
      case '3':
        return const Color(0xFF5AC8FA);
      case '4':
        return const Color(0xFF34C759);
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

  /// 年月日时分（兼容 RFC3339，过滤 Go 零值 0001-01-01）
  String _dateText(dynamic v) {
    if (v == null) return '-';
    var s = v.toString().trim();
    if (s.isEmpty) return '-';
    if (s.contains('T')) s = s.replaceFirst('T', ' ');
    s = s.length >= 16 ? s.substring(0, 16) : s;
    if (s.startsWith('0001-01-01') || s.startsWith('0000-00-00')) return '-';
    return s;
  }
}
