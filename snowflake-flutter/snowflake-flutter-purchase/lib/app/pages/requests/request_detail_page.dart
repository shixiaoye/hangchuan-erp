import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/purchase_api.dart';

/// 采购申请详情 — 复刻小程序 purchase-request/detail.vue
class RequestDetailPage extends StatefulWidget {
  final int id;

  const RequestDetailPage({super.key, required this.id});

  @override
  State<RequestDetailPage> createState() => _RequestDetailPageState();
}

class _RequestDetailPageState extends State<RequestDetailPage> {
  bool _loading = true;
  Map<String, dynamic>? _request;
  final List<Map<String, dynamic>> _items = [];

  static const _statusNames = {
    '0': '待审核',
    '1': '已审核',
    '2': '已驳回',
    '3': '已转单',
  };

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final res = await PurchaseApi.requestDetail(widget.id);
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _request = res.data;
          _items
            ..clear()
            ..addAll((res.data!['detailList'] as List<dynamic>? ?? [])
                .map((e) => e as Map<String, dynamic>));
        });
      } else if (mounted) {
        _showError(res.msg ?? '加载失败');
      }
    } catch (e) {
      if (mounted) _showError('网络请求失败');
      debugPrint('申请详情-加载失败: $e');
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
        return kSuccessColor;
      case '2':
        return kErrorColor;
      case '3':
        return kInfoColor;
      default:
        return kWarningColor;
    }
  }

  String priorityName(dynamic priority) {
    switch ('${priority ?? ''}') {
      case '1':
        return '紧急';
      case '2':
        return '重要';
      default:
        return '一般';
    }
  }

  Color priorityColor(dynamic priority) {
    switch ('${priority ?? ''}') {
      case '1':
        return kErrorColor;
      case '2':
        return kWarningColor;
      default:
        return kTextSecondary;
    }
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
      appBar: const NavBar(title: '采购申请详情'),
      // 已审核状态显示「拆单分配供应商」入口
      bottomNavigationBar: _request != null && '${_request!['status']}' == '1'
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.92),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, -4)),
                  ],
                ),
                child: GestureDetector(
                  onTap: () async {
                    await context.push('/requests/${widget.id}/split');
                    // 返回后刷新（拆单后状态可能变为已转单）
                    if (mounted) _loadData();
                  },
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF007AFF), Color(0xFF00C7BE)]),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(color: const Color(0xFF00C7BE).withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 4)),
                      ],
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.call_split, size: 18, color: Colors.white),
                        SizedBox(width: 6),
                        Text(
                          '拆单分配供应商',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _request == null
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
                        _buildBaseInfoCard(),
                        const SizedBox(height: 16),
                        _buildItemsCard(),
                        _buildReviewCard(),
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
          const Text('📝', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          const Text('申请单加载失败', style: TextStyle(fontSize: 14, color: kTextSecondary)),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _loadData, child: const Text('重试')),
        ],
      ),
    );
  }

  // ========== 头部：单号 + 状态 ==========
  Widget _buildHeaderCard() {
    final req = _request!;
    final status = '${req['status']}';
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
                  req['requestNo']?.toString() ?? '#${req['id']}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  '申请时间：${_formatTime(req['applicationDate'] ?? req['createTime'])}',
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
  Widget _buildBaseInfoCard() {
    final req = _request!;
    final priority = req['priority'];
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
          _buildInfoRow('申请编号', req['requestNo']?.toString() ?? '-'),
          _buildInfoRow('生产订单', req['productionOrderNo']?.toString() ?? '-'),
          _buildInfoRow('申请人', (req['applicantName'] ?? req['createBy'] ?? '-').toString()),
          _buildInfoRow('申请时间', _formatTime(req['applicationDate'] ?? req['createTime'])),
          _buildInfoRow('优先级', priorityName(priority)),
          _buildInfoRow('预估金额', '¥${((req['estimatedAmount'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)}', highlight: true),
          if ((req['remark']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0x0F007AFF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '备注：${req['remark']}',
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

  // ========== 申请明细 ==========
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
                '申请明细',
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
                child: Text('暂无申请明细', style: TextStyle(fontSize: 13, color: kTextSecondary)),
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
                if ((item['materialCode']?.toString() ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '编码：${item['materialCode']}',
                    style: const TextStyle(fontSize: 11, color: kTextSecondary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          // 数量
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${item['requiredQuantity'] ?? item['requestQuantity'] ?? '0'} ${item['unit'] ?? ''}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ========== 审核信息 ==========
  Widget _buildReviewCard() {
    final req = _request!;
    final reviewerName = req['reviewerName']?.toString() ?? '';
    final reviewTime = _formatTime(req['reviewTime']);
    final reviewRemark = req['reviewRemark']?.toString() ?? '';

    // 无审核信息则不展示
    if (reviewerName.isEmpty && reviewRemark.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '审核信息',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(height: 12),
          _buildInfoRow('审核人', reviewerName.isEmpty ? '-' : reviewerName),
          _buildInfoRow('审核时间', reviewTime),
          if (reviewRemark.isNotEmpty) _buildInfoRow('审核意见', reviewRemark),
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
