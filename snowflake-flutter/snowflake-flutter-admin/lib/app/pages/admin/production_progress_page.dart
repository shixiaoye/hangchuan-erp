import 'package:flutter/material.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/empty_state.dart';
import '../../api/production_api.dart';
import '../../../common/components/app_toast.dart';

/// 管理端：生产进度（订单状态统计 + 订单列表）
class ProductionProgressPage extends StatefulWidget {
  const ProductionProgressPage({super.key});

  @override
  State<ProductionProgressPage> createState() =>
      _ProductionProgressPageState();
}

class _ProductionProgressPageState extends State<ProductionProgressPage> {
  final _scrollController = ScrollController();
  int _pageNum = 1;
  int _total = 0;
  bool _loading = false;
  bool _hasMore = true;
  List<dynamic> _list = [];
  String? _selectedStatus; // null=全部, 0=待生产, 4=生产中, 5=已完成
  Map<String, dynamic>? _stats;

  static const _statusTabs = [
    {'value': null, 'name': '全部'},
    {'value': '0', 'name': '待生产'},
    {'value': '4', 'name': '生产中'},
    {'value': '5', 'name': '已完成'},
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadStats();
    _load(refresh: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadStats() async {
    final res = await ProductionApi.statistics();
    if (res.isSuccess && res.data != null && mounted) {
      setState(() => _stats = res.data);
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _load(refresh: false);
    }
  }

  Future<void> _load({required bool refresh}) async {
    if (_loading) return;
    if (!refresh && !_hasMore) return;
    _loading = true;
    if (refresh) setState(() {});

    final res = await ProductionApi.list(
      pageNum: refresh ? 1 : _pageNum + 1,
      pageSize: 20,
      status: _selectedStatus,
    );
    if (!mounted) return;

    if (res.isSuccess && res.data != null) {
      final data = res.data!;
      final rows = data['rows'] ?? data['list'];
      final total = data['total'];
      setState(() {
        final newRows = rows is List ? rows : <dynamic>[];
        _list = refresh ? newRows : [..._list, ...newRows];
        _total = total is num ? total.toInt() : _list.length;
        _pageNum = refresh ? 1 : _pageNum + 1;
        _hasMore = _list.length < _total;
      });
    } else {
      AppToast.show(context, res.msg ?? '加载失败', type: AppToastType.error);
    }
    _loading = false;
  }

  String _statusLabel(String status) {
    switch (status) {
      case '0': return '待生产';
      case '2': return '待确认';
      case '3': return '已确认';
      case '4': return '生产中';
      case '5': return '已完成';
      default: return '未知';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case '0': return kTextSecondary;
      case '2': return kInfoColor;
      case '3': return kPrimaryColor;
      case '4': return kWarningColor;
      case '5': return kSuccessColor;
      default: return kTextSecondary;
    }
  }

  String _fmtDate(dynamic v) {
    final s = v as String? ?? '';
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  int _intOf(dynamic v) => v is num ? v.toInt() : 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('生产进度'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          TextButton(
            onPressed: () {
              _loadStats();
              _load(refresh: true);
            },
            child: const Text('刷新'),
          ),
        ],
      ),
      body: Column(
        children: [
          // 统计卡
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                _statItem('待生产', _intOf(_stats?['pendingProductionCount']),
                    kTextSecondary),
                _statItem('生产中', _intOf(_stats?['inProgressCount']),
                    kWarningColor),
                _statItem('已完成', _intOf(_stats?['completedCount']),
                    kSuccessColor),
                _statItem('全部', _intOf(_stats?['total']), kPrimaryColor),
              ],
            ),
          ),
          // 状态筛选
          Container(
            color: Colors.white,
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                for (final tab in _statusTabs)
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _selectedStatus = tab['value']);
                        _load(refresh: true);
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: _selectedStatus == tab['value']
                              ? kPrimaryColor.withOpacity(0.12)
                              : kBackgroundColor,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          tab['name'] as String,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: _selectedStatus == tab['value']
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: _selectedStatus == tab['value']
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
          // 列表
          Expanded(
            child: RefreshIndicator(
              onRefresh: () {
                _loadStats();
                return _load(refresh: true);
              },
              child: _list.isEmpty
                  ? ListView(children: const [
                      SizedBox(height: 120),
                      EmptyState(message: '暂无生产订单'),
                    ])
                  : ListView.builder(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      // 底部预留 Dock 悬浮导航高度（82+12+余量），避免最后一条被遮挡
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
                      itemCount: _list.length + (_hasMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index >= _list.length) {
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
                        return _buildOrderCard(_list[index]);
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statItem(String label, int value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text('$value',
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, color: kTextSecondary)),
        ],
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order) {
    final status = order['status'] as String? ?? '0';
    final statusColor = _statusColor(status);
    final productName = order['productName'] as String? ?? '';
    final orderNo = order['orderNo'] as String? ?? '';
    final customerName = order['customerName'] as String? ?? '';
    final qty = order['productQuantity'] as num? ?? 0;
    final unit = order['unit'] as String? ?? '';
    final planStart = _fmtDate(order['planStartDate']);
    final planEnd = _fmtDate(order['planEndDate']);
    final contractNo = order['contractNo'] as String? ?? '';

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
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.factory, color: statusColor, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(productName.isEmpty ? orderNo : productName,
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
                child: Text(_statusLabel(status),
                    style: TextStyle(fontSize: 11, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (orderNo.isNotEmpty)
            Text('订单号：$orderNo',
                style: const TextStyle(fontSize: 12, color: kTextSecondary)),
          if (contractNo.isNotEmpty)
            Text('关联合同：$contractNo',
                style: const TextStyle(fontSize: 12, color: kTextSecondary)),
          if (customerName.isNotEmpty)
            Text('客户：$customerName',
                style: const TextStyle(fontSize: 12, color: kTextSecondary)),
          const SizedBox(height: 4),
          Row(
            children: [
              Text('数量：${qty.toStringAsFixed(0)}$unit',
                  style: const TextStyle(fontSize: 12, color: kTextPrimary)),
              const Spacer(),
              if (planStart.isNotEmpty)
                Text('计划：$planStart ~ $planEnd',
                    style:
                        const TextStyle(fontSize: 12, color: kTextTertiary)),
            ],
          ),
        ],
      ),
    );
  }
}
