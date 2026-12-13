import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/date_format.dart';
import '../../api/supplier_api.dart';

/// 提交记录列表页（对齐小程序 pkgSupplierPortal/submit-history）
class SubmitHistoryPage extends StatefulWidget {
  final String? status;
  final String? statusList;
  final String? checkStatus;
  final String? replenishStatus;

  const SubmitHistoryPage({
    super.key,
    this.status,
    this.statusList,
    this.checkStatus,
    this.replenishStatus,
  });

  @override
  State<SubmitHistoryPage> createState() => _SubmitHistoryPageState();
}

class _SubmitHistoryPageState extends State<SubmitHistoryPage> {
  // 状态筛选
  static const _statusOptions = [
    ('', '全部'),
    ('waiting', '待收货'),
    ('received', '已收货'),
    ('discrepancy', '有差异'),
    ('replenish', '待补发'),
    ('rejected', '已驳回'),
    ('cancelled', '已取消'),
  ];

  String _currentStatus = '';

  // 列表数据
  List<Map<String, dynamic>> _list = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const _pageSize = 10;

  // 实际传给接口的筛选参数（区分 special status）
  String? _statusParam;
  String? _statusListParam;
  String? _checkStatusParam;
  String? _replenishStatusParam;

  @override
  void initState() {
    super.initState();
    // Go 状态机：0待确认→1已确认→2已审核→3已入库 / 4差异 / 9驳回
    // 从首页统计点击进入：statusList=0,1,2（待收货）/ status=3（已收货）/
    // checkStatus=2 / replenishStatus=1 / status=9（已驳回）
    if (widget.statusList == '0,1,2') {
      _currentStatus = 'waiting';
      _statusListParam = '0,1,2';
    } else if (widget.status == '3') {
      _currentStatus = 'received';
      _statusParam = '3';
    } else if (widget.status == '9') {
      _currentStatus = 'rejected';
      _statusParam = '9';
    } else if (widget.checkStatus == '2') {
      _currentStatus = 'discrepancy';
      _checkStatusParam = '2';
    } else if (widget.replenishStatus == '1') {
      _currentStatus = 'replenish';
      _replenishStatusParam = '1';
    }
    _loadList(reset: true);
  }

  void _onStatusChange(String value) {
    if (_currentStatus == value) return;
    setState(() {
      _currentStatus = value;
      _statusParam = null;
      _statusListParam = null;
      _checkStatusParam = null;
      _replenishStatusParam = null;
      switch (value) {
        case 'waiting':
          _statusListParam = '0,1,2';
          break;
        case 'received':
          _statusParam = '3';
          break;
        case 'discrepancy':
          _checkStatusParam = '2';
          break;
        case 'replenish':
          _replenishStatusParam = '1';
          break;
        case 'rejected':
        case 'cancelled':
          _statusParam = '9';
          break;
      }
    });
    _loadList(reset: true);
  }

  Future<void> _loadList({bool reset = false}) async {
    if (_loading) return;
    if (reset) {
      _pageNum = 1;
      _hasMore = true;
    }
    setState(() => _loading = true);

    final res = await SupplierApi.getSubmitList(
      pageNum: _pageNum,
      pageSize: _pageSize,
      status: _statusParam,
      statusList: _statusListParam,
      checkStatus: _checkStatusParam,
      replenishStatus: _replenishStatusParam,
    );
    if (!mounted) return;

    final data = res.data;
    final rows = (data is Map<String, dynamic> ? data['rows'] : null) as List?;
    final newList = (rows ?? [])
        .whereType<Map<String, dynamic>>()
        .map((e) {
          final item = Map<String, dynamic>.from(e);
          item['_statusText'] =
              _deliveryStatusText(item['status'], item['checkStatus']);
          item['_statusType'] =
              _deliveryStatusType(item['status'], item['checkStatus']);
          return item;
        })
        .toList();

    setState(() {
      _list = reset ? newList : [..._list, ...newList];
      _hasMore = (rows ?? []).length >= _pageSize;
      // total 用于后续分页判断
      _pageNum += 1;
      _loading = false;
    });
  }

  String _deliveryStatusText(dynamic status, dynamic checkStatus) {
    final s = status?.toString();
    final c = checkStatus?.toString();
    // Go 状态机：0待确认→1已确认→2已审核→3已入库 / 4差异 / 9驳回
    if (s == '9') return '已取消';
    // 已收货但有核查差异（checkStatus=2）优先显示“有差异”
    if (c == '2') return '有差异';
    if (s == '3') return '已收货';
    if (s == '0' || s == '1' || s == '2') return '待收货';
    if (c == '1') return '全部送达';
    return '处理中';
  }

  String _deliveryStatusType(dynamic status, dynamic checkStatus) {
    final s = status?.toString();
    final c = checkStatus?.toString();
    if (s == '9') return 'cancelled';
    if (c == '2') return 'discrepancy';
    if (s == '3') return 'received';
    if (c == '1') return 'complete';
    if (s == '0' || s == '1' || s == '2') return 'waiting';
    return 'default';
  }

  Color _statusColor(String type) {
    switch (type) {
      case 'waiting':
        return kWarningColor;
      case 'received':
        return kInfoColor;
      case 'complete':
        return kSuccessColor;
      case 'discrepancy':
        return kErrorColor;
      case 'rejected':
        return const Color(0xFFFF6961);
      case 'cancelled':
        return kTextTertiary;
      default:
        return kTextSecondary;
    }
  }

