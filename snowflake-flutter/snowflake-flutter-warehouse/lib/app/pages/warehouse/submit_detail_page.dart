import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';

/// 供应商收货单详情页 — 由列表页卡片点击进入
/// 原为列表页内的手搓浮层（_buildDetailOverlay），改为独立页面以获得：
/// 系统返回键/侧滑返回、键盘避让、整屏空间（明细+质检+重量录入项多，浮层装不下）
/// Go 状态机：0待确认→1已到货→2已审核→3已入库 / 4差异待处理 / 9驳回（文案与 PC 端 SUBMIT_STATUS 对齐）
class SubmitDetailPage extends StatefulWidget {
  final int id;
  const SubmitDetailPage({super.key, required this.id});

  @override
  State<SubmitDetailPage> createState() => _SubmitDetailPageState();
}

class _SubmitDetailPageState extends State<SubmitDetailPage> {
  Map<String, dynamic>? _detail;
  List<dynamic> _detailList = [];
  List<dynamic> _logList = [];
  bool _loading = true;
  bool _submitting = false;

  // 审核/确认核销只有 1~2 个输入项，走底部弹层（AppActionSheet）；
  // 确认入库是 26 行×5 输入的长录入，已拆到 SubmitInboundPage（见 _openInboundPage）
  final TextEditingController _reviewerCtrl = TextEditingController();
  final TextEditingController _remarkCtrl = TextEditingController();
  final TextEditingController _keeperCtrl = TextEditingController();
  // 收货仓库选项 + 待指定单据的选定值（供应商端不采集仓库，靠这一步补齐）
  List<Map<String, dynamic>> _whOptions = [];
  int _assignWhId = 0;
  String _assignWhName = '';

  @override
  void initState() {
    super.initState();
    _loadWarehouses();
    _load();
  }

