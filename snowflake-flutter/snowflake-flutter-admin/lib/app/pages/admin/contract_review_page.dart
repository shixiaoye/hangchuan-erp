import 'package:flutter/material.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/empty_state.dart';
import '../../api/contract_api.dart';
import '../../../common/components/app_toast.dart';

/// 管理端：合同审核（全部合同 + 待审核审核操作）
class ContractReviewPage extends StatefulWidget {
  const ContractReviewPage({super.key});

  @override
  State<ContractReviewPage> createState() => _ContractReviewPageState();
}

class _ContractReviewPageState extends State<ContractReviewPage> {
  final _scrollController = ScrollController();
  int _pageNum = 1;
  int _total = 0;
  bool _loading = false;
  bool _hasMore = true;
  List<dynamic> _list = [];
  int? _selectedStatus; // null=全部, 0=待审核, 1=已生效, 2=已驳回

  static const _statusTabs = [
    {'value': null, 'name': '全部'},
    {'value': 0, 'name': '待审核'},
    {'value': 1, 'name': '已生效'},
    {'value': 2, 'name': '已驳回'},
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load(refresh: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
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

    final res = await ContractApi.list(
      pageNum: refresh ? 1 : _pageNum + 1,
      pageSize: 20,
      status: _selectedStatus,
    );
    if (!mounted) return;

    if (res.isSuccess && res.data != null) {
      final data = res.data!;
      final rows = data['rows'];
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

  String _money(dynamic v) {
    final n = v is num ? v.toDouble() : 0.0;
    if (n >= 10000) return '${(n / 10000).toStringAsFixed(1)}万';
    return n.toStringAsFixed(0);
  }

  String _statusLabel(int status) {
    switch (status) {
      case 0: return '待审核';
      case 1: return '已生效';
      case 2: return '已驳回';
      case 3: return '失败签约';
      default: return '未知';
    }
  }

  Color _statusColor(int status) {
    switch (status) {
      case 0: return kWarningColor;
      case 1: return kSuccessColor;
      case 2: return kErrorColor;
      case 3: return kTextSecondary;
      default: return kTextSecondary;
    }
  }

  /// 审核弹窗：通过 / 驳回
  Future<void> _showReviewDialog(Map<String, dynamic> contract) async {
    final id = contract['id'] as int? ?? 0;
    final name = contract['contractName'] ?? contract['contractNo'] ?? '';

    // 通过：确认弹窗
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('审核合同'),
        content: Text('合同「$name」\n请选择审核结果：'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'reject'),
            child: const Text('驳回', style: TextStyle(color: kErrorColor)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'approve'),
            child: const Text('通过'),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;

    if (action == 'reject') {
      await _showRejectDialog(id);
    } else {
      await _doReview(id, 'approve', '');
    }
  }

  /// 驳回需填写原因
  Future<void> _showRejectDialog(int id) async {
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
            hintText: '请填写驳回原因（必填），便于业务员修改重提',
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
            child: const Text('确认驳回'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _doReview(id, 'reject', controller.text.trim());
    }
  }

  Future<void> _doReview(int id, String action, String remark) async {
    if (action == 'reject' && remark.isEmpty) {
      AppToast.show(context, '驳回必须填写原因');
      return;
    }
    final res = await ContractApi.review(id, action, remark);
    if (!mounted) return;

    if (res.isSuccess) {
      AppToast.show(context, action == 'approve' ? '已通过审核' : '已驳回');
      _load(refresh: true);
    } else {
      AppToast.show(context, res.msg ?? '操作失败', type: AppToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('合同审核'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          TextButton(
            onPressed: () => _load(refresh: true),
            child: const Text('刷新'),
          ),
        ],
      ),
      body: Column(
        children: [
          // 状态筛选
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                for (final tab in _statusTabs)
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _selectedStatus = tab['value'] as int?);
                        _load(refresh: true);
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _selectedStatus == tab['value']
                              ? kPrimaryColor.withOpacity(0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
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
              onRefresh: () => _load(refresh: true),
              child: _list.isEmpty
                  ? ListView(children: const [
                      SizedBox(height: 120),
                      EmptyState(message: '暂无合同数据'),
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
                        return _buildContractCard(_list[index]);
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContractCard(Map<String, dynamic> contract) {
    final status = contract['status'] as int? ?? 0;
    final name = contract['contractName'] as String? ?? '';
    final no = contract['contractNo'] as String? ?? '';
    final customerName = contract['customerName'] as String? ?? '';
    final amount = contract['amount'] ?? contract['contractAmount'];
    // contractDate 可空，安全截取避免 RangeError
    final dateStr = contract['contractDate'] as String? ?? '';
    final date = dateStr.length >= 10 ? dateStr.substring(0, 10) : dateStr;
    final statusColor = _statusColor(status);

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
                child: Text(name.isEmpty ? no : name,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _statusLabel(status),
                  style:
                      TextStyle(fontSize: 11, color: statusColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(no.isEmpty ? '' : '合同号：$no',
              style: const TextStyle(fontSize: 12, color: kTextSecondary)),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(customerName.isEmpty ? '客户未填写' : customerName,
                    style: const TextStyle(fontSize: 12, color: kTextSecondary)),
              ),
              Text('¥${_money(amount)}',
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: kTextPrimary)),
            ],
          ),
          const SizedBox(height: 4),
          Text('签约日期：$date',
              style: const TextStyle(fontSize: 12, color: kTextTertiary)),
          // 操作区
          if (status == 0) ...[
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _showReviewDialog(contract),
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
                    onPressed: () => _showReviewDialog(contract),
                    style: FilledButton.styleFrom(
                      backgroundColor: kSuccessColor,
                      minimumSize: const Size(0, 36),
                    ),
                    child: const Text('通过审核'),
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
