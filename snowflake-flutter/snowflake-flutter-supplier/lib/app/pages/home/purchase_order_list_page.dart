import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/date_format.dart';
import '../../api/supplier_api.dart';

/// 采购订单列表页（对齐小程序 pkgSupplierPortal/purchase-order-list）
class PurchaseOrderListPage extends StatefulWidget {
  final String? status;

  const PurchaseOrderListPage({super.key, this.status});

  @override
  State<PurchaseOrderListPage> createState() => _PurchaseOrderListPageState();
}

class _PurchaseOrderListPageState extends State<PurchaseOrderListPage> {
  // 状态筛选
  static const _statusOptions = [
    ('', '全部'),
    ('1', '待发货'),
    ('3', '待收货'),
    ('4', '部分到货'),
    ('5', '全部到货'),
    ('6', '已完成'),
  ];

  // 状态映射（1-待发货 3-待收货 4-部分到货 5-全部到货 6-已完成）
  static const _statusMap = {
    '1': ('待发货', 'waiting'),
    '3': ('待收货', 'waiting'),
    '4': ('部分到货', 'partial'),
    '5': ('全部到货', 'received'),
    '6': ('已完成', 'complete'),
  };

  String _currentStatus = '';

  // 列表数据
  List<Map<String, dynamic>> _list = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const _pageSize = 10;

  @override
  void initState() {
    super.initState();
    _currentStatus = widget.status ?? '';
    _loadList(reset: true);
  }

  void _onStatusChange(String value) {
    if (_currentStatus == value) return;
    setState(() => _currentStatus = value);
    _loadList(reset: true);
  }

