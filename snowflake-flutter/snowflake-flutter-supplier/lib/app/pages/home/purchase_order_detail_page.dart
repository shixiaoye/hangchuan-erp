import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/date_format.dart';
import '../../api/supplier_api.dart';

/// 采购订单详情页（对齐小程序 pkgSupplierPortal/purchase-order-detail）
class PurchaseOrderDetailPage extends StatefulWidget {
  final int id;

  const PurchaseOrderDetailPage({super.key, required this.id});

  @override
  State<PurchaseOrderDetailPage> createState() =>
      _PurchaseOrderDetailPageState();
}

class _PurchaseOrderDetailPageState extends State<PurchaseOrderDetailPage> {
  Map<String, dynamic>? _order;
  List<Map<String, dynamic>> _detailList = [];
  bool _loading = true;

  // 状态映射（1-待发货 3-待收货 4-部分到货 5-全部到货 6-已完成）
  static const _statusMap = {
    '1': ('待发货', 'waiting'),
    '3': ('待收货', 'waiting'),
    '4': ('部分到货', 'partial'),
    '5': ('全部到货', 'received'),
    '6': ('已完成', 'complete'),
  };

  // 明细行交付状态映射 0/1/2
  static const _deliveryStatusMap = {
    '0': ('未到货', 'pending'),
    '1': ('部分到货', 'partial'),
    '2': ('全部到货', 'received'),
  };

