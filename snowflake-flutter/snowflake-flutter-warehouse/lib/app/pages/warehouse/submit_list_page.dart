import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../api/warehouse_api.dart';

/// 收货单列表页 — 对齐 uniapp pending-submit-list
/// tabs：全部/待收货(pending 0/1/2)/已收货(received 3)/有差异(discrepancy 4)
/// Go 状态机：0待确认→1已到货→2已审核→3已入库 / 4差异待处理 / 9驳回（文案与 PC 端 SUBMIT_STATUS 对齐）
/// 卡片点击进入独立详情页 SubmitDetailPage（审核/入库/核销等操作在详情页内完成，返回后刷新）
class SubmitListPage extends StatefulWidget {
  const SubmitListPage({super.key});

  @override
  State<SubmitListPage> createState() => _SubmitListPageState();
}

class _SubmitListPageState extends State<SubmitListPage> {
  List<dynamic> _list = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 10;

  // 交付状态 tabs（对齐 uniapp：全部/待收货/已收货/有差异 + badge）
  String _deliveryStatus = 'pending';
  int _pendingCount = 0;

  final List<Map<String, String>> _statusTabs = const [
    {'value': '', 'text': '全部'},
    {'value': 'pending', 'text': '待收货'},
    {'value': 'received', 'text': '已收货'},
    {'value': 'discrepancy', 'text': '有差异'},
  ];

  @override
  void initState() {
    super.initState();
    _loadPendingCount();
    _loadList(reset: true);
  }

  Future<void> _loadPendingCount() async {
    final res = await WarehouseApi.submitPendingCount();
    if (res.isSuccess && res.data != null) {
      final count = (res.data!['count'] as num?)?.toInt() ?? 0;
      if (mounted) setState(() => _pendingCount = count);
    }
  }