  Future<void> _loadList({bool reset = false}) async {
    if (_loading) return;
    if (reset) {
      _pageNum = 1;
      _hasMore = true;
    }
    setState(() => _loading = true);

    try {
      final res = await SupplierApi.getMyPurchaseOrderList(
        pageNum: _pageNum,
        pageSize: _pageSize,
        status: _currentStatus.isEmpty ? null : _currentStatus,
      );
      if (!mounted) return;

      final data = res.data;
      final rows =
          (data is Map<String, dynamic> ? data['rows'] : null) as List?;
      final source = (rows ?? [])
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      final newList = source.map((item) => _formatItem(item)).toList();

      setState(() {
        _list = reset ? newList : [..._list, ...newList];
        _hasMore = source.length >= _pageSize;
        _pageNum += 1;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      _showToast('加载失败', type: AppToastType.error);
      setState(() => _loading = false);
    }
  }

  /// 格式化卡片字段
  Map<String, dynamic> _formatItem(Map<String, dynamic> item) {
    final status = item['status']?.toString() ?? '';
    final statusInfo = _statusMap[status] ?? ('处理中', 'default');
    // 只有还有待发数量时才允许发货：待收货(3)/部分到货(4) 可能已经发完，
    // 不能再因为状态本身把「去发货」放出来（与详情页 _canDeliver 同口径）
    final pendingQty = (item['pendingQuantity'] as num?)?.toDouble() ?? 0;
    final canDeliver =
        (status == '1' || status == '3' || status == '4') &&
            pendingQty > 0;
    return {
      ...item,
      '_statusText': statusInfo.$1,
      '_statusType': statusInfo.$2,
      '_canDeliver': canDeliver,
    };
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

  /// 订单类型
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

  /// 跳转详情；返回后刷新列表（详情页可能已提交发货）
  Future<void> _goToDetail(Map<String, dynamic> item) async {
    final id = item['id'];
    if (id == null) return;
    await context.push('/purchase-order-detail?id=$id');
    if (mounted) _loadList(reset: true);
  }

  /// 直接发货（跳转出货单提交页，预填订单ID）；返回后刷新列表（可能已提交发货）
  Future<void> _goToDelivery(Map<String, dynamic> item) async {
    final id = item['id'];
    if (id == null) return;
    final orderNo = (item['orderNo'] as String?) ?? '';
    await context.push(
        '/submit-outbound?purchaseOrderId=$id&purchaseOrderNo=${Uri.encodeComponent(orderNo)}');
    if (mounted) _loadList(reset: true);
  }

  void _showToast(String msg, {AppToastType type = AppToastType.info}) {
    if (!mounted) return;
    AppToast.show(context, msg, type: type);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: Column(
        children: [
          const NavBar(title: '采购订单', showBack: false),
          // 状态筛选栏
          _buildFilterBar(),
          // 列表
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                await _loadList(reset: true);
              },
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                // 底部避让 Dock：滚动到底最后信息不被遮挡
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 140),
                itemCount: _list.length + (_hasMore || _list.isEmpty ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index >= _list.length) {
                    // 空数据：展示暂无数据占位（居中）
                    if (_list.isEmpty && !_loading) {
                      return _buildEmptyState();
                    }
                    // 触底自动加载更多
                    if (!_loading && _hasMore) {
                      Future.microtask(() => _loadList());
                    }
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: _loading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2),
                              )
                            : _list.isEmpty
                                ? const SizedBox.shrink()
                                : const Text('没有更多了',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: kTextTertiary)),
                      ),
                    );
                  }
                  final item = _list[index];
                  return _buildOrderCard(item);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 空数据占位：撑满列表可视区域，提示居中于屏幕
  Widget _buildEmptyState() {
    final viewH = MediaQuery.of(context).size.height;
    // 列表区域高度 = 屏高 - NavBar(状态栏+44) - 筛选栏(56) - 列表顶部留白(12)
    final listH =
        (viewH - MediaQuery.of(context).padding.top - 112).clamp(200.0, viewH);
    return SizedBox(
      height: listH,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Text('📋', style: TextStyle(fontSize: 48)),
            SizedBox(height: 12),
            Text('暂无采购订单数据',
                style: TextStyle(fontSize: 14, color: kTextSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      // 状态筛选栏高度（略高于导航栏，为胶囊留出上下留白）
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _statusOptions.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final option = _statusOptions[index];
          final active = _currentStatus == option.$1;
          return GestureDetector(
            onTap: () => _onStatusChange(option.$1),
            child: Align(
              // 胶囊固定高度并垂直居中
              alignment: Alignment.center,
              child: Container(
                height: 36,
                alignment: Alignment.center,
                constraints: const BoxConstraints(minWidth: 72),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: active ? kInfoColor : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: active
                        ? kInfoColor
                        : kBorderColor.withOpacity(0.6),
                    width: 0.5,
                  ),
                ),
                child: Text(
                  option.$2,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? Colors.white : kTextSecondary,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> item) {
    final orderNo = (item['orderNo'] as String?) ?? '';
    final statusText = item['_statusText'] ?? '';
    final statusType = item['_statusType'] ?? 'default';
    final canDeliver = item['_canDeliver'] == true;
    final createTime = (item['createTime'] as String?) ?? '';
    final totalAmount = (item['totalAmount'] as num?)?.toDouble() ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
        children: [
          // 头部：单号 + 状态
          InkWell(
            onTap: () => _goToDetail(item),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      orderNo,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: kTextPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _statusColor(statusType).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _statusColor(statusType),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // 信息区
          InkWell(
            onTap: () => _goToDetail(item),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  _buildInfoRow('订单类型', _orderTypeText(item['orderType'])),
                  _buildInfoRow('下单日期',
                      formatBizTime(item['orderDate'], isDate: true)),
                  _buildInfoRow('期望交付',
                      formatBizTime(item['expectedDeliveryDate'], isDate: true)),
                  _buildInfoRow(
                    '订单总额',
                    '¥${totalAmount.toStringAsFixed(2)}',
                    valueColor: kErrorColor,
                    valueBold: true,
                  ),
                ],
              ),
            ),
          ),
          // 底部：时间 + 操作
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    formatBizTime(createTime),
                    style: const TextStyle(
                        fontSize: 11, color: kTextTertiary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: () => _goToDetail(item),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: kBorderColor.withOpacity(0.6),
                          width: 0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('查看详情',
                        style: TextStyle(
                            fontSize: 12, color: kTextSecondary)),
                  ),
                ),
                if (canDeliver) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _goToDelivery(item),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: kInfoColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text('去发货',
                          style: TextStyle(
                              fontSize: 12,
                              color: Colors.white,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value,
      {Color? valueColor, bool valueBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(label,
              style: const TextStyle(fontSize: 13, color: kTextSecondary)),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              color: valueColor ?? kTextPrimary,
              fontWeight: valueBold ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}
