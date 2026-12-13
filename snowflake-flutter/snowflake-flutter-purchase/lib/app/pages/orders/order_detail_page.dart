import 'package:flutter/material.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/purchase_api.dart';

/// 采购订单详情 — 复刻小程序 purchase-order/detail.vue
class OrderDetailPage extends StatefulWidget {
  final int id;

  const OrderDetailPage({super.key, required this.id});

  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage> {
  bool _loading = true;
  Map<String, dynamic>? _order;
  final List<Map<String, dynamic>> _items = [];
  final List<Map<String, dynamic>> _logs = [];

  static const _statusNames = {
    '0': '待审核',
    '1': '已审核',
    '2': '已驳回',
    '3': '执行中',
    '4': '部分到货',
    '5': '全部到货',
    '6': '已完成',
    '9': '已取消',
  };

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final res = await PurchaseApi.orderDetail(widget.id);
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _order = res.data;
          _items
            ..clear()
            ..addAll((res.data!['detailList'] as List<dynamic>? ?? [])
                .map((e) => e as Map<String, dynamic>));
          _logs
            ..clear()
            ..addAll((res.data!['logs'] as List<dynamic>? ?? [])
                .map((e) => e as Map<String, dynamic>));
        });
      } else if (mounted) {
        _showError(res.msg ?? '加载失败');
      }
    } catch (e) {
      if (mounted) _showError('网络请求失败');
      debugPrint('订单详情-加载失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showError(String msg) {
    AppToast.show(context, msg, type: AppToastType.error);
  }

  String statusName(dynamic status) => _statusNames['${status ?? ''}'] ?? '未知';

  Color statusColor(String status) {
    switch (status) {
      case '1':
      case '5':
        return kSuccessColor;
      case '2':
        return kErrorColor;
      case '3':
        return kInfoColor;
      case '4':
        return kPurpleColor;
      case '6':
        return kSuccessColor;
      case '9':
        return kTextTertiary;
      default:
        return kWarningColor;
    }
  }

  String _formatAmount(dynamic amount) {
    final v = (amount as num?)?.toDouble() ?? 0;
    return v == 0 ? '¥0.00' : '¥${v.toStringAsFixed(2)}';
  }

  String _formatTime(dynamic time) {
    if (time == null) return '-';
    final s = time.toString();
    if (s.length >= 19) return s.substring(0, 19).replaceAll('T', ' ');
    return s;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: const NavBar(title: '采购订单详情'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _order == null
              ? _buildError()
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildHeaderCard(),
                        const SizedBox(height: 16),
                        _buildInfoCard(),
                        const SizedBox(height: 16),
                        _buildItemsCard(),
                        if (_logs.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _buildLogsCard(),
                        ],
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('📋', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          const Text('订单加载失败', style: TextStyle(fontSize: 14, color: kTextSecondary)),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _loadData, child: const Text('重试')),
        ],
      ),
    );
  }

  // ========== 头部：单号 + 状态 ==========
  Widget _buildHeaderCard() {
    final order = _order!;
    final status = '${order['status']}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  order['orderNo']?.toString() ?? '#${order['id']}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  '创建时间：${_formatTime(order['createTime'])}',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor(status).withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              statusName(status),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: statusColor(status)),
            ),
          ),
        ],
      ),
    );
  }

  // ========== 基本信息 ==========
  Widget _buildInfoCard() {
    final order = _order!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '基本信息',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(height: 12),
          _buildInfoRow('供应商', order['supplierName']?.toString() ?? '-'),
          _buildInfoRow('采购金额', _formatAmount(order['totalAmount']), highlight: true),
          _buildInfoRow('创建人', order['createBy']?.toString() ?? '-'),
          _buildInfoRow('创建时间', _formatTime(order['createTime'])),
          _buildInfoRow('预计到货', _formatTime(order['expectedDeliveryDate'])),
          if ((order['remark']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0x0F007AFF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '备注：${order['remark']}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF1C1C1E)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(label, style: const TextStyle(fontSize: 13, color: kTextSecondary)),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: highlight ? FontWeight.w600 : FontWeight.w400,
                color: highlight ? kWarningColor : Color(0xFF1C1C1E),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // ========== 采购明细 ==========
  Widget _buildItemsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '采购明细',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
              ),
              Text(
                '共 ${_items.length} 项',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('暂无采购明细', style: TextStyle(fontSize: 13, color: kTextSecondary)),
              ),
            )
          else
            for (var i = 0; i < _items.length; i++) ...[
              if (i > 0) const Divider(height: 0.5, color: Color(0x0A000000)),
              _buildItemRow(_items[i]),
            ],
        ],
      ),
    );
  }

  Widget _buildItemRow(Map<String, dynamic> item) {
    final spec = item['specification']?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          // 物料图标
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0x1A007AFF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(child: Text('📦', style: TextStyle(fontSize: 18))),
          ),
          const SizedBox(width: 12),
          // 物料信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['materialName']?.toString() ?? '未命名物料',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (spec.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    spec,
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          // 数量 + 单价
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${item['orderQuantity'] ?? '0'} ${item['unit'] ?? ''}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
              ),
              const SizedBox(height: 2),
              Text(
                '单价 ¥${((item['unitPrice'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ========== 操作日志 ==========
  Widget _buildLogsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '操作日志',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
              ),
              Text(
                '共 ${_logs.length} 条',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _logs.length; i++) ...[
            if (i > 0) const Divider(height: 0.5, color: Color(0x0A000000)),
            _buildLogRow(_logs[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildLogRow(Map<String, dynamic> log) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 时间轴圆点
          Container(
            margin: const EdgeInsets.only(top: 4),
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: kInfoColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        log['operationType']?.toString() ?? '操作',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      _formatTime(log['operationTime']),
                      style: const TextStyle(fontSize: 11, color: kTextSecondary),
                    ),
                  ],
                ),
                if ((log['operationContent']?.toString() ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    log['operationContent'].toString(),
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  '操作人：${log['operatorName']?.toString() ?? '-'}',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _glassDecoration() {
    return BoxDecoration(
      color: Colors.white.withOpacity(0.6),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
      boxShadow: [
        BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
      ],
    );
  }
}
