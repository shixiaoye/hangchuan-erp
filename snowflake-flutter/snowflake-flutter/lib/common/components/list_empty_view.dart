import 'package:flutter/material.dart';

import 'empty_state.dart';

/// 列表空态/错误态占位
///
/// 直接用 EmptyState 顶掉列表会丢掉下拉刷新手势（无可滚动内容），
/// 这里包一层 RefreshIndicator + AlwaysScrollableScrollPhysics，
/// 保证「没数据」「加载失败」两种情况下用户都能主动刷新或重试。
class ListEmptyView extends StatelessWidget {
  final String message;

  /// 下拉刷新回调（必填：空态同样需要能刷新）
  final Future<void> Function() onRefresh;

  /// 加载失败时的重试回调；为空则不展示重试按钮（纯空数据场景）
  final VoidCallback? onRetry;

  final IconData icon;
  final EdgeInsets padding;

  const ListEmptyView({
    super.key,
    required this.message,
    required this.onRefresh,
    this.onRetry,
    this.icon = Icons.inbox_outlined,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 140),
  });

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        children: [
          // 留出顶部间距，让空态在大致居中位置展示
          const SizedBox(height: 60),
          EmptyState(message: message, icon: icon, onRetry: onRetry),
        ],
      ),
    );
  }
}
