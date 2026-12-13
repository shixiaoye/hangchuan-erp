import 'package:go_router/go_router.dart';
import '../../common/navigator_key.dart';
import '../pages/login/login_page.dart';
import '../pages/main_scaffold.dart';
import '../pages/home/home_page.dart';
import '../pages/customer/customer_list_page.dart';
import '../pages/customer/customer_detail_page.dart';
import '../pages/customer/customer_edit_page.dart';
import '../pages/follow_up/follow_up_list_page.dart';
import '../pages/follow_up/follow_up_detail_page.dart';
import '../pages/follow_up/follow_up_create_page.dart';
import '../models/follow_up.dart';
import '../pages/contract/contract_list_page.dart';
import '../pages/contract/contract_detail_page.dart';
import '../pages/contract/contract_edit_page.dart';
import '../pages/intent/intent_detail_page.dart';
import '../pages/intent/intent_edit_page.dart';
import '../pages/intent/intent_list_page.dart';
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
          // Tab 0: 工作台
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomePage(),
              ),
            ],
          ),
          // Tab 1: 客户
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/customer',
                builder: (context, state) => const CustomerListPage(),
              ),
            ],
          ),
          // Tab 2: 跟进
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/follow-up',
                builder: (context, state) => FollowUpListPage(
                  // 工作台“完成跟进”等入口可通过 ?status=6 直接定位筛选结果
                  initialStatus:
                      int.tryParse(state.uri.queryParameters['status'] ?? ''),
                ),
              ),
            ],
          ),
          // Tab 3: 合同
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/contract',
                builder: (context, state) => const ContractListPage(),
              ),
            ],
          ),
          // Tab 4: 我的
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

      // 客户详情/编辑（无底部Tab，全屏页面）
      GoRoute(
        path: '/customer/create',
        builder: (context, state) => const CustomerEditPage(),
      ),
      GoRoute(
        path: '/customer/edit/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return CustomerEditPage(customerId: id);
        },
      ),
      GoRoute(
        path: '/customer/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return CustomerDetailPage(customerId: id);
        },
      ),

      // 跟进详情/新建
      GoRoute(
        path: '/follow-up/create',
        builder: (context, state) {
          final detail = state.extra as FollowUpDetail?;
          // 从详情页跳转时只传递客户上下文，不传递跟进记录 ID（不触发编辑模式）
          return FollowUpCreatePage(
            customerId: detail?.customerId,
            companyName: detail?.companyName,
            contactName: detail?.contact,
            contactMobile: detail?.contactMobile,
          );
        },
      ),
      GoRoute(
        path: '/follow-up/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return FollowUpDetailPage(followUpId: id);
        },
      ),

      // 合同详情/编辑
      GoRoute(
        path: '/contract/create',
        builder: (context, state) {
          final intentId = int.tryParse(state.uri.queryParameters['intentId'] ?? '');
          final followId = int.tryParse(state.uri.queryParameters['followId'] ?? '');
          final customerId = int.tryParse(state.uri.queryParameters['customerId'] ?? '');
          return ContractEditPage(intentId: intentId, followId: followId, customerId: customerId);
        },
      ),
      GoRoute(
        path: '/contract/edit/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return ContractEditPage(contractId: id);
        },
      ),
      GoRoute(
        path: '/contract/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return ContractDetailPage(contractId: id);
        },
      ),

      // 意向新建/编辑/详情（静态路径必须先于动态段 :id 注册，
      // 否则 /intent/create 会被 /intent/:id 捕获导致 int.parse 崩溃）
      GoRoute(
        path: '/intent/create',
        builder: (context, state) {
          final customerId = int.tryParse(state.uri.queryParameters['customerId'] ?? '');
          return IntentEditPage(customerId: customerId);
        },
      ),
      GoRoute(
        path: '/intent/edit/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return IntentEditPage(intentId: id);
        },
      ),
      GoRoute(
        path: '/intent/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return IntentDetailPage(intentId: id);
        },
      ),
      GoRoute(
        path: '/intent-list',
        builder: (context, state) => const IntentListPage(),
      ),

      // 个人中心子页
      GoRoute(
        path: '/change-password',
        builder: (context, state) => const ChangePasswordPage(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      ),
      GoRoute(
        path: '/system-messages',
        builder: (context, state) => const SystemMessagesPage(),
      ),
    ],
  );
}
