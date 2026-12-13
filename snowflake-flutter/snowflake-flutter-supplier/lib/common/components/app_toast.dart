import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Toast 类型（决定颜色与图标）：成功绿 / 错误红 / 警告黄 / 普通蓝
enum AppToastType { success, error, warning, info }

/// 全局统一 Toast：从屏幕**上方**弹出，按语义着色，7 端共用同一份实现。
///
/// 用法：
///   AppToast.show(context, '保存成功');                                  // 依文案自动判定类型
///   AppToast.show(context, '网络异常，请稍后重试', type: AppToastType.error);
///   AppToast.warning(context, '库存不足');                                // 显式指定
///
/// 采用 Overlay 实现（而非 SnackBar）：位置固定在状态栏下方，不受底部导航栏、
/// 键盘遮挡，且能覆盖在弹窗之上；同一时刻只保留最后一条，避免堆叠。
class AppToast {
  AppToast._();

  static OverlayEntry? _entry;

  /// 弹出一条 Toast。[type] 省略时按 [message] 关键词自动判定语义。
  static void show(
    BuildContext context,
    String message, {
    AppToastType? type,
    Duration? duration,
  }) {
    if (message.trim().isEmpty || !context.mounted) return;
    // 取不到 Overlay（路由已销毁）时静默丢弃，避免断言崩溃
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final resolved = type ?? _detect(message);
    // 顶掉上一条，避免连续操作时堆叠
    _entry?.remove();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ToastCard(
        message: message,
        toastType: resolved,
        duration: duration ?? _defaultDuration(resolved),
        onFinished: () {
          if (_entry == entry) _entry = null;
          // 已被新 Toast 顶替时不重复 remove
          if (entry.mounted) entry.remove();
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  /// 主动关闭当前 Toast（页面销毁、登录跳转时使用）
  static void dismiss() {
    _entry?.remove();
    _entry = null;
  }

  static void success(BuildContext context, String message, {Duration? duration}) =>
      show(context, message, type: AppToastType.success, duration: duration);

  static void error(BuildContext context, String message, {Duration? duration}) =>
      show(context, message, type: AppToastType.error, duration: duration);

  static void warning(BuildContext context, String message, {Duration? duration}) =>
      show(context, message, type: AppToastType.warning, duration: duration);

  static void info(BuildContext context, String message, {Duration? duration}) =>
      show(context, message, type: AppToastType.info, duration: duration);

  static Duration _defaultDuration(AppToastType type) => type == AppToastType.error
      ? const Duration(milliseconds: 2600)
      : const Duration(milliseconds: 2000);

  /// 文案关键词 -> 语义类型（调用方未显式指定 type 时兜底）
  static AppToastType _detect(String message) {
    if (RegExp(r'(成功|完成|(已|审核)通过|已(保存|提交|删除|取消|发送|更新|标记|复制|添加|同步|创建|生成))').hasMatch(message)) {
      return AppToastType.success;
    }
    if (RegExp(r'(警告|注意|风险|不足|预警|即将|提醒|待(审核|处理|收货|提交)|驳回|退回|拒绝|停用|过期)')
        .hasMatch(message)) {
      return AppToastType.warning;
    }
    if (RegExp(r'(失败|错误|不能|不可|为空|不合法|未授权|无权限|不存在|异常|超时|校验|请(输入|选择|填写|检查|确认|登录|稍后))')
        .hasMatch(message)) {
      return AppToastType.error;
    }
    return AppToastType.info;
  }
}

class _ToastCard extends StatefulWidget {
  const _ToastCard({
    required this.message,
    required this.toastType,
    required this.duration,
    required this.onFinished,
  });

  final String message;
  final AppToastType toastType;
  final Duration duration;
  final VoidCallback onFinished;

  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    reverseDuration: const Duration(milliseconds: 180),
  );
  late final Animation<double> _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, -0.7),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    // 必须在此显式启动：写成 `late final Timer _timer = Timer(...)` 会被惰性初始化
    // 拖到 dispose() 首次读取时才创建，定时器形同虚设，Toast 永不自动消失。
    _timer = Timer(widget.duration, _close);
  }

  Future<void> _close() async {
    if (!mounted) return;
    await _controller.reverse();
    if (!mounted) return;
    widget.onFinished();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// (背景色, 图标) —— 纯色底 + 白字，与各端主题色板一致
  static (Color, IconData) _styleOf(AppToastType type) => switch (type) {
        AppToastType.success => (kSuccessColor, Icons.check_circle_outline_rounded),
        AppToastType.error => (kErrorColor, Icons.error_outline_rounded),
        AppToastType.warning => (kWarningColor, Icons.warning_amber_rounded),
        AppToastType.info => (kInfoColor, Icons.info_outline_rounded),
      };

  @override
  Widget build(BuildContext context) {
    final (color, icon) = _styleOf(widget.toastType);
    final maxWidth = MediaQuery.sizeOf(context).width - 48;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.topCenter,
              child: FadeTransition(
                opacity: _fade,
                child: SlideTransition(
                  position: _slide,
                  child: Semantics(
                    liveRegion: true,
                    child: GestureDetector(
                      onTap: _close,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxWidth),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: color.withValues(alpha: 0.32),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: 19, color: Colors.white),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  widget.message,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white,
                                    height: 1.3,
                                  ),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