  Future<void> _deleteRecord(Map<String, dynamic> item) async {
    final id = item['id'];
    if (item['status']?.toString() != '0') {
      _showToast('只能删除待审核的记录');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除'),
        content: const Text('确定要删除这条提交记录吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除',
                style: TextStyle(color: kErrorColor)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final res = await SupplierApi.deleteSubmit(id);
    if (!mounted) return;
    if (res.isSuccess) {
      _showToast('删除成功', type: AppToastType.success);
      _loadList(reset: true);
    } else {
      _showToast(res.msg ?? '删除失败', type: AppToastType.error);
    }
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
          const NavBar(title: '提交记录', showBack: false),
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
                            : const Text('没有更多了',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: kTextTertiary)),
                      ),
                    );
                  }
                  final item = _list[index];
                  return _buildRecordCard(item);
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
            Text('📭', style: TextStyle(fontSize: 48)),
            SizedBox(height: 12),
            Text('暂无提交记录',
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

  Widget _buildRecordCard(Map<String, dynamic> item) {
    final id = item['id'];
    final no = (item['submitNo'] as String?) ?? '';
    final isReplenish = item['isReplenish'] == true ||
        item['isReplenish'] == 'true' ||
        item['isReplenish'] == 1;
    final statusText = item['_statusText'] ?? '';
    final statusType = item['_statusType'] ?? 'default';
    final warehouseName = (item['warehouseName'] as String?) ?? '';
    // 关联采购单信息
    final purchaseOrderNo = (item['purchaseOrderNo'] as String?) ?? '';
    final purchaseOrderId = (item['purchaseOrderId'] as num?)?.toInt() ?? 0;
    final deliveryNoteNo = (item['deliveryNoteNo'] as String?) ?? '';
    final deliveryDate = (item['deliveryDate'] as String?) ?? '';
    final totalAmount = (item['totalAmount'] as num?)?.toString() ?? '0.00';
    final createTime = (item['createTime'] as String?) ?? '';
    final status = item['status']?.toString() ?? '';
    // 车辆信息（车牌/司机/司机电话）
    final licensePlate = (item['licensePlate'] as String?) ?? '';
    final driverName = (item['driverName'] as String?) ?? '';
    final driverPhone = (item['driverPhone'] as String?) ?? '';

    // 审核/差异信息
    final inboundReceiptNo = (item['inboundReceiptNo'] as String?) ?? '';
    final reviewRemark = (item['reviewRemark'] as String?) ?? '';
    final discrepancyCount =
        (item['discrepancyCount'] as num?)?.toInt() ?? 0;
    final checkStatus = item['checkStatus']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white, width: 1),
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
          // 头部：单号 + 状态
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          no,
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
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
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color:
                        _statusColor(statusType).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _statusColor(statusType)),
                  ),
                ),
              ],
            ),
          ),
          // 内容
          GestureDetector(
            onTap: () => context.push('/submit-detail?id=$id'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Column(
                children: [
                  // 关联采购单（可点击跳转采购单详情）
                  if (purchaseOrderNo.isNotEmpty)
                    GestureDetector(
                      onTap: purchaseOrderId > 0
                          ? () async {
                              await context.push(
                                  '/purchase-order-detail?id=$purchaseOrderId');
                              // 返回后刷新列表（详情页可能已提交发货）
                              if (mounted) _loadList(reset: true);
                            }
                          : null,
                      child: _infoRow('关联采购单', purchaseOrderNo,
                          isLink: true),
                    ),
                  _infoRow('目标仓库', warehouseName.isEmpty ? '-' : warehouseName),
                  _infoRow('送货单号',
                      deliveryNoteNo.isEmpty ? '-' : deliveryNoteNo),
                  _infoRow('送 货日期',
                      formatBizTime(deliveryDate, isDate: true)),
                  if (licensePlate.isNotEmpty ||
                      driverName.isNotEmpty ||
                      driverPhone.isNotEmpty)
                    _infoRow('车辆信息', [
                      if (licensePlate.isNotEmpty) licensePlate,
                      if (driverName.isNotEmpty) driverName,
                      if (driverPhone.isNotEmpty) driverPhone,
                    ].join(' · ')),
                  _infoRow('总金额',
                      '¥${double.tryParse(totalAmount)?.toStringAsFixed(2) ?? totalAmount}',
                      isAmount: true),
                ],
              ),
            ),
          ),
          // 审核/差异信息
          if (status == '3' && inboundReceiptNo.isNotEmpty)
            _reviewBox('✅', '入库单号：$inboundReceiptNo', kSuccessColor),
          if (status == '9' && reviewRemark.isNotEmpty)
            _reviewBox('⚠️', '驳回原因：$reviewRemark', kErrorColor),
          if (checkStatus == '2' && discrepancyCount > 0)
            _reviewBox('⚠️',
                '差异物料 $discrepancyCount 项，仓库盘点发现与送货单不符',
                kWarningColor),
          if (checkStatus == '2' && discrepancyCount <= 0)
            _reviewBox('⚠️', '仓库盘点发现与送货单不符，存在差异',
                kWarningColor),
          // 底部：时间 + 操作
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                Text(
                  formatBizTime(createTime),
                  style:
                      const TextStyle(fontSize: 12, color: kTextTertiary),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => context.push('/submit-detail?id=$id'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: kInfoColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('查看详情',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: kInfoColor)),
                  ),
                ),
                if (status == '0') ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => _deleteRecord(item),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: kErrorColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text('删除',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: kErrorColor)),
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

  Widget _infoRow(String label, String value,
      {bool isAmount = false, bool isLink = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 70,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13, color: kTextSecondary)),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isAmount ? FontWeight.w600 : FontWeight.w400,
                color: isAmount
                    ? kErrorColor
                    : (isLink ? kInfoColor : kTextPrimary),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _reviewBox(String icon, String text, Color color) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Text(icon, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // 列表底部由 ListView 的 itemBuilder 呈现加载状态，
  // 当最后一个 item 出现时触发加载更多
}
