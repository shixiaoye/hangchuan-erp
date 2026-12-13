import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../common/theme/app_colors.dart';
import '../../app/providers/tab_provider.dart';
import '../../app/providers/notification_provider.dart';
import '../../app/providers/auth_provider.dart';

/// 悬浮 Dock 本体高度（各 tab 页避让计算与 Dock 定位共用这一数据源）
const double kDockHeight = 82.0;

/// Dock 距屏幕底部的距离：有系统导航安全区时贴在安全区之上，否则留 12
double dockBottomInset(BuildContext context) {
  final bottom = MediaQuery.viewPaddingOf(context).bottom;
  return bottom > 0 ? bottom : 12.0;
}

/// 页面滚动容器底部需预留的高度 = 安全区 + Dock 高度 + 视觉间隙。
/// Dock 以 Stack 浮在内容之上，各 tab 页（工作台/客户/跟进/合同/我的）都要用本函数
/// 做 bottom padding，否则最后一条数据会被 Dock 盖住；写死数字在导航安全区较大的机型
///（三键导航可达 48）上同样会遮挡。
double dockReservedHeight(BuildContext context) =>
    dockBottomInset(context) + kDockHeight + 24.0;

class MainScaffold extends StatefulWidget {
  final StatefulNavigationShell navigationShell;

  const MainScaffold({super.key, required this.navigationShell});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  @override
  void initState() {
    super.initState();
    // 进入主界面后拉取一次未读数，保证右侧悬浮按钮启动即正确显示角标
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<NotificationProvider>().refresh(
            auth: context.read<AuthProvider>(),
          );
    });
  }

  // Tab 配置（每个 tab 独立强调色，复刻小程序）
  static const _tabs = [
    _TabItem(label: '工作台', icon: Icons.dashboard_outlined, activeIcon: Icons.dashboard, color: Color(0xFF007AFF)),
    _TabItem(label: '客户', icon: Icons.people_outline, activeIcon: Icons.people, color: Color(0xFF34C759)),
    _TabItem(label: '跟进', icon: Icons.speaker_notes_outlined, activeIcon: Icons.speaker_notes, color: Color(0xFFFF9500)),
    _TabItem(label: '合同', icon: Icons.description_outlined, activeIcon: Icons.description, color: Color(0xFFFF2D55)),
    _TabItem(label: '我的', icon: Icons.person_outline, activeIcon: Icons.person, color: Color(0xFF5856D6)),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final dockBottom = dockBottomInset(context);

    return Stack(
      children: [
        // Dock 浮在内容之上，无底部留白（真正悬浮效果）
        // 注意：内容页需自行按 dockReservedHeight(context) 预留底部空间
        widget.navigationShell,
        // 右侧系统消息悬浮按钮（默认隐藏未读入口，点击进入系统消息）
        _buildFloatingButton(context),
        // 浮起 Dock
        Positioned(
          left: 20,
          right: 20,
          bottom: dockBottom,
          child: Container(
            height: kDockHeight,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 32,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
              border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 0.5),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                child: Container(
                  color: Colors.white.withValues(alpha: 0.6),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: List.generate(_tabs.length, (index) {
                      final isActive = index == widget.navigationShell.currentIndex;
                      final tab = _tabs[index];
                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _onTabTap(context, index),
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
                                  color: isActive ? tab.color.withValues(alpha: 0.1) : Colors.transparent,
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
      ],
    );
  }

  void _onTabTap(BuildContext context, int index) {
    context.read<TabRefreshNotifier>().triggerRefresh();
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  /// 右侧系统消息悬浮按钮（默认隐藏在右侧屏幕，未读时滑入显示，点击进入系统消息）
  /// 无未读消息时滑出屏幕右侧隐藏；有未读时垂直居中偏下滑入显示，避免太靠上
  Widget _buildFloatingButton(BuildContext context) {
    return Consumer<NotificationProvider>(
      builder: (context, notif, _) {
        final unread = notif.unreadCount;
        final screenHeight = MediaQuery.of(context).size.height;
        final hasUnread = unread > 0;
        return AnimatedPositioned(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          right: hasUnread ? 0 : -52, // 无未读时滑出右侧屏幕
          top: screenHeight * 0.42,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _gotoSystemMessages(context),
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF007AFF).withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(-2, 2),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Icon(
                    Icons.notifications,
                    size: 26,
                    color: Colors.white,
                  ),
                  // 未读角标
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      height: 18,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF3B30),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Center(
                        child: Text(
                          unread > 99 ? '99+' : '$unread',
                          style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 进入系统消息页，返回后刷新未读数
  Future<void> _gotoSystemMessages(BuildContext context) async {
    await context.push('/system-messages');
    if (context.mounted) {
      context.read<NotificationProvider>().refresh(
            auth: context.read<AuthProvider>(),
          );
    }
  }
}

class _TabItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final Color color;

  const _TabItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.color,
  });
}
