import 'package:flutter/material.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/empty_state.dart';
import '../../api/purchase_api.dart';
import '../../../common/components/app_toast.dart';

/// 管理端：采购审核（采购申请审核 + 采购订单审核）
/// 申请：status 0=待审核 1=已审核 2=已驳回 3=已转单
/// 订单：status 0=待审核 1=已审核 2=已驳回 3=执行中 ...
class PurchaseReviewPage extends StatefulWidget {
  const PurchaseReviewPage({super.key});

  @override
  State<PurchaseReviewPage> createState() => _PurchaseReviewPageState();
}

class _PurchaseReviewPageState extends State<PurchaseReviewPage> {
  final _reqScroll = ScrollController();
  final _ordScroll = ScrollController();
  int _subTab = 0; // 0=采购申请 1=采购订单

  // 申请列表状态
  final List<dynamic> _requests = [];
  int _reqPage = 1;
  bool _reqHasMore = true;
  bool _reqLoading = false;
  String? _reqStatus; // 筛选：null=全部 0=待审核 1=已审核 2=已驳回

  // 订单列表状态
  final List<dynamic> _orders = [];
  int _ordPage = 1;
  bool _ordHasMore = true;
  bool _ordLoading = false;
  String? _ordStatus;

  static const _reqStatusTabs = [
    {'value': null, 'name': '全部'},
    {'value': '0', 'name': '待审核'},
    {'value': '1', 'name': '已审核'},
    {'value': '2', 'name': '已驳回'},
  ];

  static const _ordStatusTabs = [
    {'value': null, 'name': '全部'},
    {'value': '0', 'name': '待审核'},
    {'value': '1', 'name': '已审核'},
    {'value': '2', 'name': '已驳回'},
  ];

  @override
  void initState() {
    super.initState();
    _reqScroll.addListener(() => _onScroll(_reqScroll, false));
    _ordScroll.addListener(() => _onScroll(_ordScroll, true));
    _loadRequests(refresh: true);
    _loadOrders(refresh: true);
  }

  @override
  void dispose() {
    _reqScroll.dispose();
    _ordScroll.dispose();
    super.dispose();
  }

  void _onScroll(ScrollController controller, bool isOrder) {
    if (controller.position.pixels >=
        controller.position.maxScrollExtent - 200) {
      if (isOrder) {
        _loadOrders(refresh: false);
      } else {
        _loadRequests(refresh: false);
      }
    }
  }

