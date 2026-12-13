import 'package:go_router/go_router.dart';
import '../../common/navigator_key.dart';
import '../pages/login_page.dart';
import '../pages/main_shell.dart';
import '../pages/home/home_page.dart';
import '../pages/home/submit_outbound_page.dart';
import '../pages/home/material_edit_page.dart';
import '../pages/home/temp_material.dart';
import '../pages/home/submit_history_page.dart';
import '../pages/home/submit_detail_page.dart';
import '../pages/home/replenish_outbound_page.dart';
import '../pages/home/purchase_order_list_page.dart';
import '../pages/home/purchase_order_detail_page.dart';
import '../pages/profile/profile_page.dart';
import '../pages/profile/settings_page.dart';
import '../pages/profile/change_password_page.dart';
import '../pages/notification/system_messages_page.dart';

/// 供应商端路由（对齐小程序 pkgSupplierPortal 8 个页面 + 底部 Dock 4 Tab）
class AppRouter {
  static final GoRouter router = GoRouter(
    navigatorKey: appNavigatorKey,
    initialLocation: '/login',
    routes: [
      // 登录页（无底部 Dock）
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginPage(),
      ),

      // 主框架（带底部液态玻璃 Dock）
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShell(navigationShell: navigationShell);
        },
        branches: [
          // Tab 0: 首页
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomePage(),
              ),
            ],
          ),
          // Tab 1: 采购订单
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/purchase-order-list',
                builder: (context, state) => PurchaseOrderListPage(
                  status: state.uri.queryParameters['status'],
                ),
              ),
            ],
          ),
          // Tab 2: 提交记录
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/submit-history',
                builder: (context, state) => SubmitHistoryPage(
                  status: state.uri.queryParameters['status'],
                  checkStatus: state.uri.queryParameters['checkStatus'],
                  replenishStatus:
                      state.uri.queryParameters['replenishStatus'],
                ),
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

      // 子页面（无底部 Dock，全屏）
      GoRoute(
        path: '/submit-outbound',
        builder: (context, state) {
          final q = state.uri.queryParameters;
          return SubmitOutboundPage(
            purchaseOrderId: q['purchaseOrderId'],
            purchaseOrderNo: q['purchaseOrderNo'] != null
                ? Uri.decodeComponent(q['purchaseOrderNo']!)
                : null,
          );
        },
      ),
      // 物料编辑：9 个输入字段且需键盘避让，从底部弹层拆为独立页面
      // （行数据经 extra 传入，保存时 pop 回新的 TempMaterial）
      GoRoute(
        path: '/material-edit',
        builder: (context, state) {
          final extra = (state.extra as Map<String, dynamic>?) ?? const {};
          return MaterialEditPage(
            isAdd: extra['isAdd'] == true,
            initial: (extra['initial'] as TempMaterial?) ?? TempMaterial(),
          );
        },
      ),
      GoRoute(
        path: '/submit-detail',
        builder: (context, state) {
          final id = int.tryParse(
                  state.uri.queryParameters['id'] ?? '') ??
              0;
          return SubmitDetailPage(id: id);
        },
      ),
      GoRoute(
        path: '/replenish-outbound',
        builder: (context, state) =>
            ReplenishOutboundPage(extra: state.extra as Map<String, dynamic>?),
      ),
      GoRoute(
        path: '/purchase-order-detail',
        builder: (context, state) {
          final id = int.tryParse(
                  state.uri.queryParameters['id'] ?? '') ??
              0;
          return PurchaseOrderDetailPage(id: id);
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      ),
      // 修改密码：3 个输入项且需要键盘避让，从居中弹窗拆为独立页面（返回 true 表示改成功）
      GoRoute(
        path: '/change-password',
        builder: (context, state) => const ChangePasswordPage(),
      ),
      GoRoute(
        path: '/system-messages',
        builder: (context, state) => const SystemMessagesPage(),
      ),
    ],
  );
}
