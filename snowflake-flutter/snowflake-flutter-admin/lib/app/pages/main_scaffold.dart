import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../common/theme/app_colors.dart';
import '../../app/providers/tab_provider.dart';
import '../../app/providers/notification_provider.dart';
import '../../app/providers/auth_provider.dart';
import '../../common/push/jpush_service.dart';

class MainScaffold extends StatefulWidget {
  final StatefulNavigationShell navigationShell;

  const MainScaffold({super.key, required this.navigationShell});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold>
    with SingleTickerProviderStateMixin {
  // Dock Tab 配置（管理端：看板 / 功能 / 我的）
  // branchIndex: 对应的 StatefulShellBranch 下标；-1 表示「功能」（扇形展开，圆形凸起按钮承载）
  static const _tabs = [
    _TabItem(label: '看板', branchIndex: 0, icon: Icons.dashboard_outlined, activeIcon: Icons.dashboard, color: Color(0xFF586CF4)),
    _TabItem(label: '功能', branchIndex: -1, icon: Icons.add, activeIcon: Icons.add, color: Color(0xFF5856D6)),
    _TabItem(label: '我的', branchIndex: 6, icon: Icons.person_outline, activeIcon: Icons.person, color: Color(0xFF5856D6)),
  ];

  /// 扇形菜单项（从左到右：合同/跟进/生产/仓库/采购，对应 branch 1-5）
  static const _fanItems = [
    _FanItem(label: '合同', branchIndex: 1, icon: Icons.description_outlined, color: Color(0xFFFF2D55)),
    _FanItem(label: '跟进', branchIndex: 2, icon: Icons.speaker_notes_outlined, color: Color(0xFFFF9500)),
    _FanItem(label: '生产', branchIndex: 3, icon: Icons.factory_outlined, color: Color(0xFF34C759)),
    _FanItem(label: '仓库', branchIndex: 4, icon: Icons.inventory_2_outlined, color: Color(0xFF007AFF)),
    _FanItem(label: '采购', branchIndex: 5, icon: Icons.shopping_cart_outlined, color: Color(0xFFAF52DE)),
  ];

  /// 扇形菜单项角度（度，从左到右 130°→50°，生产在顶部 90°）
  /// 最外侧 50° 上仰：保证扇叶整体高于 Dock（否则会被 Dock 遮挡）
  static const _fanAngles = [130.0, 110.0, 90.0, 70.0, 50.0];

  /// 扇形展开半径（中心按钮到扇叶按钮的距离，越大扇叶间隙越大）
  static const _fanRadius = 160.0;

  /// 「功能」收纳的分支下标（在这些分支下 Dock「功能」高亮）
  static const _fanBranchIndexes = {1, 2, 3, 4, 5};

  /// 扇形展开动画控制器 + 各扇叶错峰动画
  late final AnimationController _fanController;
  late final List<Animation<double>> _fanAnimations;
  bool _fanOpen = false;

  @override
  void initState() {
    super.initState();
    _fanController = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
    // 每片扇叶依次延迟展开（错峰 + 回弹曲线），end 不能超过 1.0
    _fanAnimations = List.generate(_fanItems.length, (i) {
      final start = i * 0.11;
      final end = (start + 0.6).clamp(0.0, 1.0);
      return CurvedAnimation(
        parent: _fanController,
        curve: Interval(start, end, curve: Curves.easeOutBack),
      );
    });
    // 进入主界面后拉取一次未读数，保证悬浮铃铛启动即正确显示角标
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<NotificationProvider>().refresh(
            auth: context.read<AuthProvider>(),
          );
    });
    // 收到极光推送时实时刷新未读角标（App 前台推送到达/点击通知）
    JpushService.addReceiveCallback(_onPushReceived);
  }

  /// 收到推送后刷新未读角标
  void _onPushReceived() {
    if (!mounted) return;
    context.read<NotificationProvider>().refresh(
          auth: context.read<AuthProvider>(),
        );
  }

  @override
  void dispose() {
    JpushService.removeReceiveCallback(_onPushReceived);
    _fanController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final padding = MediaQuery.of(context).padding;
    final size = MediaQuery.of(context).size;
    const dockHeight = 82.0;
    final dockBottom = padding.bottom > 0 ? padding.bottom : 12.0;

    return Stack(
      children: [
        // Dock 浮在内容之上，无底部留白（真正悬浮效果）
        widget.navigationShell,
        // 扇形菜单（展开时：遮罩 + 扇叶按钮）
        if (_fanOpen || _fanController.isAnimating) _buildFanMenu(padding),
        // 系统消息悬浮铃铛（Dock 上方），带未读角标
        _buildMessageButton(padding),
        // 浮起 Dock
        Positioned(
          left: 20,
          right: 20,
          bottom: dockBottom,
          child: Container(
            height: dockHeight,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 32,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
              border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                child: Container(
                  color: Colors.white.withOpacity(0.6),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: List.generate(_tabs.length, (index) {
                      final tab = _tabs[index];
                      // 中间「功能」由凸起按钮承载，Dock 内对应位置留白
                      if (tab.branchIndex < 0) {
                        return const Expanded(child: SizedBox());
                      }
                      final isActive = tab.branchIndex == widget.navigationShell.currentIndex;
                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _onTabTap(context, tab.branchIndex),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 4),
                              // 图标容器
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  color: isActive ? tab.color.withOpacity(0.1) : Colors.transparent,
                                ),
                                child: Icon(
                                  isActive ? tab.activeIcon : tab.icon,
                                  size: 22,
                                  color: isActive ? tab.color : kTabInactiveColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              // 文字标签
                              Text(
                                tab.label,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                                  color: isActive ? tab.color : kTabInactiveColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              // 激活指示器圆点
                              Container(
                                width: 4,
                                height: 4,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isActive ? tab.color : Colors.transparent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ),
          ),
        ),
        // 中间凸起功能按钮（轻微凸起于 Dock，与 Dock 融为一体，点击展开扇形菜单）
        Positioned(
          left: size.width / 2 - 26,
          bottom: dockBottom + 24,
          child: _buildFanCenterButton(),
        ),
      ],
    );
  }

  /// 「功能」是否高亮：扇形展开中，或处于收纳分支（合同/跟进/生产/仓库/采购）
  bool get _isFanActive =>
      _fanOpen || _fanBranchIndexes.contains(widget.navigationShell.currentIndex);

  /// 圆形凸起功能按钮：渐变圆 + 加号图标（展开时旋转 45° 变关闭态）
  /// 大部分嵌入 Dock（仅顶部轻微凸出 10px），保持整体感
  Widget _buildFanCenterButton() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _onTabTap(context, -1),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedRotation(
            turns: _fanOpen ? 0.125 : 0,
            duration: const Duration(milliseconds: 250),
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFF5856D6), Color(0xFF7B79E8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(
                  color: _isFanActive ? Colors.white : Colors.white.withOpacity(0.6),
                  width: _isFanActive ? 2 : 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF5856D6).withOpacity(_isFanActive ? 0.4 : 0.25),
                    blurRadius: _isFanActive ? 14 : 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Icon(
                _fanOpen ? Icons.close : Icons.add,
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
          const SizedBox(height: 2),
          // Dock 内文字标签
          Text(
            '功能',
            style: TextStyle(
              fontSize: 10,
              fontWeight: _isFanActive ? FontWeight.w600 : FontWeight.w400,
              color: _isFanActive ? const Color(0xFF5856D6) : kTabInactiveColor,
            ),
          ),
        ],
      ),
    );
  }

  /// 扇形菜单：半透明遮罩 + 以「功能」按钮为圆心的 5 片扇叶
  Widget _buildFanMenu(EdgeInsets padding) {
    final size = MediaQuery.of(context).size;
    final dockBottom = padding.bottom > 0 ? padding.bottom : 12.0;
    // 圆心 = Dock 中心「功能」按钮位置
    final cx = size.width / 2;
    final cy = size.height - dockBottom - 41;

    return Stack(
      children: [
        // 遮罩：点击空白收起扇形
        // 注意：收起动画期间 _buildFanMenu 仍挂在树上（isAnimating），
        // 必须用 IgnorePointer 在 _fanOpen=false 瞬间放行点击，
        // 否则 opaque 的 GestureDetector 会以透明全屏态拦截新页面所有操作
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !_fanOpen,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closeFan,
              child: AnimatedOpacity(
                opacity: _fanOpen ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: Container(color: Colors.black.withOpacity(0.25)),
              ),
            ),
          ),
        ),
        // 扇叶按钮（错峰展开动画）
        ...List.generate(_fanItems.length, (i) {
          final item = _fanItems[i];
          return AnimatedBuilder(
            animation: _fanAnimations[i],
            builder: (context, child) {
              final t = _fanAnimations[i].value;
              // 注意：easeOutBack 回弹会超出 1.0（overshoot），不能再次传给 Curve.transform（有 [0,1] 断言），
              // 直接使用即可——半径/缩放略超目标正是回弹效果；透明度需 clamp 保底
              final angle = _fanAngles[i] * math.pi / 180;
              final radius = _fanRadius * t;
              final dx = math.cos(angle) * radius;
              final dy = -math.sin(angle) * radius;
              return Positioned(
                left: cx + dx - 24,
                top: cy + dy - 24,
                child: Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: 0.5 + 0.5 * t,
                    child: _buildFanButton(item, () => _onFanItemTap(item.branchIndex)),
                  ),
                ),
              );
            },
          );
        }),
      ],
    );
  }

  /// 扇叶按钮：圆形图标 + 下方文字标签
  Widget _buildFanButton(_FanItem item, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.92),
              shape: BoxShape.circle,
              border: Border.all(color: item.color.withOpacity(0.25), width: 1),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 12, offset: const Offset(0, 4)),
              ],
            ),
            child: Icon(item.icon, size: 22, color: item.color),
          ),
          const SizedBox(height: 4),
          // 文字标签：白底胶囊衬底 + 深色文字，保证任何背景下都清晰
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.85),
              borderRadius: BorderRadius.circular(9),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 6, offset: const Offset(0, 2)),
              ],
            ),
            child: Text(
              item.label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
            ),
          ),
        ],
      ),
    );
  }

  /// 系统消息入口：悬浮铃铛（未读角标跟随 NotificationProvider）
  /// 向上悬浮于 Dock 上方，无未读消息时淡出隐藏
  Widget _buildMessageButton(EdgeInsets padding) {
    final dockBottom = padding.bottom > 0 ? padding.bottom : 12.0;
    return Positioned(
      right: 24,
      bottom: dockBottom + 122,
      child: Consumer<NotificationProvider>(
        builder: (context, notifier, _) {
          final unread = notifier.unreadCount;
          // 无未读或扇形展开时隐藏（避免与扇叶重叠挤压）
          final hasUnread = unread > 0 && !_fanOpen;
          return AnimatedOpacity(
            opacity: hasUnread ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: IgnorePointer(
              ignoring: !hasUnread,
              child: GestureDetector(
                onTap: () {
                  if (_fanOpen) _closeFan();
                  // 进入系统消息前刷新未读数
                  notifier.refresh(auth: context.read<AuthProvider>());
                  context.push('/system-messages');
                },
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(Icons.notifications_none,
                          color: kTextPrimary, size: 22),
                      if (hasUnread)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: const BoxDecoration(
                              color: Color(0xFFFF3B30),
                              borderRadius: BorderRadius.all(Radius.circular(9)),
                            ),
                            constraints: const BoxConstraints(minWidth: 16),
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _onTabTap(BuildContext context, int branchIndex) {
    // 「功能」：展开/收起扇形菜单
    if (branchIndex < 0) {
      _toggleFan();
      return;
    }
    if (_fanOpen) _closeFan();
    context.read<TabRefreshNotifier>().triggerRefresh();
    widget.navigationShell.goBranch(
      branchIndex,
      initialLocation: branchIndex == widget.navigationShell.currentIndex,
    );
  }

  /// 点击扇叶：收起扇形并切换到对应分支
  void _onFanItemTap(int branchIndex) {
    _closeFan();
    context.read<TabRefreshNotifier>().triggerRefresh();
    widget.navigationShell.goBranch(
      branchIndex,
      initialLocation: branchIndex == widget.navigationShell.currentIndex,
    );
  }

  void _toggleFan() {
    setState(() => _fanOpen = !_fanOpen);
    if (_fanOpen) {
      _fanController.forward();
    } else {
      _fanController.reverse();
    }
  }

  void _closeFan() {
    if (!_fanOpen) return;
    setState(() => _fanOpen = false);
    _fanController.reverse();
  }
}

class _TabItem {
  final String label;
  final int branchIndex;
  final IconData icon;
  final IconData activeIcon;
  final Color color;

  const _TabItem({
    required this.label,
    required this.branchIndex,
    required this.icon,
    required this.activeIcon,
    required this.color,
  });
}

class _FanItem {
  final String label;
  final int branchIndex;
  final IconData icon;
  final Color color;

  const _FanItem({
    required this.label,
    required this.branchIndex,
    required this.icon,
    required this.color,
  });
}