  Future<void> _loadRequests({required bool refresh}) async {
    if (_reqLoading) return;
    if (!refresh && !_reqHasMore) return;
    _reqLoading = true;
    if (refresh) setState(() {});

    final res = await PurchaseApi.requestList(
      pageNum: refresh ? 1 : _reqPage + 1,
      pageSize: 20,
      status: _reqStatus,
    );
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      final rows = res.data!['rows'];
      final total = res.data!['total'];
      setState(() {
        final newRows = rows is List ? rows : <dynamic>[];
        if (refresh) _requests.clear();
        _requests.addAll(newRows);
        _reqPage = refresh ? 1 : _reqPage + 1;
        _reqHasMore = _requests.length < (total is num ? total.toInt() : 0);
      });
    } else {
      AppToast.show(context, res.msg ?? '加载失败', type: AppToastType.error);
    }
    _reqLoading = false;
  }

  Future<void> _loadOrders({required bool refresh}) async {
    if (_ordLoading) return;
    if (!refresh && !_ordHasMore) return;
    _ordLoading = true;
    if (refresh) setState(() {});

    final res = await PurchaseApi.orderList(
      pageNum: refresh ? 1 : _ordPage + 1,
      pageSize: 20,
      status: _ordStatus,
    );
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      final rows = res.data!['rows'];
      final total = res.data!['total'];
      setState(() {
        final newRows = rows is List ? rows : <dynamic>[];
        if (refresh) _orders.clear();
        _orders.addAll(newRows);
        _ordPage = refresh ? 1 : _ordPage + 1;
        _ordHasMore = _orders.length < (total is num ? total.toInt() : 0);
      });
    } else {
      AppToast.show(context, res.msg ?? '加载失败', type: AppToastType.error);
    }
    _ordLoading = false;
  }

  // ===== 审核操作 =====

  /// 通过确认弹窗
  Future<void> _confirmApprove({
    required String type,
    required int id,
    required String no,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认通过'),
        content: Text('确定通过「$no」的审核？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: kSuccessColor),
            child: const Text('通过'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final res = type == 'request'
        ? await PurchaseApi.reviewRequest(id, '1', '')
        : await PurchaseApi.approveOrder(id);
    if (!mounted) return;
    if (res.isSuccess) {
      AppToast.show(context, '已通过');
      type == 'request'
          ? _loadRequests(refresh: true)
          : _loadOrders(refresh: true);
    } else {
      AppToast.show(context, res.msg ?? '操作失败', type: AppToastType.error);
    }
  }

  /// 驳回弹窗（必填原因）
  Future<void> _reject({
    required String type,
    required int id,
    required String no,
  }) async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('驳回原因'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          maxLength: 200,
          decoration: const InputDecoration(
            hintText: '请填写驳回原因（必填）',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: kErrorColor),
            child: const Text('确认驳回'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final remark = controller.text.trim();
    if (remark.isEmpty) {
      AppToast.show(context, '驳回必须填写原因');
      return;
    }

    final res = type == 'request'
        ? await PurchaseApi.reviewRequest(id, '2', remark)
        : await PurchaseApi.rejectOrder(id, remark);
    if (!mounted) return;
    if (res.isSuccess) {
      AppToast.show(context, '已驳回');
      type == 'request'
          ? _loadRequests(refresh: true)
          : _loadOrders(refresh: true);
    } else {
      AppToast.show(context, res.msg ?? '操作失败', type: AppToastType.error);
    }
  }

  // ===== 展示 =====

  String _reqStatusLabel(String status) {
    switch (status) {
      case '0': return '待审核';
      case '1': return '已审核';
      case '2': return '已驳回';
      case '3': return '已转单';
      default: return '未知';
    }
  }

  String _ordStatusLabel(String status) {
    switch (status) {
      case '0': return '待审核';
      case '1': return '已审核';
      case '2': return '已驳回';
      case '3': return '执行中';
      case '4': return '部分到货';
      case '5': return '全部到货';
      case '6': return '已完成';
      case '9': return '已取消';
      default: return '未知';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case '0': return kWarningColor;
      case '1': return kSuccessColor;
      case '2': return kErrorColor;
      default: return kTextSecondary;
    }
  }

  String _priLabel(String p) {
    switch (p) {
      case '0': return '一般';
      case '1': return '紧急';
      case '2': return '重要';
      default: return '';
    }
  }

  /// 时间字段安全截取（可空，避免 RangeError）
  String _date(dynamic v) {
    final s = v is String ? v : '';
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  String _money(dynamic v) {
    final n = v is num ? v.toDouble() : 0.0;
    if (n >= 10000) return '${(n / 10000).toStringAsFixed(1)}万';
    return n.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('采购审核'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          TextButton(
            onPressed: () {
              if (_subTab == 0) {
                _loadRequests(refresh: true);
              } else {
                _loadOrders(refresh: true);
              }
            },
            child: const Text('刷新'),
          ),
        ],
      ),
      body: Column(
        children: [
          // 子 Tab：采购申请 / 采购订单
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(
              children: [
                for (final (i, name) in ['采购申请', '采购订单'].indexed)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _subTab = i),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _subTab == i
                              ? kPrimaryColor.withOpacity(0.12)
                              : kBackgroundColor,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          name,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: _subTab == i
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: _subTab == i
                                ? kPrimaryColor
                                : kTextSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // 状态筛选
          Container(
            color: Colors.white,
            padding: const EdgeInsets.only(bottom: 8),
            child: SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final tab in _subTab == 0
                      ? _reqStatusTabs
                      : _ordStatusTabs)
                    _statusChip(tab),
                ],
              ),
            ),
          ),
          // 列表
          Expanded(
            child: _subTab == 0
                ? _buildRequestList()
                : _buildOrderList(),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(Map<String, dynamic> tab) {
    final value = tab['value'] as String?;
    final selected = _subTab == 0 ? _reqStatus == value : _ordStatus == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () {
          if (_subTab == 0) {
            setState(() => _reqStatus = value);
            _loadRequests(refresh: true);
          } else {
            setState(() => _ordStatus = value);
            _loadOrders(refresh: true);
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? kPrimaryColor.withOpacity(0.12) : kBackgroundColor,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Center(
            child: Text(
              tab['name'] as String,
              style: TextStyle(
                fontSize: 13,
                color: selected ? kPrimaryColor : kTextSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRequestList() {
    return RefreshIndicator(
      onRefresh: () => _loadRequests(refresh: true),
      child: _requests.isEmpty
          ? ListView(children: const [
              SizedBox(height: 120),
              EmptyState(message: '暂无采购申请'),
            ])
          : ListView.builder(
              controller: _reqScroll,
              physics: const AlwaysScrollableScrollPhysics(),
              // 底部预留 Dock 悬浮导航高度（82+12+余量），避免最后一条被遮挡
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
              itemCount: _requests.length + (_reqHasMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= _requests.length) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                return _buildRequestCard(_requests[index]);
              },
            ),
    );
  }

  Widget _buildRequestCard(Map<String, dynamic> r) {
    final id = r['id'] as int? ?? 0;
    final status = (r['status'] as String? ?? '0');
    final pending = status == '0';
    final statusColor = _statusColor(status);
    final no = r['requestNo'] as String? ?? '';
    final priority = (r['priority'] as String? ?? '2');
    final priColor = priority == '1'
        ? kErrorColor
        : (priority == '2' ? kWarningColor : kTextSecondary);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(no,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              if (priority.isNotEmpty) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: priColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(_priLabel(priority),
                      style: TextStyle(fontSize: 11, color: priColor)),
                ),
                const SizedBox(width: 6),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(_reqStatusLabel(status),
                    style: TextStyle(fontSize: 11, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '申请人：${r['applicantName'] as String? ?? ''}'
            '${(r['department'] as String? ?? '').isNotEmpty ? ' · ${r['department']}' : ''}',
            style: const TextStyle(fontSize: 12, color: kTextSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            'BOM：${r['bomNo'] as String? ?? '-'}',
            style: const TextStyle(fontSize: 12, color: kTextSecondary),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${r['totalItems'] ?? 0} 项 / ${r['totalQuantity'] ?? 0} 数量',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ),
              Text('预估 ¥${_money(r['estimatedAmount'])}',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: kTextPrimary)),
            ],
          ),
          const SizedBox(height: 4),
          Text('申请日期：${_date(r['applicationDate'])}',
              style: const TextStyle(fontSize: 12, color: kTextTertiary)),
          if (pending) ...[
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _reject(type: 'request', id: id, no: no),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kErrorColor,
                      side: const BorderSide(color: kErrorColor),
                      minimumSize: const Size(0, 36),
                    ),
                    child: const Text('驳回'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () =>
                        _confirmApprove(type: 'request', id: id, no: no),
                    style: FilledButton.styleFrom(
                      backgroundColor: kSuccessColor,
                      minimumSize: const Size(0, 36),
                    ),
                    child: const Text('通过'),
                  ),
                ),
              ],
            ),
          ] else
            const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildOrderList() {
    return RefreshIndicator(
      onRefresh: () => _loadOrders(refresh: true),
      child: _orders.isEmpty
          ? ListView(children: const [
              SizedBox(height: 120),
              EmptyState(message: '暂无采购订单'),
            ])
          : ListView.builder(
              controller: _ordScroll,
              physics: const AlwaysScrollableScrollPhysics(),
              // 底部预留 Dock 悬浮导航高度（82+12+余量），避免最后一条被遮挡
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
              itemCount: _orders.length + (_ordHasMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= _orders.length) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                return _buildOrderCard(_orders[index]);
              },
            ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> o) {
    final id = o['id'] as int? ?? 0;
    final status = (o['status'] as String? ?? '0');
    final pending = status == '0';
    final statusColor = _statusColor(status);
    final no = o['orderNo'] as String? ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(no,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(_ordStatusLabel(status),
                    style: TextStyle(fontSize: 11, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('供应商：${o['supplierName'] as String? ?? ''}',
              style: const TextStyle(fontSize: 12, color: kTextSecondary)),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text('下单日期：${_date(o['orderDate'])}',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary)),
              ),
              Text('¥${_money(o['totalAmount'])}',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: kTextPrimary)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '预计交货：${_date(o['expectedDeliveryDate']).isEmpty ? '-' : _date(o['expectedDeliveryDate'])}',
            style: const TextStyle(fontSize: 12, color: kTextTertiary),
          ),
          if (pending) ...[
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _reject(type: 'order', id: id, no: no),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kErrorColor,
                      side: const BorderSide(color: kErrorColor),
                      minimumSize: const Size(0, 36),
                    ),
                    child: const Text('驳回'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _confirmApprove(type: 'order', id: id, no: no),
                    style: FilledButton.styleFrom(
                      backgroundColor: kSuccessColor,
                      minimumSize: const Size(0, 36),
                    ),
                    child: const Text('通过'),
                  ),
                ),
              ],
            ),
          ] else
            const SizedBox(height: 4),
        ],
      ),
    );
  }
}
