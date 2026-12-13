import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/write_off_sheet.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/date_format.dart';
import '../../api/supplier_api.dart';
import '../../../common/components/app_toast.dart';

/// 差异类型映射
class DiscrepancyType {
  static const map = {
    '1': ('缺少', '↓', kWarningColor),
    '2': ('多余', '↑', kInfoColor),
    '3': ('损坏', '⚠', kErrorColor),
    '4': ('规格不符', '✕', Color(0xFF9C27B0)),
  };

  static (String, String, Color) info(String? type) {
    return map[type] ?? ('有差异', '!', kWarningColor);
  }
}

/// 提交记录详情页（对齐小程序 pkgSupplierPortal/submit-detail）
class SubmitDetailPage extends StatefulWidget {
  final int id;

  const SubmitDetailPage({super.key, required this.id});

  @override
  State<SubmitDetailPage> createState() => _SubmitDetailPageState();
}

class _SubmitDetailPageState extends State<SubmitDetailPage> {
  Map<String, dynamic>? _detail;
  List<Map<String, dynamic>> _materialList = [];
  List<dynamic> _logs = [];
  List<dynamic> _replenishList = [];
  bool _loading = true;

  // 状态映射（Go 状态机：0待确认→1已确认→2已审核→3已入库 / 4差异 / 9驳回）
  static const _statusMap = {
    '0': ('待确认', Color(0xFFFF9500), '📦'),
    '1': ('已确认', Color(0xFFFF9500), '📦'),
    '2': ('已审核', Color(0xFF007AFF), '📋'),
    '3': ('已收货', Color(0xFF34C759), '✅'),
    '4': ('有差异', Color(0xFFFF3B30), '⚠️'),
    '9': ('已驳回', Color(0xFF8E8E93), '⊘'),
  };