  @override
  void dispose() {
    _reviewerCtrl.dispose();
    _remarkCtrl.dispose();
    _keeperCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await WarehouseApi.getSubmit(widget.id);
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
        _loading = false;
        _detail = null;
      });
      _toast(res.msg ?? '加载失败');
    }
  }

  Future<void> _loadWarehouses() async {
    final res = await WarehouseApi.listWarehouses();
    if (res.isSuccess && res.data != null) {
      final opts = res.data!
          .map(
            (e) => {
              'id': (e as Map<String, dynamic>)['id'],
              'whName': e['whName'] ?? '未知仓库',
            },
          )
          .toList();
      if (mounted) setState(() => _whOptions = opts);
    }
  }

  // ==================== 操作（成功后就地刷新，可连续走完确认到货→审核→入库） ====================

  Future<void> _confirmArrival() async {
    final boundWhId = (_detail?['whId'] as num?)?.toInt() ?? 0;
    // 供应商提交时不选仓库：待确认单据必须在这里选定，否则后续入库无归属
    final whId = boundWhId > 0 ? boundWhId : _assignWhId;
    if (whId <= 0) {
      _toast('请先选择收货仓库');
      return;
    }
    setState(() => _submitting = true);
    final res = await WarehouseApi.confirmSubmit(widget.id, whId: whId);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (res.isSuccess) {
      _toast('已确认到货');
      _assignWhId = 0;
      _assignWhName = '';
      _load();
    } else {
      _toast(res.msg ?? '操作失败');
    }
  }

  /// 审核提交：返回 true 让底部弹层自己关掉，返回 false 则留在弹里重试
  Future<bool> _review({required bool pass}) async {
    final res = await WarehouseApi.reviewSubmit(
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

  /// 提交核销确认（replenishStatus 3→4，差异单关闭 4→3）
  Future<bool> _confirmWriteOff() async {
    final res = await WarehouseApi.confirmWriteOff(
      widget.id,
      operator: _keeperCtrl.text.trim(),
      remark: _remarkCtrl.text.trim(),
    );
    if (!mounted) return false;
    if (res.isSuccess) {
      _toast(res.msg ?? '核销确认成功，差异已关闭');
      _keeperCtrl.clear();
      _remarkCtrl.clear();
      _load();
      return true;
    }
    _toast(res.msg ?? '操作失败');
    return false;
  }

  void _showReviewSheet() {
    _reviewerCtrl.clear();
    _remarkCtrl.clear();
    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: '✅ 审核收货单',
        hint: '通过后进入已审核状态，可确认入库',
        children: [
          AppSheetInput(controller: _reviewerCtrl, hint: '审核人（可选）'),
          AppSheetInput(controller: _remarkCtrl, hint: '审核意见（可选）'),
        ],
        confirmText: '确认通过',
        onConfirm: () => _review(pass: true),
        secondaryText: '驳回',
        onSecondary: () => _review(pass: false),
        // 有输入项：禁掉下拉/遮罩关闭，避免静默丢掉已填内容
        dismissible: false,
      ),
    );
  }

  void _showWriteOffSheet() {
    _keeperCtrl.clear();
    _remarkCtrl.clear();
    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: '✅ 确认核销',
        hint:
            '供应商申请免补发核销：'
            '${_writeOffTypeText(_detail?['writeOffType'])}。'
            '确认后差异关闭，不再补发。',
        children: [
          AppSheetInput(controller: _keeperCtrl, hint: '处理人（可选）'),
          AppSheetInput(controller: _remarkCtrl, hint: '确认意见（可选）'),
        ],
        confirmText: '确认核销',
        confirmColor: kWarningColor,
        onConfirm: _confirmWriteOff,
        dismissible: false,
      ),
    );
  }

  /// 入库/处理差异走独立页面（26 行×5 输入，弹窗形态一屏只见 3 行），
  /// 无论是否提交都重新拉一次：提交成功要看到新状态，中途放弃也不能留陈数据
  Future<void> _openInboundPage() async {
    await context.push('/warehouse/submit-inbound?id=${widget.id}');
    if (!mounted) return;
    _load();
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  // ==================== 样式与格式化 ====================

  Color _statusColor(String? status) {
    switch (status) {
      case '0':
      case '1':
        return const Color(0xFFFF9800); // 待确认/已到货
      case '2':
        return const Color(0xFF007AFF); // 已审核
      case '3':
        return const Color(0xFF388E3C); // 已收货
      case '4':
        return const Color(0xFFD32F2F); // 有差异
      case '9':
        return const Color(0xFF9E9E9E); // 已驳回
      default:
        return const Color(0xFF9E9E9E);
    }
  }

  String _statusText(String? status) {
    switch (status) {
      case '0':
        return '待确认';
      case '1':
        return '已到货';
      case '2':
        return '已审核';
      case '3':
        return '已收货';
      case '4':
        return '有差异';
      case '9':
        return '已驳回';
      default:
        return '未知';
    }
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

  String _dateText(dynamic v) {
    if (v == null) return '-';
    var s = v.toString().trim();
    if (s.isEmpty) return '-';
    if (s.contains('T')) s = s.replaceFirst('T', ' ');
    s = s.length >= 16 ? s.substring(0, 16) : s;
    if (s.startsWith('0001-01-01') || s.startsWith('0000-00-00')) return '-';
    return s;
  }

  /// 重量展示(kg)：最多 4 位小数，去掉末尾多余的 0
  String _fmtWeight(double v) {
    var s = v.toStringAsFixed(4);
    s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return s.isEmpty ? '0' : s;
  }

  /// 核销原因中文（1损坏 2规格不符 3已协商免补发）
  String _writeOffTypeText(dynamic t) {
    switch (t?.toString()) {
      case '1':
        return '损坏';
      case '2':
        return '规格不符';
      case '3':
        return '已协商免补发';
      default:
        return '免补发核销';
    }
  }

  // ==================== 页面 ====================

  @override
  Widget build(BuildContext context) {
    // 审核/核销改成底部弹层后不再浮在本页之上，原来的 PopScope + Stack
    // （为了返回键先关弹窗）一起撤掉，系统返回直接交回路由
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      bottomNavigationBar: _detail == null ? null : _buildBottomBar(),
      body: SafeArea(
        child: Column(
          children: [
            NavBar(
              title: (_detail?['submitNo'] as String?)?.isNotEmpty == true
                  ? _detail!['submitNo']
                  : '收货单详情',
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
            '收货单不存在或已删除',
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

  /// 头部：单号 + 状态 tag（含差异/待核销）
  Widget _buildHeaderCard() {
    final status = _detail?['status']?.toString();
    final checkStatus = _detail?['checkStatus']?.toString();
    final hasDiff = status == '4' || checkStatus == '2';
    // 总金额按明细汇总（与列表卡片同口径）：详情接口返回的 totalAmount 是建单时写入的列值，
    // 补发/差异调整后可能与明细不一致，故不直接取用
    double totalAmount = 0;
    for (final d in _detailList) {
      totalAmount +=
          ((d as Map<String, dynamic>)['amount'] as num?)?.toDouble() ?? 0;
    }
    return _card([
      Row(
        children: [
          Expanded(
            child: Text(
              _detail?['submitNo']?.toString() ?? '-',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: kTextPrimary,
              ),
            ),
          ),
          _tag(
            _statusText(status),
            color: _statusColor(status),
            bg: _statusColor(status).withOpacity(0.12),
          ),
          if (hasDiff) ...[
            const SizedBox(width: 4),
            _tag(
              '有差异',
              color: const Color(0xFFD32F2F),
              bg: const Color(0xFFFFEBEE),
            ),
          ],
          if (_detail?['replenishStatus']?.toString() == '3') ...[
            const SizedBox(width: 4),
            _tag(
              '待核销',
              color: kWarningColor,
              bg: kWarningColor.withOpacity(0.12),
            ),
          ],
        ],
      ),
      const SizedBox(height: 10),
      _infoRow('供应商', _detail?['supplierName']?.toString() ?? '-'),
      if ((_detail?['deliveryNoteNo'] as String? ?? '').isNotEmpty)
        _infoRow('送货单号', _detail!['deliveryNoteNo'].toString()),
      _infoRow(
        '总金额',
        '¥${totalAmount.toStringAsFixed(2)}',
        color: const Color(0xFF34C759),
      ),
      _infoRow('创建时间', _dateText(_detail?['createTime'])),
    ]);
  }

  Widget _tag(String text, {required Color color, required Color bg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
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

  /// 单据信息：状态相关字段 + 收货仓库（待定时可在卡片内选仓库）
  Widget _buildInfoCard() {
    return _card([
      _cardTitle('📋 单据信息'),
      if (_detail?['replenishStatus']?.toString() == '3') ...[
        _infoRow(
          '核销申请',
          '${_writeOffTypeText(_detail?['writeOffType'])}（待确认）',
          color: kWarningColor,
        ),
        if ((_detail?['writeOffRemark'] as String? ?? '').isNotEmpty)
          _infoRow('核销说明', _detail!['writeOffRemark'].toString()),
      ],
      if ((_detail?['purchaseOrderNo'] as String? ?? '').isNotEmpty)
        _infoRow('采购单', _detail!['purchaseOrderNo'].toString()),
      _buildWarehouseRow(),
      _infoRow('送货日期', _dateOnlyText(_detail?['submitDate'])),
      if ((_detail?['licensePlate'] as String? ?? '').isNotEmpty ||
          (_detail?['driverName'] as String? ?? '').isNotEmpty ||
          (_detail?['driverPhone'] as String? ?? '').isNotEmpty)
        _infoRow(
          '车辆信息',
          [
            if ((_detail?['licensePlate'] as String? ?? '').isNotEmpty)
              _detail!['licensePlate'].toString(),
            if ((_detail?['driverName'] as String? ?? '').isNotEmpty)
              _detail!['driverName'].toString(),
            if ((_detail?['driverPhone'] as String? ?? '').isNotEmpty)
              _detail!['driverPhone'].toString(),
          ].join(' · '),
        ),
      if ((_detail?['reviewRemark'] as String? ?? '').isNotEmpty)
        _infoRow('审核意见', _detail!['reviewRemark'].toString()),
      if ((_detail?['remark'] as String? ?? '').isNotEmpty)
        _infoRow('备注', _detail!['remark'].toString()),
    ]);
  }

  Widget _infoRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label：',
            style: const TextStyle(fontSize: 13, color: kTextSecondary),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13, color: color ?? kTextPrimary),
            ),
          ),
        ],
      ),
    );
  }

  /// 收货仓库行：供应商提交时不采集仓库（其无从知晓甲方有哪些仓库），
  /// 故待确认单据在此处由仓库管理员选定；已定过仓库的单据不改派，只展示
  Widget _buildWarehouseRow() {
    final whId = (_detail?['whId'] as num?)?.toInt() ?? 0;
    final whName = _detail?['whName']?.toString() ?? '';
    if (whId > 0) {
      return _infoRow('入库仓库', whName.isEmpty ? '-' : whName);
    }
    if ((_detail?['status']?.toString() ?? '') != '0') {
      return _infoRow('入库仓库', '待指定', color: kWarningColor);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: _pickAssignWarehouse,
        child: Row(
          children: [
            const Text(
              '收货仓库：',
              style: TextStyle(fontSize: 13, color: kTextSecondary),
            ),
            Expanded(
              child: Text(
                _assignWhName.isEmpty ? '请选择（必选）' : _assignWhName,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  color: _assignWhName.isEmpty ? kWarningColor : kTextPrimary,
                  fontWeight: _assignWhName.isEmpty
                      ? FontWeight.w600
                      : FontWeight.normal,
                ),
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: kTextSecondary),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAssignWarehouse() async {
    if (_whOptions.isEmpty) {
      _toast('仓库列表为空，请稍后重试');
      return;
    }
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(
                '选择收货仓库',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '入库库存将落到所选仓库，确认到货后不再改派',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
              ),
            ),
            ..._whOptions.map(
              (w) => ListTile(
                dense: true,
                title: Text((w['whName'] ?? '').toString()),
                trailing: (_assignWhId == (w['id'] as num?)?.toInt())
                    ? const Icon(Icons.check, size: 20)
                    : null,
                onTap: () => Navigator.pop(ctx, w),
              ),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _assignWhId = (picked['id'] as num?)?.toInt() ?? 0;
      _assignWhName = (picked['whName'] ?? '').toString();
    });
  }

  /// 明细卡片
  Widget _buildDetailCard() {
    return _card([
      _cardTitle('📦 明细'),
      ..._detailList.map((d) => _buildDetailRow(d as Map<String, dynamic>)),
    ]);
  }

  Widget _buildDetailRow(Map<String, dynamic> d) {
    final diffQty = (d['diffQty'] as num?)?.toDouble() ?? 0;
    final hasDiff = diffQty != 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7FA),
        borderRadius: BorderRadius.circular(12),
        border: hasDiff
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
                    color: kErrorColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '差异 ${diffQty > 0 ? '+' : ''}$diffQty',
                    style: const TextStyle(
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
                '送货 ${d['submitQty'] ?? 0}',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
              ),
              if (((d['receiptQty'] as num?)?.toDouble() ?? 0) > 0) ...[
                const SizedBox(width: 10),
                Text(
                  '实收 ${d['receiptQty']}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: kInfoColor,
                  ),
                ),
              ],
              const Spacer(),
              Text(
                '${d['unit'] ?? ''}',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
              ),
            ],
          ),
          if (((d['unitWeight'] as num?)?.toDouble() ?? 0) > 0 ||
              ((d['totalWeight'] as num?)?.toDouble() ?? 0) > 0) ...[
            const SizedBox(height: 4),
            Text(
              '单重 ${_fmtWeight((d['unitWeight'] as num?)?.toDouble() ?? 0)} kg'
              ' · 总重 ${_fmtWeight((d['totalWeight'] as num?)?.toDouble() ?? 0)} kg',
              style: const TextStyle(fontSize: 12, color: kTextSecondary),
            ),
          ],
          // 质检不合格信息（合格/不合格/原因，来自关联入库单）
          if (((d['unqualifiedQty'] as num?)?.toDouble() ?? 0) > 0) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  '不合格 ${d['unqualifiedQty']}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: kErrorColor,
                  ),
                ),
                if ((d['unqualifiedReason'] as String? ?? '').isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '原因：${d['unqualifiedReason'] ?? ''}',
                      style: const TextStyle(fontSize: 12, color: kErrorColor),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// 操作日志卡片
  Widget _buildLogCard() {
    return _card([
      _cardTitle('🕐 操作日志'),
      if (_logList.isEmpty)
        const Text(
          '暂无日志',
          style: TextStyle(fontSize: 13, color: kTextSecondary),
        )
      else
        ..._logList.map((l) => _buildLogRow(l as Map<String, dynamic>)),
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
                  l['operateContent'] ?? l['operateType'] ?? '-',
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

  // ==================== 底部操作条（按状态推进，常驻不随滚动丢失） ====================

  Widget? _buildBottomBar() {
    final status = _detail?['status']?.toString();
    final List<Widget> actions = [];

    if (status == '0') {
      // Go 0→1：仓库确认到货
      actions.add(
        _barButton(
          '确认到货',
          kSuccessColor,
          _submitting ? null : _confirmArrival,
          _submitting ? '处理中...' : '确认到货',
        ),
      );
    } else if (status == '1') {
      // Go 1→2：审核（驳回走 1→9）
      actions.add(_barButton('审核', kSuccessColor, _showReviewSheet, '审核'));
    } else if (status == '2') {
      // Go 2→3：确认入库（有差异则 2→4）走独立页面
      actions.add(_barButton('确认入库', kInfoColor, _openInboundPage, '确认入库'));
    } else if (status == '4') {
      // 供应商已申请核销（replenishStatus=3）→ 确认核销关闭差异；否则走实收入库处理差异
      if (_detail?['replenishStatus']?.toString() == '3') {
        actions.add(
          _barButton('确认核销', kWarningColor, _showWriteOffSheet, '确认核销'),
        );
      } else {
        actions.add(
          _barButton('处理差异', kWarningColor, _openInboundPage, '处理差异'),
        );
      }
    }

    if (actions.isEmpty) return null;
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
      child: Row(children: actions),
    );
  }

  Widget _barButton(String key, Color bg, VoidCallback? onTap, String text) {
    return Expanded(
      key: Key(key),
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: Colors.white,
          disabledBackgroundColor: bg.withOpacity(0.5),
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