  Future<void> _loadList({bool reset = false}) async {
    if (_loading) return;
    if (reset) {
      _pageNum = 1;
      _list = [];
      _hasMore = true;
    }
    setState(() => _loading = true);

    final res = await WarehouseApi.listSubmits(
      pageNum: _pageNum,
      pageSize: _pageSize,
      deliveryStatus: _deliveryStatus.isNotEmpty ? _deliveryStatus : null,
    );

    if (res.isSuccess && res.data != null) {
      final rows = res.data!['rows'] as List<dynamic>? ?? [];
      setState(() {
        _list = reset ? rows : [..._list, ...rows];
        _hasMore = rows.length >= _pageSize;
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
    }
  }

  void _onRefresh() {
    _loadPendingCount();
    _loadList(reset: true);
  }

  void _onTabChange(String v) {
    if (v == _deliveryStatus) return;
    setState(() => _deliveryStatus = v);
    _loadList(reset: true);
  }

  // ---- 详情：跳转独立页面，返回后刷新列表与待收货角标 ----
  Future<void> _openDetail(Map<String, dynamic> item) async {
    final id = (item['id'] as num?)?.toInt() ?? 0;
    if (id <= 0) return;
    await context.push('/warehouse/submit-detail?id=$id');
    if (!mounted) return;
    _onRefresh();
  }

  // ---- 样式（Go 状态机：0待确认 / 1已到货 / 2已审核 / 3已收货 / 4差异 / 9驳回） ----
  Color _statusColor(String? status) {
    switch (status) {
      case '0':
      case '1': return const Color(0xFFFF9800); // 待确认/已到货
      case '2': return const Color(0xFF007AFF); // 已审核
      case '3': return const Color(0xFF388E3C); // 已收货
      case '4': return const Color(0xFFD32F2F); // 有差异
      case '9': return const Color(0xFF9E9E9E); // 已驳回
      default: return const Color(0xFF9E9E9E);
    }
  }

  String _statusText(String? status) {
    switch (status) {
      case '0': return '待确认';
      case '1': return '已到货';
      case '2': return '已审核';
      case '3': return '已收货';
      case '4': return '有差异';
      case '9': return '已驳回';
      default: return '未知';
    }
  }

  /// 差异 tag：差异待处理(status=4)或已收货但有核查差异(status=3+checkStatus=2) → 红底「有差异」
  bool _hasDiscrepancy(String? status, String? checkStatus) =>
      status == '4' || checkStatus == '2';

  String _dateText(dynamic v) {
    if (v == null) return '-';
    var s = v.toString().trim();
    if (s.isEmpty) return '-';
    // 兼容 RFC3339（2026-05-31T11:15:35+08:00）与常规格式
    if (s.contains('T')) s = s.replaceFirst('T', ' ');
    s = s.length >= 16 ? s.substring(0, 16) : s;
    // Go time.Time 零值（无数据时返回 0001-01-01）
    if (s.startsWith('0001-01-01') || s.startsWith('0000-00-00')) return '-';
    return s;
  }

  /// 年月日（卡片用，去掉时分秒）
  String _dateOnlyText(dynamic v) {
    if (v == null) return '-';
    final s = v.toString().trim();
    if (s.isEmpty) return '-';
    final datePart = s.split(RegExp('[T ]')).first;
    // Go time.Time 零值（无数据时返回 0001-01-01）
    if (datePart.startsWith('0001-01-01') || datePart.startsWith('0000-00-00')) return '-';
    return datePart.length >= 10 ? datePart.substring(0, 10) : datePart;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        child: Column(
          children: [
            const NavBar(title: '供应商收货单'),
            // 交付状态 tabs（对齐 uniapp）
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Colors.white.withOpacity(0.8),
              child: Row(
                children: _statusTabs.map((t) {
                  final active = _deliveryStatus == t['value'];
                  final isPending = t['value'] == 'pending';
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => _onTabChange(t['value']!),
                      // Center 使标签胶囊在 tab 内居中，左右间距对称
                      child: Center(
                        // Stack 包住整个胶囊：角标 Positioned 相对胶囊右上角定位
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: active ? kInfoColor : Colors.black.withOpacity(0.04),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                t['text']!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: active ? Colors.white : kTextSecondary,
                                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                                ),
                              ),
                            ),
                            // 数量角标悬浮在状态标签右上角（不占位，文字保持居中）
                            if (isPending && _pendingCount > 0)
                              Positioned(
                                top: -4, right: -6,
                                child: Container(
                                  constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFF3B30),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text('$_pendingCount',
                                    style: const TextStyle(
                                      fontSize: 10, color: Colors.white, fontWeight: FontWeight.w600)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            Expanded(
              child: _list.isEmpty && !_loading
                ? _buildEmptyState()
                : RefreshIndicator(
                    onRefresh: () async => _onRefresh(),
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (s) {
                        if (s is ScrollEndNotification && !_loading && _hasMore) {
                          final pos = s.metrics.pixels;
                          final max = s.metrics.maxScrollExtent;
                          if (pos >= max - 100) {
                            _pageNum++;
                            _loadList();
                          }
                        }
                        return false;
                      },
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _list.length + 1,
                        itemBuilder: (_, i) {
                          if (i == _list.length) return _buildLoadMore();
                          return _buildItem(_list[i] as Map<String, dynamic>);
                        },
                      ),
                    ),
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('📭', style: TextStyle(fontSize: 80)),
          const SizedBox(height: 16),
          const Text('暂无收货单记录', style: TextStyle(fontSize: 14, color: kTextSecondary)),
        ],
      ),
    );
  }

  Widget _buildItem(Map<String, dynamic> item) {
    // 对齐 uniapp pending-submit-list：毛玻璃卡片 + 状态tag组 + 信息行 + footer
    final status = item['status']?.toString();
    final hasDiff = _hasDiscrepancy(status, item['checkStatus']?.toString());
    final totalAmount = (item['totalAmount'] as num?)?.toDouble() ?? 0;
    final purchaseOrderNo = (item['purchaseOrderNo'] as String?) ?? '';

    return GestureDetector(
      onTap: () => _openDetail(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.7),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, 4)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 头部：送货单号 + 状态 tag 组（含差异 tag）
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(item['submitNo'] ?? '-',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kTextPrimary)),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _statusColor(status).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(_statusText(status),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _statusColor(status))),
                    ),
                    // status=4 的主状态 tag 已经是「有差异」，不再重复贴一个
                    if (hasDiff && status != '4') ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEBEE),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(hasDiff && (item['discrepancyCount'] as num?)?.toInt() != null && ((item['discrepancyCount'] as num?)?.toInt() ?? 0) > 0
                          ? '有差异·${item['discrepancyCount']}'
                          : '有差异',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFD32F2F))),
                      ),
                    ],
                    // 供应商已申请核销：待仓库确认
                    if (item['replenishStatus']?.toString() == '3') ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: kWarningColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text('待核销',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: kWarningColor)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            // body：采购单/供应商/送货单号/目标仓库/总金额
            if (purchaseOrderNo.isNotEmpty)
              _buildSubmitInfoRow('关联采购单', purchaseOrderNo),
            _buildSubmitInfoRow('供应商', item['supplierName'] ?? '-'),
            if (item['deliveryNoteNo'] != null && item['deliveryNoteNo'].toString().isNotEmpty)
              _buildSubmitInfoRow('送货单号', item['deliveryNoteNo'].toString()),
            if (item['whName'] != null && item['whName'].toString().isNotEmpty)
              _buildSubmitInfoRow('目标仓库', item['whName'].toString()),
            if (item['deliveryDate'] != null)
              _buildSubmitInfoRow('送货日期', _dateOnlyText(item['deliveryDate'])),
            if ((item['licensePlate'] as String? ?? '').isNotEmpty ||
                (item['driverName'] as String? ?? '').isNotEmpty ||
                (item['driverPhone'] as String? ?? '').isNotEmpty)
              _buildSubmitInfoRow('车辆信息', [
                if ((item['licensePlate'] as String? ?? '').isNotEmpty)
                  item['licensePlate'].toString(),
                if ((item['driverName'] as String? ?? '').isNotEmpty)
                  item['driverName'].toString(),
                if ((item['driverPhone'] as String? ?? '').isNotEmpty)
                  item['driverPhone'].toString(),
              ].join(' · ')),
            _buildSubmitInfoRow('总金额', '¥${totalAmount.toStringAsFixed(2)}', amount: true),
            // footer：时间 + ›
            Container(
              padding: const EdgeInsets.only(top: 8),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0x0A000000), width: 0.5)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_dateText(item['createTime']),
                    style: const TextStyle(fontSize: 12, color: Color(0xFFC7C7CC))),
                  const Text('›',
                    style: TextStyle(fontSize: 16, color: Color(0xFFC7C7CC))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubmitInfoRow(String label, String value, {bool amount = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: kTextSecondary)),
          Text(value,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: amount ? const Color(0xFF34C759) : kTextPrimary,
              fontWeight: amount ? FontWeight.w600 : FontWeight.w500,
            )),
        ],
      ),
    );
  }

  Widget _buildLoadMore() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: SizedBox(
          width: 20, height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        )),
      );
    }
    if (!_hasMore && _list.isNotEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: Text('没有更多了', style: TextStyle(fontSize: 13, color: kTextSecondary))),
      );
    }
    return const SizedBox.shrink();
  }
}