  // 差异汇总
  int _diffTotal = 0;
  int _diffCount = 0;
  int _okCount = 0;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() => _loading = true);
    final res = await SupplierApi.getSubmitDetail(widget.id);
    if (!mounted) return;
    final detail = res.data;
    if (detail != null) {
      final list = _processMaterialList(
          (detail['detailList'] as List?) ?? []);
      final diffCount =
          list.where((m) => m['_hasDiff'] == true).length;
      setState(() {
        _detail = detail;
        _materialList = list;
        _diffTotal = list.length;
        _diffCount = diffCount;
        _okCount = list.length - diffCount;
        _loading = false;
      });
      // 加载操作日志
      _loadLogs();
      // 原差异单：加载补发单信息
      if (detail['checkStatus']?.toString() == '2') {
        _loadReplenishList();
      }
    } else {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadLogs() async {
    final res = await SupplierApi.getSubmitLogs(widget.id);
    if (!mounted) return;
    setState(() => _logs = res.data ?? []);
  }

  Future<void> _loadReplenishList() async {
    final res = await SupplierApi.getReplenishByParentId(widget.id);
    if (!mounted) return;
    setState(() => _replenishList = res.data ?? []);
  }

  /// 处理物料列表，添加差异展示字段
  List<Map<String, dynamic>> _processMaterialList(List<dynamic> detailList) {
    return detailList
        .whereType<Map<String, dynamic>>()
        .map((item) {
          final m = Map<String, dynamic>.from(item);
          final hasDiff = m['discrepancyType'] != null &&
              m['discrepancyType'].toString() != '0';
          final info = hasDiff
              ? DiscrepancyType.info(m['discrepancyType']?.toString())
              : null;
          m['_hasDiff'] = hasDiff;
          m['_diffText'] = info?.$1 ?? '';
          m['_diffIcon'] = info?.$2 ?? '';
          m['_diffColor'] = info?.$3 ?? kWarningColor;
          m['_showActual'] = m['actualQuantity'] != null &&
              (m['actualQuantity'] as num?)?.toDouble() !=
                  (m['quantity'] as num?)?.toDouble();
          return m;
        })
        .toList();
  }

  /// 跳转补发页面
  void _goReplenish() {
    final detail = _detail;
    if (detail == null || detail['id'] == null) return;

    // 收集差异物料
    final diffMaterials = _materialList
        .where((m) => m['_hasDiff'] == true)
        .map((m) {
          final diffQty =
              (m['discrepancyQuantity'] as num?)?.toDouble().abs();
          final qty = diffQty ?? (m['quantity'] as num?)?.toDouble() ?? 0;
          final price = (m['unitPrice'] as num?)?.toDouble() ?? 0;
          return {
            'materialId': m['materialId'],
            'materialCode': m['materialCode'],
            'name': m['materialName'],
            'spec': m['specification'],
            'length': m['length'],
            'material': m['materialType'],
            'quantity': qty.toString(),
            'unit': m['unit'],
            'unitPrice': price.toString(),
            'amount': (qty * price).toStringAsFixed(2),
            'categoryId': m['categoryId'],
            'categoryName': m['categoryName'],
          };
        })
        .toList();

    context.push('/replenish-outbound', extra: {
      'parentSubmitId': detail['id'],
      'parentSubmitNo': detail['submitNo'],
      'materials': jsonEncode(diffMaterials),
      'warehouseId': detail['warehouseId'] ?? '',
      'warehouseName': detail['warehouseName'] ?? '',
      'purchaseOrderId': detail['purchaseOrderId'] ?? '',
      'purchaseOrderNo': detail['purchaseOrderNo'] ?? '',
    });
  }

  /// 操作类型中文
  String _operationText(String? op) {
    switch (op) {
      case 'CREATE':
        return '提交出货单';
      case 'APPROVE':
        return '审核通过';
      case 'REJECT':
        return '审核驳回';
      case 'CONFIRM':
        return '确认送货单';
      case 'CHECK':
        return '盘点完成';
      case 'CONFIRM_INBOUND':
        return '确认入库';
      case 'REPLENISH':
        return '发起补发';
      case 'REPLENISH_CLOSE':
        return '差异闭环';
      default:
        return op ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: Column(
        children: [
          const NavBar(title: '送货单详情'),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(strokeWidth: 2))
                : _detail == null
                    ? const Center(child: Text('加载失败'))
                    : RefreshIndicator(
                        onRefresh: _loadDetail,
                        child: ListView(
                          physics:
                              const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                          children: [
                            _buildStatusCard(),
                            const SizedBox(height: 14),
                            _buildBasicInfo(),
                            const SizedBox(height: 14),
                            _buildDiffSummary(),
                            const SizedBox(height: 14),
                            _buildMaterialHeader(),
                            const SizedBox(height: 10),
                            ..._materialList.asMap().entries.map((e) =>
                                _buildMaterialCard(e.key, e.value)),
                            if (_logs.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              _buildLogsSection(),
                            ],
                            if (_replenishList.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              _buildReplenishSection(),
                            ],
                          ],
                        ),
                      ),
          ),
        ],
      ),
      bottomNavigationBar: _detail != null &&
              _detail!['checkStatus']?.toString() == '2'
          ? SafeArea(
              child: Container(
                padding:
                    const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    top: BorderSide(
                        color: kDividerColor.withOpacity(0.5),
                        width: 0.5),
                  ),
                ),
                child: _buildBottomActions(),
              ),
            )
          : null,
    );
  }

  /// 差异单底部操作区：按补发/核销状态展示操作或状态提示
  Widget _buildBottomActions() {
    final replenishStatus =
        _detail?['replenishStatus']?.toString() ?? '0';
    switch (replenishStatus) {
      case '1':
        return _buildStatusBar('🔄 已发起补发，等待补发单入库后自动闭环');
      case '2':
        return _buildStatusBar('✅ 补发已完成，差异已闭环');
      case '3':
        return _buildStatusBar('⏳ 核销申请已提交，等待仓库确认');
      case '4':
        return _buildStatusBar('✅ 已核销，差异已关闭');
      default:
        // 未处理：可发起补发或申请核销（二选一）
        return Row(
          children: [
            Expanded(
              child: _buildActionButton('发起补发', kWarningColor, _goReplenish),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildActionButton('申请核销', kInfoColor, _showWriteOffSheet),
            ),
          ],
        );
    }
  }

  /// 状态提示条（已补发/核销中/已核销等只读状态）
  Widget _buildStatusBar(String text) {
    return Container(
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: kTextSecondary.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text,
          style: const TextStyle(
              fontSize: 14, color: kTextSecondary)),
    );
  }

  /// 底部操作按钮
  Widget _buildActionButton(
      String text, Color color, VoidCallback onTap) {
    return SizedBox(
      height: 46,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(text,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w600)),
      ),
    );
  }

  /// 申请核销（免补发），弹层形式由公共组件统一提供
  void _showWriteOffSheet() {
    showWriteOffSheet(
      context,
      onSubmit: (type, remark) => _submitWriteOff(type, remark),
    );
  }

  /// 提交核销申请并刷新详情；返回 true 让弹层自行关闭
  Future<bool> _submitWriteOff(String writeOffType, String remark) async {
    final id = (_detail!['id'] as num?)?.toInt() ?? 0;
    final res = await SupplierApi.applyWriteOff(id,
        writeOffType: writeOffType, writeOffRemark: remark);
    if (!mounted) return false;
    if (res.isSuccess) {
      _toast(res.msg ?? '核销申请已提交，等待仓库确认');
      _loadDetail();
      return true;
    }
    _toast(res.msg ?? '申请失败，请稍后重试');
    return false;
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  // ---------- 状态卡片 ----------
  Widget _buildStatusCard() {
    final detail = _detail!;
    final status = detail['status']?.toString() ?? '';
    final checkStatus = detail['checkStatus']?.toString() ?? '';
    final statusInfo = _statusMap[status] ??
        ('处理中', kTextSecondary, '🔄');
    final no = (detail['submitNo'] as String?) ?? '';
    final isReplenish = detail['isReplenish'] == true ||
        detail['isReplenish'] == 'true' ||
        detail['isReplenish'] == 1;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: statusInfo.$2.withOpacity(0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text(statusInfo.$3,
                  style: const TextStyle(fontSize: 24)),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        no,
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: kTextPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isReplenish) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: kInfoColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text('补发单',
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: kInfoColor)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusInfo.$2.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        statusInfo.$1,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: statusInfo.$2),
                      ),
                    ),
                    if (checkStatus == '2') ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: kErrorColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text('有差异',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: kErrorColor)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- 基本信息 ----------
  Widget _buildBasicInfo() {
    final detail = _detail!;
    final items = [
      ('送货单号', (detail['deliveryNoteNo'] as String?) ?? '-'),
      ('送货日期', formatBizTime(detail['deliveryDate'], isDate: true)),
      ('目标仓库', (detail['warehouseName'] as String?) ?? '-'),
      ('车牌号', (detail['licensePlate'] as String?) ?? '-'),
      ('司机', (detail['driverName'] as String?) ?? '-'),
      ('司机电话', (detail['driverPhone'] as String?) ?? '-'),
      ('关联订单', (detail['purchaseOrderNo'] as String?) ?? '-'),
      ('总金额',
          '¥${double.tryParse(detail['totalAmount']?.toString() ?? '0')?.toStringAsFixed(2) ?? '0.00'}'),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: items.map((e) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                SizedBox(
                  width: 72,
                  child: Text(e.$1,
                      style: const TextStyle(
                          fontSize: 13, color: kTextSecondary)),
                ),
                Expanded(
                  child: Text(
                    e.$2,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: e.$1 == '总金额'
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: e.$1 == '总金额'
                          ? kErrorColor
                          : kTextPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  // ---------- 差异汇总 ----------
  Widget _buildDiffSummary() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          _summaryItem('$_diffTotal', '物料总数', kTextPrimary),
          _summaryDivider(),
          _summaryItem('$_okCount', '无差异', kSuccessColor),
          _summaryDivider(),
          _summaryItem('$_diffCount', '有差异', kErrorColor),
        ],
      ),
    );
  }

  Widget _summaryItem(String num, String label, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            num,
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: color),
          ),
          const SizedBox(height: 2),
          Text(label,
              style:
                  const TextStyle(fontSize: 12, color: kTextSecondary)),
        ],
      ),
    );
  }

  Widget _summaryDivider() {
    return Container(width: 0.5, height: 30, color: kDividerColor);
  }

  Widget _buildMaterialHeader() {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: kInfoColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        const Text(
          '物料明细',
          style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: kTextPrimary),
        ),
      ],
    );
  }

  // ---------- 物料卡片 ----------
  Widget _buildMaterialCard(int index, Map<String, dynamic> m) {
    final name = (m['materialName'] as String?) ?? '未命名物料';
    final spec = (m['specification'] as String?) ?? '';
    final qty = (m['quantity'] as num?)?.toString() ?? '0';
    final actual = m['actualQuantity'] != null
        ? (m['actualQuantity'] as num).toString()
        : null;
    final unit = (m['unit'] as String?) ?? '';
    final hasDiff = m['_hasDiff'] == true;
    final diffText = m['_diffText'] ?? '';
    final diffIcon = m['_diffIcon'] ?? '';
    final diffColor = m['_diffColor'] ?? kWarningColor;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hasDiff ? const Color(0xFFFFF8F8) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasDiff
              ? kErrorColor.withOpacity(0.25)
              : Colors.white,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: kTextPrimary)),
                    if (spec.isNotEmpty)
                      Text(spec,
                          style: const TextStyle(
                              fontSize: 12, color: kTextSecondary)),
                  ],
                ),
              ),
              if (hasDiff)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: diffColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$diffIcon $diffText',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: diffColor),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _qtyItem('送货数量', '$qty $unit'),
              const SizedBox(width: 10),
              const Icon(Icons.arrow_forward,
                  size: 14, color: kTextTertiary),
              const SizedBox(width: 10),
              _qtyItem(
                  '实际收货',
                  actual != null ? '$actual $unit' : '-',
                  highlight: m['_showActual'] == true),
            ],
          ),
          if (hasDiff &&
              (m['discrepancyRemark'] as String?)?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '💬 ${m['discrepancyRemark']}',
                style: const TextStyle(
                    fontSize: 12, color: kTextSecondary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _qtyItem(String label, String value,
      {bool highlight = false}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style:
                  const TextStyle(fontSize: 11, color: kTextSecondary)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: highlight ? kErrorColor : kTextPrimary,
            ),
          ),
        ],
      ),
    );
  }

  // ---------- 操作日志 ----------
  Widget _buildLogsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('📋 操作日志'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: _logs.asMap().entries.map((entry) {
              final log = entry.value;
              final isLast = entry.key == _logs.length - 1;
              final text = _operationText(log['operationType']?.toString());
              final operator = (log['operatorName'] as String?) ??
                  (log['createBy'] as String?) ??
                  '';
              // 后端日志时间字段为 operationTime，兼容历史 createTime
              final time =
                  formatBizTime(log['operationTime'] ?? log['createTime']);

              return Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  border: isLast
                      ? null
                      : Border(
                          bottom: BorderSide(
                              color: kDividerColor.withOpacity(0.5),
                              width: 0.5),
                        ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: kInfoColor.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                          child: Text('👤',
                              style: TextStyle(fontSize: 13))),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(text,
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: kTextPrimary)),
                          if (operator.isNotEmpty)
                            Text('$operator · $time',
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: kTextTertiary)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  // ---------- 补发单 ----------
  Widget _buildReplenishSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('🔄 补发单'),
        const SizedBox(height: 10),
        ..._replenishList.map((e) {
          final item = e as Map<String, dynamic>;
          return GestureDetector(
            onTap: () {
              final id = item['id'];
              if (id != null) {
                context.push('/submit-detail?id=$id');
              }
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                        color: kInfoColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      (item['submitNo'] as String?) ??
                          (item['deliveryNoteNo'] as String?) ??
                          '补发单',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: kTextPrimary),
                    ),
                  ),
                  Text(
                    '¥${double.tryParse((item['totalAmount'] as String?) ?? '0')?.toStringAsFixed(2) ?? '0.00'}',
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: kErrorColor),
                  ),
                  const Icon(Icons.chevron_right,
                      size: 18, color: kTextTertiary),
                ],
              ),
            ),
          );
        }).toList(),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: kInfoColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: kTextPrimary),
        ),
      ],
    );
  }
}