  bool _canDeliver = false;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() => _loading = true);
    final res = await SupplierApi.getMyPurchaseOrderDetail(widget.id);
    if (!mounted) return;
    final order = res.data;
    if (order != null) {
      final detailList = (order['detailList'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .map((d) {
                final item = Map<String, dynamic>.from(d);
                final ds = item['deliveryStatus']?.toString() ?? '0';
                final dInfo = _deliveryStatusMap[ds] ?? ('未到货', 'pending');
                item['_deliveryStatusText'] = dInfo.$1;
                item['_deliveryStatusType'] = dInfo.$2;
                return item;
              })
              .toList() ??
          [];
      final status = order['status']?.toString() ?? '';
      // 可发货：状态 1/3/4 且存在待发数量 > 0 的明细（全部发完的订单不可再发）
      final pendingTotal = detailList.fold<double>(
          0, (sum, d) => sum + (((d['pendingQuantity'] as num?) ?? 0).toDouble()));
      setState(() {
        _order = order;
        _detailList = detailList;
        _canDeliver =
            (status == '1' || status == '3' || status == '4') && pendingTotal > 0;
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
    }
  }

  String _statusText() {
    final status = _order?['status']?.toString() ?? '';
    return _statusMap[status]?.$1 ?? '处理中';
  }

  String _statusType() {
    final status = _order?['status']?.toString() ?? '';
    return _statusMap[status]?.$2 ?? 'default';
  }

  Color _statusColor(String type) {
    switch (type) {
      case 'waiting':
        return kWarningColor;
      case 'partial':
      case 'received':
        return kInfoColor;
      case 'complete':
        return kSuccessColor;
      default:
        return const Color(0xFF8A96A6);
    }
  }

  String _orderTypeText(dynamic type) {
    switch (type?.toString()) {
      case '1':
        return '正常采购';
      case '2':
        return '紧急采购';
      case '3':
        return '补充采购';
      default:
        return '-';
    }
  }

  /// 去发货（跳转出货单提交页，预填订单ID）；返回后刷新，发货提交后状态已变化
  Future<void> _goToDelivery() async {
    final order = _order;
    if (order == null) return;
    final id = order['id'];
    if (id == null) return;
    final orderNo = (order['orderNo'] as String?) ?? '';
    await context.push(
        '/submit-outbound?purchaseOrderId=$id&purchaseOrderNo=${Uri.encodeComponent(orderNo)}');
    if (mounted) _loadDetail();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: Column(
        children: [
          const NavBar(title: '采购订单详情'),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(strokeWidth: 2))
                : _order == null
                    ? const Center(child: Text('加载失败'))
                    : RefreshIndicator(
                        onRefresh: _loadDetail,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                          children: [
                            _buildSummaryCard(),
                            const SizedBox(height: 14),
                            _buildOrderInfoCard(),
                            const SizedBox(height: 14),
                            _buildDetailCard(),
                          ],
                        ),
                      ),
          ),
        ],
      ),
      // 底部操作栏
      bottomNavigationBar: !_loading && _order != null
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    top: BorderSide(
                        color: kDividerColor.withOpacity(0.5),
                        width: 0.5),
                  ),
                ),
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton(
                    onPressed: _canDeliver ? _goToDelivery : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          _canDeliver ? kInfoColor : kTextTertiary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      disabledBackgroundColor: kTextTertiary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _canDeliver ? '立即发货' : _statusText(),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  // ---------- 概要卡片 ----------
  Widget _buildSummaryCard() {
    final order = _order!;
    final orderNo = (order['orderNo'] as String?) ?? '';
    final totalAmount = (order['totalAmount'] as num?)?.toDouble() ?? 0;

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  orderNo,
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: kTextPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _statusColor(_statusType()).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _statusText(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _statusColor(_statusType()),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text('订单总额',
                  style:
                      TextStyle(fontSize: 12, color: kTextSecondary)),
              const SizedBox(width: 10),
              Text(
                '¥${totalAmount.toStringAsFixed(2)}',
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: kErrorColor),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- 订单信息 ----------
  Widget _buildOrderInfoCard() {
    final order = _order!;
    return _buildSection('订单信息', [
      _buildInfoRow('订单类型', _orderTypeText(order['orderType'])),
      _buildInfoRow('下单日期', formatBizTime(order['orderDate'], isDate: true)),
      _buildInfoRow('期望交付',
          formatBizTime(order['expectedDeliveryDate'], isDate: true)),
      if (formatBizTime(order['actualDeliveryDate'], isDate: true) != '-')
        _buildInfoRow('实际交付',
            formatBizTime(order['actualDeliveryDate'], isDate: true)),
      _buildInfoRow('采购员', (order['purchaserName'] as String?) ?? '-'),
      _buildInfoRow('联系电话', (order['purchaserPhone'] as String?) ?? '-'),
      if ((order['deliveryAddress'] as String?)?.isNotEmpty ?? false)
        _buildInfoRow('收货地址', (order['deliveryAddress'] as String?) ?? ''),
      if ((order['remark'] as String?)?.isNotEmpty ?? false)
        _buildInfoRow('备注', (order['remark'] as String?) ?? ''),
    ]);
  }

  Widget _buildSection(String title, List<Widget> rows) {
    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: kTextPrimary),
          ),
          const SizedBox(height: 8),
          ...rows,
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style:
                  const TextStyle(fontSize: 13, color: kTextSecondary)),
          const SizedBox(width: 20),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                  fontSize: 13, color: kTextPrimary),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- 物料明细 ----------
  Widget _buildDetailCard() {
    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '物料明细',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: kTextPrimary),
              ),
              Text(
                '（${_detailList.length}）',
                style: const TextStyle(
                    fontSize: 13, color: kTextSecondary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_detailList.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text('暂无物料明细',
                    style: TextStyle(
                        fontSize: 13, color: kTextSecondary)),
              ),
            )
          else
            ..._detailList.asMap().entries.map(
                (e) => _buildDetailItem(e.key, e.value)),
        ],
      ),
    );
  }

  Widget _buildDetailItem(int index, Map<String, dynamic> item) {
    final isLast = index == _detailList.length - 1;
    final materialName = (item['materialName'] as String?) ?? '-';
    final materialCode = (item['materialCode'] as String?) ?? '';
    final specification = (item['specification'] as String?) ?? '';
    final orderQuantity = (item['orderQuantity'] as num?)?.toDouble() ?? 0;
    final receivedQuantity =
        (item['receivedQuantity'] as num?)?.toDouble() ?? 0;
    // 「待到」= 采购数量 − 已到数量（待收），不能用 pendingQuantity：
    // 该字段是待发数量，提交送货单时已扣减，发货后仓库未收货时会被显示成 0
    final pendingQuantity = orderQuantity > receivedQuantity
        ? orderQuantity - receivedQuantity
        : 0.0;
    final unit = (item['unit'] as String?) ?? '';
    final unitPrice = (item['unitPrice'] as num?)?.toDouble() ?? 0;
    // 行金额取后端权威键 amount（common/model.PurchaseOrderItem），旧键名 totalPrice 后端从未返回
    final totalPrice = (item['amount'] as num?)?.toDouble() ??
        (item['totalPrice'] as num?)?.toDouble() ??
        0;
    final dsText = item['_deliveryStatusText'] ?? '未到货';
    final dsType = item['_deliveryStatusType'] ?? 'pending';

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(
                bottom: BorderSide(
                    color: kDividerColor.withOpacity(0.5),
                    width: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  materialName,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: kTextPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _statusColor(dsType).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  dsText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _statusColor(dsType),
                  ),
                ),
              ),
            ],
          ),
          if (materialCode.isNotEmpty || specification.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (materialCode.isNotEmpty) '编码：$materialCode',
                if (specification.isNotEmpty) '规格：$specification',
              ].join('  '),
              style: const TextStyle(
                  fontSize: 12, color: kTextSecondary),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              _buildQtyBlock('采购',
                  '${orderQuantity.toStringAsFixed(orderQuantity == orderQuantity.roundToDouble() ? 0 : 2)} $unit'),
              const Spacer(),
              _buildQtyBlock('已到',
                  '${receivedQuantity.toStringAsFixed(receivedQuantity == receivedQuantity.roundToDouble() ? 0 : 2)} $unit',
                  color: kSuccessColor),
              const Spacer(),
              _buildQtyBlock('待到',
                  '${pendingQuantity.toStringAsFixed(pendingQuantity == pendingQuantity.roundToDouble() ? 0 : 2)} $unit',
                  color: kWarningColor),
            ],
          ),
          if (unitPrice > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '单价 ¥${unitPrice.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontSize: 12, color: kTextSecondary),
                ),
                const Spacer(),
                Text(
                  '小计 ¥${totalPrice.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQtyBlock(String label, String value, {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style:
                const TextStyle(fontSize: 11, color: kTextTertiary)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color ?? kTextPrimary,
          ),
        ),
      ],
    );
  }
}
