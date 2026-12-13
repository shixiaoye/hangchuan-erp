import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/empty_state.dart';
import '../../api/follow_up_api.dart';
import '../../api/user_api.dart';
import '../../../common/components/app_toast.dart';

/// 管理端：全部跟进管理（查看全部人员跟进 + 转移负责人 + 分享给其他人）
class FollowUpManagePage extends StatefulWidget {
  const FollowUpManagePage({super.key});

  @override
  State<FollowUpManagePage> createState() => _FollowUpManagePageState();
}

class _FollowUpManagePageState extends State<FollowUpManagePage> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  int _pageNum = 1;
  int _total = 0;
  bool _loading = false;
  bool _hasMore = true;
  List<dynamic> _list = [];
  int? _selectedStatus;
  List<dynamic> _users = [];

  static const _statusFilters = [
    {'value': null, 'name': '全部'},
    {'value': 1, 'name': '初步接触'},
    {'value': 2, 'name': '待跟进'},
    {'value': 3, 'name': '跟进中'},
    {'value': 4, 'name': '意向客户'},
    {'value': 5, 'name': '失败'},
    {'value': 6, 'name': '完成跟进'},
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadUsers();
    _load(refresh: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    final res = await UserApi.listUsers();
    if (res.isSuccess && res.data != null) {
      setState(() => _users = res.data!);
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

    final res = await FollowUpApi.list(
      pageNum: refresh ? 1 : _pageNum + 1,
      pageSize: 20,
      keyword: _searchController.text.trim().isEmpty
          ? null
          : _searchController.text.trim(),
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

  String _userName(int? userId) {
    if (userId == null) return '';
    for (final u in _users) {
      final id = u['userId'];
      if (id is num && id.toInt() == userId) {
        return u['nickName'] as String? ?? '';
      }
    }
    return '';
  }

  String _statusLabel(int status) {
    switch (status) {
      case 1: return '初步接触';
      case 2: return '待跟进';
      case 3: return '跟进中';
      case 4: return '意向客户';
      case 5: return '失败';
      case 6: return '完成跟进';
      default: return '跟进中';
    }
  }

  Color _statusColor(int status) {
    switch (status) {
      case 1: return kInfoColor;
      case 2: return kPrimaryColor;
      case 3: return kWarningColor;
      case 4: return const Color(0xFF5856D6);
      case 5: return kErrorColor;
      case 6: return kSuccessColor;
      default: return kTextSecondary;
    }
  }

  /// 选择用户弹窗（转移/分享共用）
  Future<List<dynamic>?> _pickUsers({
    required String title,
    required bool single,
    List<int>? excludeIds,
  }) async {
    if (_users.isEmpty) {
      AppToast.show(context, '暂无用户可选');
      return null;
    }
    final picked = <int>{};
    final result = await showDialog<List<dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: double.maxFinite,
              height: 320,
              child: ListView.builder(
                itemCount: _users.length,
                itemBuilder: (context, index) {
                  final u = _users[index];
                  final id = u['userId'] as int? ?? 0;
                  final name = u['nickName'] as String? ?? '用户$id';
                  if (excludeIds != null && excludeIds.contains(id)) {
                    return const SizedBox.shrink();
                  }
                  final selected = picked.contains(id);
                  return CheckboxListTile(
                    value: selected,
                    title: Text(name),
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          if (single) picked.clear();
                          picked.add(id);
                        } else {
                          picked.remove(id);
                        }
                      });
                    },
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () {
                  if (picked.isEmpty) return;
                  Navigator.pop(
                      ctx, _users.where((u) => picked.contains(u['userId'])).toList());
                },
                child: const Text('确定'),
              ),
            ],
          );
        },
      ),
    );
    return result;
  }

  /// 转移负责人
  Future<void> _transfer(Map<String, dynamic> follow) async {
    final id = follow['id'] as int? ?? 0;
    final picked = await _pickUsers(title: '选择新的负责人', single: true);
    if (picked == null || picked.isEmpty) return;
    final target = picked.first;
    final targetId = target['userId'] as int? ?? 0;

    final currentName = follow['handler'] ?? follow['userName'] ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认转移'),
        content: Text(
            '将跟进「${follow['contact'] ?? ''}」从 $currentName 转给 ${target['nickName'] ?? ''}？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认转移'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final res = await FollowUpApi.transfer(id, targetId);
    if (!mounted) return;
    if (res.isSuccess) {
      AppToast.show(context, '已转移给 ${target['nickName']}');
      _load(refresh: true);
    } else {
      AppToast.show(context, res.msg ?? '转移失败', type: AppToastType.error);
    }
  }

  /// 分享给其他人（指派）
  Future<void> _share(Map<String, dynamic> follow) async {
    final id = follow['id'] as int? ?? 0;
    final picked = await _pickUsers(title: '分享给（可多选）', single: false);
    if (picked == null || picked.isEmpty) return;

    final res = await FollowUpApi.assignUsers({
      'followId': id,
      'userIds': picked.map((u) => u['userId']).toList(),
    });
    if (!mounted) return;
    if (res.isSuccess) {
      AppToast.show(context, '已分享给 ${picked.map((u) => u['nickName']).join('、')}');
      _load(refresh: true);
    } else {
      AppToast.show(context, res.msg ?? '分享失败', type: AppToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('跟进管理'),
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
          // 搜索
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(refresh: true),
              decoration: InputDecoration(
                hintText: '搜索联系人 / 内容',
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          _load(refresh: true);
                        },
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: kBackgroundColor,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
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
                  for (final tab in _statusFilters)
                    _statusChip(tab),
                ],
              ),
            ),
          ),
          // 列表
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(refresh: true),
              child: _list.isEmpty
                  ? ListView(children: const [
                      SizedBox(height: 120),
                      EmptyState(message: '暂无跟进数据'),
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
                        return _buildFollowCard(_list[index]);
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(Map<String, dynamic> tab) {
    final value = tab['value'] as int?;
    final selected = _selectedStatus == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () {
          // 切换筛选后回到顶部，避免旧滚动位置渲染新列表导致越界
          if (_scrollController.hasClients) {
            _scrollController.jumpTo(0);
          }
          setState(() => _selectedStatus = value);
          _load(refresh: true);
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

  Widget _buildFollowCard(Map<String, dynamic> follow) {
    final id = follow['id'] as int? ?? 0;
    final status = follow['followStatus'] as int? ?? 0;
    final statusColor = _statusColor(status);
    final handler = (follow['handler'] as String? ?? '').isEmpty
        ? _userName(follow['userId'] as int?)
        : follow['handler'] as String;
    final amount = follow['contactAmount'] as num? ?? 0;
    final nextStr = follow['nextFollowTime'] as String? ?? '';
    // 后端 next_follow_time 可空（无跟进内容时返回 null），安全截取避免 RangeError
    final nextTime = nextStr.length >= 10 ? nextStr.substring(0, 10) : nextStr;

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
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.person, color: statusColor, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(follow['contact'] as String? ?? '未知联系人',
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    Text(
                      follow['customerName'] as String? ?? '',
                      style:
                          const TextStyle(fontSize: 12, color: kTextSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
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
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.person_outline, size: 13, color: kTextTertiary),
              const SizedBox(width: 4),
              Text('负责人：${handler.isEmpty ? '未分配' : handler}',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary)),
              const Spacer(),
              if (amount > 0)
                Text('¥${amount.toStringAsFixed(0)}',
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: kTextPrimary)),
            ],
          ),
          const SizedBox(height: 4),
          Text('下次跟进：$nextTime',
              style: const TextStyle(fontSize: 12, color: kTextTertiary)),
          const Divider(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _transfer(follow),
                  icon: const Icon(Icons.swap_horiz, size: 16),
                  label: const Text('转移'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kPrimaryColor,
                    minimumSize: const Size(0, 34),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _share(follow),
                  icon: const Icon(Icons.share_outlined, size: 16),
                  label: const Text('分享'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kWarningColor,
                    minimumSize: const Size(0, 34),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => context.push('/follow-up/$id'),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('详情'),
                  style: FilledButton.styleFrom(
                    backgroundColor: kPrimaryColor.withOpacity(0.12),
                    foregroundColor: kPrimaryColor,
                    minimumSize: const Size(0, 34),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
