import 'package:go_router/go_router.dart';
import '../pages/main_shell.dart';
import '../pages/login_page.dart';
import '../pages/home/home_page.dart';
import '../pages/shipping/shipping_list_page.dart';
import '../pages/shipping/shipping_create_page.dart';
import '../pages/shipping/shipping_detail_page.dart';
import '../pages/profile/profile_page.dart';

class AppRouter {
  static final GoRouter router = GoRouter(
    initialLocation: '/login',
    routes: [
      // 登录页（无底部 Tab）
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginPage(),
      ),

      // 主框架（带底部自定义 TabBar）
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShell(navigationShell: navigationShell);
        },
        branches: [
          // Tab 0: 工作台
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomePage(),
              ),
            ],
          ),
          // Tab 1: 发货单
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/shipping',
                builder: (context, state) => const ShippingListPage(),
              ),
            ],
          ),
          // Tab 2: 我的
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfilePage(),
              ),
            ],
          ),
        ],
      ),

      // ===== 子页面（无底部 Tab，全屏）=====

      // 新建发货（选订单 → 构件累加 → 车辆）
      GoRoute(
        path: '/shipping/create',
        builder: (context, state) => const ShippingCreatePage(),
      ),
      // 发货单详情
      GoRoute(
        path: '/shipping/:id',
        builder: (context, state) => ShippingDetailPage(
          id: int.parse(state.pathParameters['id']!),
        ),
      ),
    ],
  );
}
