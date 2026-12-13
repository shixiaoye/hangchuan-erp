import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/shipping_api.dart';
import '../../providers/tab_provider.dart';
import '../../../common/components/app_toast.dart';

/// 发货单详情 — 基本信息 + 车辆信息 + 构件明细 + 确认/取消
class ShippingDetailPage extends StatefulWidget {
  final int id;

  const ShippingDetailPage({super.key, required this.id});

  @override
  State<ShippingDetailPage> createState() => _ShippingDetailPageState();
}

class _ShippingDetailPageState extends State<ShippingDetailPage> {
  Map<String, dynamic>? _row;
  bool _loading = true;
  bool _actionLoading = false;

  static const _statusNames = {
    '0': '待发货',
    '1': '已发货',
    '9': '已取消',
  };

  String get _statusLabel => _statusNames['${_row?['status']}'] ?? '未知';

  Color _statusColor(String status) {
    switch (status) {
      case '1':
        return kSuccessColor;
      case '9':
        return kTextTertiary;
      default:
        return kWarningColor;
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await ShippingApi.get(widget.id);
    if (mounted) {
      setState(() {
        _row = res.isSuccess ? res.data : null;
        _loading = false;
      });
    }
  }

  Future<void> _confirm() async {
    final ok = await _showConfirm('确认发货', '确认后将记录发货人与发货时间，完成本次装车发货？');
    if (!ok) return;
    setState(() => _actionLoading = true);
    final res = await ShippingApi.confirm(widget.id);
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res.isSuccess) {
      _toast('已确认发货');
      // 状态变更后通知工作台/列表刷新，返回时直接看到最新数据
      context.read<TabRefreshNotifier>().triggerRefresh();
      await _load();
    } else {
      _toast(res.msg ?? '操作失败');
    }
  }

  Future<void> _cancel() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('取消发货单'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('取消后该发货单作废，是否确认？'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(hintText: '取消原因（可选）'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定', style: TextStyle(color: kErrorColor))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _actionLoading = true);
    final res = await ShippingApi.cancel(widget.id, reason: controller.text.trim());
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res.isSuccess) {
      _toast('已取消');
      context.read<TabRefreshNotifier>().triggerRefresh();
      await _load();
    } else {
      _toast(res.msg ?? '操作失败');
    }
  }

  Future<bool> _showConfirm(String title, String content) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定')),
        ],
      ),
    );
    return r == true;
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_row == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        body: const Center(child: Text('发货单不存在', style: TextStyle(fontSize: 14, color: kTextSecondary))),
      );
    }
    final row = _row!;
    final status = '${row['status']}';
    final color = _statusColor(status);
    final details = (row['detailList'] as List<dynamic>?)?.map((e) => e as Map<String, dynamic>).toList() ?? [];

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            SizedBox(height: MediaQuery.of(context).padding.top + 4),
            _buildHeader(row, color),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 200),
                // 卡片必须撑满内容区：备注卡只有文字，默认居中对齐会按文字宽度收缩，
                // 与其它带 Row/表格的卡片宽度不一致。
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildBasicCard(row),
                    const SizedBox(height: 14),
                    _buildVehicleCard(row),
                    const SizedBox(height: 14),
                    _buildDetailCard(row, details),
                    if ((row['remark'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _buildRemarkCard(row),
                    ],
                  ],
                ),
              ),
            ),
            if (status == '0') _buildActionBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(Map<String, dynamic> row, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => context.pop(),
            child: const Icon(Icons.arrow_back_ios_new, size: 20, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              row['shippingNo']?.toString() ?? '',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
            child: Text(_statusLabel, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color)),
          ),
        ],
      ),
    );
  }

  Widget _buildBasicCard(Map<String, dynamic> row) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _infoRow('生产订单', row['productionOrderNo']?.toString() ?? '-'),
          _infoRow('项目', row['projectName']?.toString() ?? '-'),
          _infoRow('产品', row['productName']?.toString() ?? '-'),
          _infoRow('收货客户', row['customerName']?.toString() ?? '-'),
          _infoRow('收货地址', row['deliveryAddress']?.toString() ?? '-'),
          _infoRow('合同号', row['contractNo']?.toString() ?? '-'),
          _infoRow('发货仓库', row['warehouseName']?.toString() ?? '-'),
        ],
      ),
    );
  }

  Widget _buildVehicleCard(Map<String, dynamic> row) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('车辆信息', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
          const SizedBox(height: 10),
          Row(
            children: [
              _kv('车牌号', row['licensePlate']?.toString() ?? '-'),
              _kv('司机', row['driverName']?.toString() ?? '-'),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _kv('司机电话', row['driverPhone']?.toString() ?? '-'),
              _kv('发货日期', _formatDate(row['deliveryDate']) ?? _formatDate(row['createTime']) ?? '-'),
            ],
          ),
          if ((row['outboundPersonName'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 8),
            _infoRow('发货人', '${row['outboundPersonName']}${(row['outboundTime'] ?? '') != '' ? ' · ${_formatDateTime(row['outboundTime'])}' : ''}'),
          ],
        ],
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: kTextSecondary)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 14, fontWeight: label == '车牌号' ? FontWeight.w600 : FontWeight.w400, color: Color(0xFF1C1C1E))),
        ],
      ),
    );
  }

  Widget _buildDetailCard(Map<String, dynamic> row, List<Map<String, dynamic>> details) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('发货构件明细', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
          const SizedBox(height: 10),
          if (details.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('暂无明细', style: TextStyle(fontSize: 14, color: kTextSecondary))),
            )
          else
            Column(
              children: [
                for (final d in details) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x0A000000), width: 0.5))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                d['componentCode']?.toString() ?? '-',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                              ),
                            ),
                            Text('${d['shipQty'] ?? 0} ${d['unit'] ?? ''}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${d['materialName'] ?? ''}${(d['spec'] ?? '').toString().isNotEmpty ? ' · ${d['spec']}' : ''}',
                          style: const TextStyle(fontSize: 12, color: kTextSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '单重 ${d['unitWeight'] ?? 0} kg · 预估 ${(d['weightTon'] ?? 0).toStringAsFixed(2)} 吨',
                          style: const TextStyle(fontSize: 12, color: kTextSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('合计 ${row['totalQuantity'] ?? 0} 件', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
                    Text('${(row['totalWeightTon'] ?? 0).toStringAsFixed(2)} 吨', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kPrimaryColor)),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildRemarkCard(Map<String, dynamic> row) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('备注', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
          const SizedBox(height: 8),
          Text(row['remark']?.toString() ?? '-', style: const TextStyle(fontSize: 14, color: Color(0xFF1C1C1E))),
        ],
      ),
    );
  }

  Widget _buildActionBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -2))],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 46,
                child: OutlinedButton(
                  onPressed: _actionLoading ? null : _cancel,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kErrorColor,
                    side: const BorderSide(color: kErrorColor, width: 0.8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('取消发货单'),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 46,
                child: ElevatedButton(
                  onPressed: _actionLoading ? null : _confirm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kSuccessColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('确认发货', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _formatDate(dynamic v) {
    if (v == null) return null;
    final s = v.toString();
    if (s.length >= 10) return s.substring(0, 10);
    return s;
  }

  String _formatDateTime(dynamic v) {
    if (v == null) return '';
    final s = v.toString();
    if (s.length >= 19) return s.substring(0, 19).replaceAll('T', ' ');
    return s;
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 76, child: Text(label, style: const TextStyle(fontSize: 13, color: kTextSecondary))),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 13, color: Color(0xFF1C1C1E))),
          ),
        ],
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
}
