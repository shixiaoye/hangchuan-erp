import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import '../../../common/components/nav_bar.dart';
import '../../../common/components/list_empty_view.dart';
import '../../../common/theme/app_colors.dart';
import '../../models/notification.dart';
import '../../api/notification_api.dart';
import '../../providers/notification_provider.dart';
import '../../providers/auth_provider.dart';
import '../../../common/components/app_toast.dart';

/// 系统消息列表页
/// 展示极光推送下发的系统消息，支持分页、下拉刷新、上拉加载更多、标记已读
class SystemMessagesPage extends StatefulWidget {
  const SystemMessagesPage({super.key});

  @override
  State<SystemMessagesPage> createState() => _SystemMessagesPageState();
}

class _SystemMessagesPageState extends State<SystemMessagesPage> {
  final _scrollController = ScrollController();

  final List<SysNotification> _messages = [];
  int _pageNum = 1;
  bool _hasMore = true;
  bool _loading = false;
  bool _loadMoreError = false;
  String? _listError;
  static const int _pageSize = 20;
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData(refresh: true);
      _loadUnreadCount();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadData(refresh: false);
    }
  }

  Future<void> _loadData({required bool refresh}) async {
    if (_loading) return;
    if (!refresh && (!_hasMore || _loadMoreError)) return;

    setState(() {
      _loading = true;
      _loadMoreError = false;
      if (refresh) {
        _pageNum = 1;
        _hasMore = true;
        _listError = null;
      }
    });

    // 必须传 receiverId：后端在 receiverId 为空时不做接收人过滤，会返回该端域下所有用户的消息
    final uid = context.read<AuthProvider>().user?.id;
    final res = await NotificationApi.list(
      pageNum: _pageNum,
      pageSize: _pageSize,
      receiverId: uid,
    );
    if (!mounted) return;

    if (res.isSuccess && res.data != null) {
      final rows = (res.data!['rows'] as List<dynamic>?)
              ?.map((e) => SysNotification.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [];
      final total = res.data!['total'] as int? ?? 0;
      setState(() {
        if (refresh) {
          _messages.clear();
          _messages.addAll(rows);
        } else {
          _messages.addAll(rows);
        }
        _hasMore = (_pageNum * _pageSize) < total;
        _pageNum++;
        _loading = false;
        _listError = null;
      });
    } else {
      setState(() {
        _loading = false;
        if (!refresh) _loadMoreError = true;
        if (refresh || _messages.isEmpty) _listError = res.msg ?? '消息加载失败';
      });
      AppToast.show(context, res.msg ?? '加载失败', type: AppToastType.error);
    }
  }

  /// 标记单条为已读
  Future<void> _markRead(SysNotification item) async {
    if (item.read) return;
    // 乐观更新 UI，失败再回滚
    final index = _messages.indexWhere((m) => m.id == item.id);
    setState(() {
      if (index >= 0) {
        final updated = SysNotification(
          id: item.id,
          title: item.title,
          content: item.content,
          type: item.type,
          senderId: item.senderId,
          receiverId: item.receiverId,
          isRead: '1',
          bizId: item.bizId,
          bizType: item.bizType,
          createTime: item.createTime,
        );
        _messages[index] = updated;
        if (_unreadCount > 0) _unreadCount--;
      }
    });
    final res = await NotificationApi.markRead(item.id);
    if (res.isSuccess && mounted) {
      context.read<NotificationProvider>().decrementUnread();
    } else if (!res.isSuccess && mounted) {
      // 失败回滚为未读（数量也要回滚，否则红点会持续漂移）
      setState(() {
        if (index >= 0) {
          _messages[index] = item;
          _unreadCount++;
        }
      });
      AppToast.show(context, res.msg ?? '操作失败', type: AppToastType.error);
    }
  }

  /// 加载当前用户未读数（用于「全部已读」按钮可用态）
  Future<void> _loadUnreadCount() async {
    final uid = context.read<AuthProvider>().user?.id;
    final res = await NotificationApi.unreadCount(receiverId: uid);
    if (res.isSuccess && res.data != null && mounted) {
      final count = (res.data!['unreadCount'] as num?)?.toInt() ?? 0;
      setState(() => _unreadCount = count);
    }
  }

  /// 全部标记已读
  Future<void> _markAllRead() async {
    if (_unreadCount <= 0) return;
    final uid = context.read<AuthProvider>().user?.id;
    final res = await NotificationApi.markAllRead(receiverId: uid);
    if (res.isSuccess && mounted) {
      // 本地将列表所有未读标记为已读
      setState(() {
        for (var i = 0; i < _messages.length; i++) {
          if (!_messages[i].read) {
            final m = _messages[i];
            _messages[i] = SysNotification(
              id: m.id,
              title: m.title,
              content: m.content,
              type: m.type,
              senderId: m.senderId,
              receiverId: m.receiverId,
              isRead: '1',
              bizId: m.bizId,
              bizType: m.bizType,
              createTime: m.createTime,
            );
          }
        }
        _unreadCount = 0;
      });
      context.read<NotificationProvider>().setUnread(0);
      AppToast.show(context, '已全部标记为已读');
    } else if (mounted) {
      AppToast.show(context, res.msg ?? '操作失败', type: AppToastType.error);
    }
  }

  /// 删除单条消息
  Future<void> _deleteMessage(SysNotification item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('删除消息'),
        content: const Text('确定要删除这条消息吗？删除后不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除', style: TextStyle(color: Color(0xFFFF3B30))),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final index = _messages.indexWhere((m) => m.id == item.id);
    setState(() {
      if (index >= 0) {
        if (!item.read) _unreadCount--;
        _messages.removeAt(index);
      }
    });
    final res = await NotificationApi.delete(item.id);
    if (res.isSuccess && mounted) {
      if (!item.read) context.read<NotificationProvider>().decrementUnread();
      AppToast.show(context, '已删除', type: AppToastType.success);
    } else if (!res.isSuccess && mounted) {
      // 失败回滚（未读数一并恢复）
      setState(() {
        if (index >= 0) _messages.insert(index, item);
        if (!item.read) _unreadCount++;
      });
      AppToast.show(context, res.msg ?? '删除失败', type: AppToastType.error);
    }
  }

  /// 格式化时间显示
  /// 后端返回 ISO8601（含 +08:00 时区标记），DateTime.parse 会转为 UTC，
  /// 直接取字段会差 8 小时，需 toLocal() 转回本地时区再展示
  String _formatTime(String? time) {
    if (time == null || time.isEmpty) return '';
    try {
      final dt = DateTime.parse(time).toLocal();
      final Y = dt.year.toString();
      final M = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return '$Y-$M-$d $h:$m';
    } catch (_) {
      return time.length >= 16 ? time.substring(5, 16) : time;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(
          title: '系统消息',
          showBack: true,
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: GestureDetector(
                onTap: _unreadCount > 0 ? _markAllRead : null,
                child: Text(
                  '全部已读',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: _unreadCount > 0
                        ? const Color(0xFF007AFF)
                        : const Color(0xFFC7C7CC),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading && _messages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_messages.isEmpty) {
      final error = _listError;
      return ListEmptyView(
        message: error ?? '暂无系统消息',
        onRefresh: () => _loadData(refresh: true),
        onRetry: error == null ? null : () => _loadData(refresh: true),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _loadData(refresh: true),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        itemCount: _messages.length + (_hasMore || _loading ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _messages.length) {
            // 加载更多 footer
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          return _buildMessageCard(_messages[index]);
        },
      ),
    );
  }

  /// 点击消息：先标已读，带 bizType/bizId 的消息再跳到对应业务详情
  Future<void> _onTapMessage(SysNotification item) async {
    final target = _resolveRoute(item);
    await _markRead(item);
    if (target != null && mounted) context.push(target);
  }

  /// 业务标识 → 详情页路径；无关联业务时返回 null（只当通知看）
  ///
  /// 约定 bizId 为主键 id（客户用 customerId，不是 companyId），不匹配的
  /// bizType 一律不跳，避免把错误 id 塞进详情页展示无关数据。
  String? _resolveRoute(SysNotification item) {
    final bizId = item.bizId;
    if (bizId == null || bizId <= 0) return null;
    switch ((item.bizType ?? '').toLowerCase()) {
      case 'contract':
      case 'contracts':
        return '/contract/$bizId';
      case 'follow':
      case 'followup':
      case 'follow_up':
      case 'follow-up':
        return '/follow-up/$bizId';
      case 'customer':
        return '/customer/$bizId';
      case 'intent':
        return '/intent/$bizId';
      default:
        return null;
    }
  }

  Widget _buildMessageCard(SysNotification item) {
    final read = item.read;
    // 已读：标题/内容用浅灰；未读：标题深色加粗 + 左侧红点
    final titleColor = read ? const Color(0xFF8E8E93) : const Color(0xFF1C1C1E);
    final contentColor = read ? const Color(0xFFAEAEB2) : const Color(0xFF3C3C43);
    final timeColor = read ? const Color(0xFFC7C7CC) : const Color(0xFF8E8E93);
    final target = _resolveRoute(item);

    return GestureDetector(
      onTap: () => _onTapMessage(item),
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: kCardGap),
        padding: const EdgeInsets.all(kCardPadding),
        // 已读条目调低玻璃浓度，靠卡片亮度也能扫出来（标题变灰是主信号）
        decoration: cardGlass(alpha: read ? 0.70 : 0.85),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题 + 未读红点
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!read) ...[
                  const Padding(
                    padding: EdgeInsets.only(top: 6, right: 8),
                    child: SizedBox(
                      width: 8,
                      height: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: Color(0xFFFF3B30), shape: BoxShape.circle),
                      ),
                    ),
                  ),
                ],
                Expanded(
                  child: Text(
                    item.title ?? '系统消息',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: read ? FontWeight.w500 : FontWeight.w600,
                      color: titleColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // 内容预览
            if (item.content != null && item.content!.isNotEmpty)
              Text(
                item.content!,
                style: TextStyle(fontSize: 14, color: contentColor, height: 1.5),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            const SizedBox(height: 10),
            // 底部时间
            Row(
              children: [
                const Text('🕐', style: TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                Text(
                  _formatTime(item.createTime),
                  style: TextStyle(fontSize: 12, color: timeColor),
                ),
                const Spacer(),
                if (target != null)
                  GestureDetector(
                    onTap: () => _onTapMessage(item),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        '查看详情 ›',
                        style: TextStyle(fontSize: 12, color: timeColor),
                      ),
                    ),
                  )
                else if (read)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text(
                      '已读',
                      style: TextStyle(fontSize: 12, color: timeColor),
                    ),
                  ),
                GestureDetector(
                  onTap: () => _deleteMessage(item),
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: const Color(0xFFC7C7CC),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
