import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../common/components/nav_bar.dart';
import '../../../common/utils/chinese_context_menu.dart';
import '../../api/intent_api.dart';

class IntentListPage extends StatefulWidget {
  const IntentListPage({super.key});

  @override
  State<IntentListPage> createState() => _IntentListPageState();
}

class _IntentListPageState extends State<IntentListPage> {
  final List<Map<String, dynamic>> _list = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 20;
  String _currentStatus = '0';
  final _searchController = TextEditingController();
  String _keyword = '';

  static const List<_TabItem> _tabs = [
    _TabItem(key: '0', name: '待补合同', icon: '⏳'),
    _TabItem(key: '1', name: '已转合同', icon: '✅'),
    _TabItem(key: '9', name: '已失效', icon: '❌'),
    _TabItem(key: '', name: '全部', icon: '📋'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadList(true));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadList(bool reset) async {
    if (_loading) return;
    if (reset) {
      _pageNum = 1;
      _hasMore = true;
    }
    setState(() => _loading = true);

    final res = await IntentApi.listPage(
      pageNum: _pageNum,
      pageSize: _pageSize,
      status: _currentStatus.isNotEmpty ? _currentStatus : null,
      keyword: _keyword.isNotEmpty ? _keyword : null,
    );

    if (res.isSuccess && res.data != null && mounted) {
      final rows = (res.data!.rows as List<dynamic>?)
              ?.map((e) => e as Map<String, dynamic>)
              .toList() ??
          [];
      setState(() {
        if (reset) {
          _list.clear();
        }
        _list.addAll(rows);
        _hasMore = rows.length >= _pageSize;
        _loading = false;
      });
    } else if (mounted) {
      setState(() => _loading = false);
    }
  }

  void _onTabChange(String key) {
    if (key == _currentStatus) return;
    setState(() => _currentStatus = key);
    _loadList(true);
  }

  String _getStatusText(String status) {
    if (status == '1') return '已转合同';
    if (status == '9') return '已失效';
    return '待补合同';
  }

  Color _getStatusColor(String status) {
    if (status == '1') return const Color(0xFF34C759);
    if (status == '9') return const Color(0xFF8E8E93);
    return const Color(0xFFFF9500);
  }

  bool _isOverdue(String? deadline, String status) {
    if (deadline == null || deadline.isEmpty) return false;
    if (status != '0') return false;
    final d = DateTime.tryParse(deadline.replaceAll('-', '/'));
    if (d == null) return false;
    return d.millisecondsSinceEpoch < DateTime.now().millisecondsSinceEpoch;
  }

  String _formatDate(dynamic date) {
    if (date == null) return '-';
    final s = date.toString();
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(title: '我的意向单'),
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          _buildTabs(),
          Expanded(child: _buildList()),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: FloatingActionButton.extended(
          heroTag: 'intent_add',
          onPressed: () async {
            await context.push('/intent/create');
            // 无论创建成功与否，返回后都重新加载（覆盖系统返回/手势返回等路径）
            if (mounted) _loadList(true);
          },
          backgroundColor: const Color(0xFFFF9500),
          elevation: 4,
          icon: const Icon(Icons.add, color: Colors.white, size: 20),
          label: const Text('新建意向', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: TextField(
        controller: _searchController,
        // 文本选择工具条强制中文
        contextMenuBuilder: chineseContextMenuBuilder,
        decoration: InputDecoration(
          hintText: '搜索产品名称或客户...',
          prefixIcon: const Icon(Icons.search, color: Color(0xFF8E8E93), size: 20),
          suffixIcon: _keyword.isNotEmpty
              ? GestureDetector(
                  onTap: () {
                    _searchController.clear();
                    _keyword = '';
                    _loadList(true);
                  },
                  child: const Icon(Icons.cancel, color: Color(0xFFC7C7CC), size: 18),
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          hintStyle: const TextStyle(color: Color(0xFFC7C7CC), fontSize: 14),
        ),
        textInputAction: TextInputAction.search,
        onSubmitted: (value) {
          _keyword = value.trim();
          _loadList(true);
        },
        onChanged: (value) {
          if (value.isEmpty && _keyword.isNotEmpty) {
            _keyword = '';
            _loadList(true);
          }
          setState(() {});
        },
      ),
    );
  }

  Widget _buildTabs() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: _tabs.map((tab) {
          final isActive = tab.key == _currentStatus;
          return GestureDetector(
            onTap: () => _onTabChange(tab.key),
            child: Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: isActive ? null : Colors.white.withValues(alpha: 0.8),
                border: isActive ? null : Border.all(color: Colors.black.withValues(alpha: 0.06)),
                gradient: isActive
                    ? const LinearGradient(colors: [Color(0xFFFF9500), Color(0xFFFFB34A)], begin: Alignment.topLeft, end: Alignment.bottomRight)
                    : null,
                boxShadow: isActive
                    ? [BoxShadow(color: const Color(0xFFFF9500).withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 2))]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tab.icon, style: const TextStyle(fontSize: 14)),
                  const SizedBox(width: 3),
                  Text(
                    tab.name,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isActive ? Colors.white : const Color(0xFF1C1C1E),
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildList() {
    if (_loading && _list.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_list.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('📭', style: TextStyle(fontSize: 40)),
            const SizedBox(height: 10),
            const Text('暂无意向单', style: TextStyle(fontSize: 15, color: Color(0xFF8E8E93))),
            const SizedBox(height: 4),
            const Text('去跟进详情「⚡生成意向单」', style: TextStyle(fontSize: 12, color: Color(0xFFC7C7CC))),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadList(true),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollEndNotification && _hasMore && !_loading) {
            _pageNum++;
            _loadList(false);
          }
          return false;
        },
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: _list.length + 1,
          itemBuilder: (context, index) {
            if (index == _list.length) {
              if (_loading) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: Text('加载中…', style: TextStyle(color: Color(0xFF8E8E93), fontSize: 12))),
                );
              }
              if (!_hasMore) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: Text('— 没有更多了 —', style: TextStyle(color: Color(0xFF8E8E93), fontSize: 12))),
                );
              }
              return const SizedBox.shrink();
            }
            return _buildIntentCard(_list[index]);
          },
        ),
      ),
    );
  }

  Widget _buildIntentCard(Map<String, dynamic> item) {
    final status = (item['status'] as String?) ?? '0';
    final deadline = item['deadline'] as String?;
    final overdue = _isOverdue(deadline, status);
    final statusText = _getStatusText(status);
    final statusColor = _getStatusColor(status);
    final contractId = item['contractId'];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('⚡', style: TextStyle(fontSize: 14)),
                  const SizedBox(width: 4),
                  Text(
                    item['intentNo'] as String? ?? '-',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                  ),
                ],
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: statusColor),
                  color: Colors.white.withValues(alpha: 0.5),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(fontSize: 11, color: statusColor),
                ),
              ),
            ],
          ),
          const Divider(height: 16, color: Color(0xFFEEEEEE)),

          // Body
          _buildInfoRow('客户', item['customerName'] as String? ?? '-'),
          _buildInfoRow('产品', item['productName'] as String? ?? '-'),
          _buildInfoRow('预计交付', _formatDate(item['expectedDate'])),
          if (deadline != null && deadline.isNotEmpty)
            _buildInfoRow(
              '合同截止',
              '${_formatDate(deadline)}${overdue ? '（已逾期）' : ''}',
              valueColor: overdue ? const Color(0xFFFF3B30) : null,
              valueWeight: overdue ? FontWeight.w600 : null,
            ),

          const Divider(height: 16, color: Color(0xFFEEEEEE)),

          // Footer
          Row(
            children: [
              Text(
                '流水号：${item['bizFlowId'] as String? ?? '-'}',
                style: const TextStyle(fontSize: 11, color: Color(0xFFC7C7CC)),
              ),
              const Spacer(),
              if (status == '0')
                GestureDetector(
                  onTap: () async {
                    final intentId = item['id'];
                    final followId = item['followId'];
                    String url = '/contract/create?intentId=$intentId';
                    if (followId != null) {
                      url += '&followId=$followId';
                    }
                    await context.push(url);
                    // 补录合同返回后刷新，更新意向单状态
                    if (mounted) _loadList(true);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(colors: [Color(0xFFFF9500), Color(0xFFFFB34A)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                      boxShadow: [BoxShadow(color: const Color(0xFFFF9500).withValues(alpha: 0.3), blurRadius: 6, offset: const Offset(0, 2))],
                    ),
                    child: const Text('📄 补录合同', style: TextStyle(fontSize: 13, color: Colors.white)),
                  ),
                )
              else if (status == '1' && contractId != null)
                GestureDetector(
                  onTap: () async {
                 await context.push('/contract/${contractId as int}');
                 // 查看合同返回后刷新（合同可能被编辑）
                 if (mounted) _loadList(true);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: const Color(0xFF007AFF).withValues(alpha: 0.08),
                      border: Border.all(color: const Color(0xFF007AFF).withValues(alpha: 0.2)),
                    ),
                    child: const Text('查看合同', style: TextStyle(fontSize: 13, color: Color(0xFF007AFF))),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {Color? valueColor, FontWeight? valueWeight}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 70,
            child: Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF8E8E93))),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 13, color: valueColor ?? const Color(0xFF1C1C1E), fontWeight: valueWeight ?? FontWeight.normal),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabItem {
  final String key;
  final String name;
  final String icon;
  const _TabItem({required this.key, required this.name, required this.icon});
}
