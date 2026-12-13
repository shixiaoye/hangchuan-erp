import 'package:go_router/go_router.dart';
import '../../common/navigator_key.dart';
import '../pages/login/login_page.dart';
import '../pages/main_scaffold.dart';
import '../pages/follow_up/follow_up_detail_page.dart';
import '../pages/contract/contract_detail_page.dart';
import '../pages/admin/admin_dashboard_page.dart';
import '../pages/admin/contract_review_page.dart';
import '../pages/admin/follow_up_manage_page.dart';
import '../pages/admin/production_progress_page.dart';
import '../pages/admin/warehouse_overview_page.dart';
import '../pages/admin/purchase_review_page.dart';
import '../pages/profile/profile_page.dart';
import '../pages/profile/change_password_page.dart';
import '../pages/profile/settings_page.dart';
import '../pages/notification/system_messages_page.dart';

class AppRouter {
  static final GoRouter router = GoRouter(
    navigatorKey: appNavigatorKey,
    initialLocation: '/login',
    routes: [
      // 登录页（无底部Tab）
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginPage(),
      ),

      // 主框架（带底部Tab）
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainScaffold(navigationShell: navigationShell);
        },
        branches: [
          // Tab 0: 经营看板
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin-dashboard',
                builder: (context, state) => const AdminDashboardPage(),
              ),
            ],
          ),
          // Tab 1: 合同审核
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/contract-review',
                builder: (context, state) => const ContractReviewPage(),
              ),
            ],
          ),
          // Tab 2: 跟进管理
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/follow-up-manage',
                builder: (context, state) => const FollowUpManagePage(),
              ),
            ],
          ),
          // Tab 3: 生产进度
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/production-progress',
                builder: (context, state) => const ProductionProgressPage(),
              ),
            ],
          ),
          // Tab 4: 仓库物料
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/warehouse-overview',
                builder: (context, state) => const WarehouseOverviewPage(),
              ),
            ],
          ),
          // Tab 5: 采购审核
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/purchase-review',
                builder: (context, state) => const PurchaseReviewPage(),
              ),
            ],
          ),
          // Tab 6: 我的（设置/退出登录/删除账户）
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

      // 跟进详情（无底部Tab，全屏页面）
      GoRoute(
        path: '/follow-up/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return FollowUpDetailPage(followUpId: id);
        },
      ),

      // 合同详情
      GoRoute(
        path: '/contract/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return ContractDetailPage(contractId: id);
        },
      ),

      // 系统消息（无底部Tab，全屏页面）
      GoRoute(
        path: '/system-messages',
        builder: (context, state) => const SystemMessagesPage(),
      ),

      // 修改密码（无底部Tab，全屏页面）
      GoRoute(
        path: '/change-password',
        builder: (context, state) => const ChangePasswordPage(),
      ),

      // 设置（无底部Tab，全屏页面）
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      ),
    ],
  );
}
