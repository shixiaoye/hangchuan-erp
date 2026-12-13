import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../common/theme/app_colors.dart';
import '../providers/tab_provider.dart';

class MainShell extends StatefulWidget {
  final StatefulNavigationShell navigationShell;

  const MainShell({super.key, required this.navigationShell});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  // Tab 配置 — 发货端底部 TabBar
  static const _tabs = [
    _TabItem(
      label: '工作台',
      icon: Icons.dashboard_outlined,
      activeIcon: Icons.dashboard,
      color: kPrimaryColor,
    ),
    _TabItem(
      label: '发货单',
      icon: Icons.local_shipping_outlined,
      activeIcon: Icons.local_shipping,
      color: Color(0xFF007AFF),
    ),
    _TabItem(
      label: '我的',
      icon: Icons.person_outline,
      activeIcon: Icons.person,
      color: Color(0xFF34C759),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: _buildBody(context));
  }

  Widget _buildBody(BuildContext context) {
    final padding = MediaQuery.of(context).padding;
    const dockHeight = 82.0;
    final dockBottom = padding.bottom > 0 ? padding.bottom : 12.0;

    return Stack(
      children: [
        widget.navigationShell,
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
              border: Border.all(
                color: Colors.white.withOpacity(0.6),
                width: 0.8,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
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
                      final isActive =
                          index == widget.navigationShell.currentIndex;
                      final tab = _tabs[index];
                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _onTabTap(context, index),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 4),
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  color: isActive
                                      ? tab.color.withOpacity(0.1)
                                      : Colors.transparent,
                                ),
                                child: Icon(
                                  isActive ? tab.activeIcon : tab.icon,
                                  size: 22,
                                  color: isActive
                                      ? tab.color
                                      : kTabInactiveColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tab.label,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: isActive
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isActive
                                      ? tab.color
                                      : kTabInactiveColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Container(
                                width: 4,
                                height: 4,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isActive
                                      ? tab.color
                                      : Colors.transparent,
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
    // 通知 Tab 页面重新加载数据（indexedStack 会缓存页面，不会重新走 initState）
    context.read<TabRefreshNotifier>().triggerRefresh();
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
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
