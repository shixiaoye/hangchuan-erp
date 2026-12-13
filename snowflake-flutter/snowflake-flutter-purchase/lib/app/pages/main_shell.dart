import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../common/theme/app_colors.dart';
import '../../common/utils/tab_refresh.dart';
import '../providers/notification_provider.dart';

class MainShell extends StatefulWidget {
  final StatefulNavigationShell navigationShell;

  const MainShell({super.key, required this.navigationShell});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  @override
  void initState() {
    super.initState();
    // 进入主界面后拉取一次未读数，保证右侧悬浮按钮启动即正确显示角标
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<NotificationProvider>().refresh();
    });
  }

  // Tab 配置 — 复刻小程序采购端自定义 TabBar（工作台/采购单/供应商/我的）
  static const _tabs = [
    _TabItem(label: '工作台', icon: Icons.home_outlined, activeIcon: Icons.home, color: Color(0xFF007AFF)),
    _TabItem(label: '采购单', icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long, color: Color(0xFF34C759)),
    _TabItem(label: '供应商', icon: Icons.local_shipping_outlined, activeIcon: Icons.local_shipping, color: Color(0xFFFF9500)),
    _TabItem(label: '我的', icon: Icons.person_outline, activeIcon: Icons.person, color: Color(0xFF5856D6)),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final padding = MediaQuery.of(context).padding;
    const dockHeight = 82.0;
    final dockBottom = padding.bottom > 0 ? padding.bottom : 12.0;

    return Stack(
      children: [
        // 页面内容
        widget.navigationShell,
        // 右侧系统消息悬浮按钮（无未读时隐藏，有未读时滑入显示）
        _buildFloatingButton(context),
        // 浮起 Dock TabBar
        Positioned(
          left: 20,
          right: 20,
          bottom: dockBottom,
          child: Container(
            height: dockHeight,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.16),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
              // 液态玻璃高光边缘
              border: Border.all(color: Colors.white.withOpacity(0.6), width: 0.8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  // 液态玻璃：顶部高光、向下渐暗的磨砂质感
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withOpacity(0.55),
                        Colors.white.withOpacity(0.30),
                        Colors.white.withOpacity(0.18),
                      ],
                    ),
                  ),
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
      ],
    );
  }

  void _onTabTap(BuildContext context, int index) {
    final isSame = index == widget.navigationShell.currentIndex;
    widget.navigationShell.goBranch(
      index,
      initialLocation: isSame,
    );
    // 切换到其他 Tab 时，通知目标页重新拉取数据
    if (!isSame) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        TabRefresh.notify(index);
      });
    }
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

  Future<void> _gotoSystemMessages(BuildContext context) async {
    await context.push('/system-messages');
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
