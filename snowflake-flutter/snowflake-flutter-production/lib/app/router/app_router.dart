import 'package:go_router/go_router.dart';
import '../../common/navigator_key.dart';
import '../pages/main_shell.dart';
import '../pages/login_page.dart';
import '../pages/home/home_page.dart';
import '../pages/profile/profile_page.dart';
import '../pages/orders/order_list_page.dart';
import '../pages/orders/order_detail_page.dart';
import '../pages/orders/production_progress_page.dart';
import '../pages/orders/material_requisition_page.dart';
import '../pages/orders/component_inbound_page.dart';
import '../pages/boms/bom_list_page.dart';
import '../pages/boms/bom_detail_page.dart';
import '../pages/components/component_entry_page.dart';
import '../pages/components/component_list_page.dart';
import '../pages/components/component_detail_page.dart';
import '../pages/notification/system_messages_page.dart';

class AppRouter {
  static final GoRouter router = GoRouter(
    navigatorKey: appNavigatorKey,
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
          // Tab 1: 生产单
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/orders',
                builder: (context, state) => const OrderListPage(),
              ),
            ],
          ),
          // Tab 2: BOM清单
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/boms',
                builder: (context, state) => const BomListPage(),
              ),
            ],
          ),
          // Tab 3: 我的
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

      // 生产订单详情
      GoRoute(
        path: '/orders/:id',
        builder: (context, state) => OrderDetailPage(
          id: int.parse(state.pathParameters['id']!),
        ),
        routes: [
          // 构件列表（订单关联）
          GoRoute(
            path: 'components',
            builder: (context, state) => ComponentListPage(
              orderId: int.parse(state.pathParameters['id']!),
            ),
          ),
          // 领料申请（按吨）
          GoRoute(
            path: 'requisition',
            builder: (context, state) => MaterialRequisitionPage(
              orderId: int.parse(state.pathParameters['id']!),
            ),
          ),
          // 构件入库（按合同构件清单勾支数）
          GoRoute(
            path: 'inbound',
            builder: (context, state) => ComponentInboundPage(
              orderId: int.parse(state.pathParameters['id']!),
            ),
          ),
        ],
      ),

      // 生产进度（工作台入口：进行中订单列表 → 单击跳订单详情）
      GoRoute(
        path: '/production-progress',
        builder: (context, state) => const ProductionProgressPage(),
      ),

      // 构件管理（工作台入口：选进行中订单 → 构件列表）
      GoRoute(
        path: '/components',
        builder: (context, state) => const ComponentEntryPage(),
      ),

      // 构件详情（推进/返工/流转历史）
      GoRoute(
        path: '/components/:id',
        builder: (context, state) => ComponentDetailPage(
          id: int.parse(state.pathParameters['id']!),
        ),
      ),

      // BOM 详情（只读：审核/发起采购已移至 PC 端）
      GoRoute(
        path: '/boms/:id',
        builder: (context, state) => BomDetailPage(
          id: int.parse(state.pathParameters['id']!),
        ),
      ),
      // 系统消息（悬浮按钮/我的页入口，全屏）
      GoRoute(
        path: '/system-messages',
        builder: (context, state) => const SystemMessagesPage(),
      ),
    ],
  );
}
