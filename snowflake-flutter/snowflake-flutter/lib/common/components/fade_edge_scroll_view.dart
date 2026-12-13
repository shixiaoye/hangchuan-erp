import 'package:flutter/material.dart';

/// 横向滚动条的两端渐隐容器
///
/// 状态筛选、Tab 条这类横向列表在还能继续滑动时，尾部选项被硬切断，
/// 用户不容易察觉可以滑。这里根据当前滚动位置在左右两侧叠一层与背景同色的渐隐，
/// 滑到端点就收起对应一侧，只做视觉提示，不改变滚动行为。
class FadeEdgeScrollView extends StatefulWidget {
  /// 横向可滚动子组件（ListView / SingleChildScrollView 等）
  final Widget child;

  /// 渐隐遮罩颜色，需与所在区域背景一致
  final Color fadeColor;

  final double fadeWidth;

  const FadeEdgeScrollView({
    super.key,
    required this.child,
    this.fadeColor = const Color(0xFFF2F2F7),
    this.fadeWidth = 20,
  });

  @override
  State<FadeEdgeScrollView> createState() => _FadeEdgeScrollViewState();
}

class _FadeEdgeScrollViewState extends State<FadeEdgeScrollView> {
  bool _fadeLeft = false;
  bool _fadeRight = false;

  void _sync(ScrollMetrics metrics) {
    final left = metrics.extentBefore > 1;
    final right = metrics.extentAfter > 1;
    if (left == _fadeLeft && right == _fadeRight) return;
    setState(() {
      _fadeLeft = left;
      _fadeRight = right;
    });
  }

  /// [left] 为 true 时左侧不透明向右渐隐（靠左遮罩），否则为右侧遮罩
  Widget _mask(bool left) {
    final solid = widget.fadeColor;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: left ? [solid, solid.withValues(alpha: 0)]
                : [solid.withValues(alpha: 0), solid],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        _sync(n.metrics);
        return false;
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          _sync(n.metrics);
          return false;
        },
        child: Stack(
          children: [
            widget.child,
            if (_fadeLeft)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: widget.fadeWidth,
                child: _mask(true),
              ),
            if (_fadeRight)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: widget.fadeWidth,
                child: _mask(false),
              ),
          ],
        ),
      ),
    );
  }
}
