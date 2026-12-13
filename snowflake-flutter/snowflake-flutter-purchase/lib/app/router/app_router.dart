import 'package:go_router/go_router.dart';
import '../../common/navigator_key.dart';
import '../pages/main_shell.dart';
import '../pages/login_page.dart';
import '../pages/home/home_page.dart';
import '../pages/profile/profile_page.dart';
import '../pages/profile/change_password_page.dart';
import '../pages/orders/order_list_page.dart';
import '../pages/orders/order_detail_page.dart';
import '../pages/requests/request_list_page.dart';
import '../pages/requests/request_detail_page.dart';
import '../pages/requests/request_create_page.dart';
import '../pages/requests/split_page.dart';
import '../pages/suppliers/supplier_list_page.dart';
import '../pages/suppliers/supplier_detail_page.dart';
import '../pages/suppliers/supplier_form_page.dart';
import '../pages/suppliers/supplier_reset_pwd_page.dart';
import '../pages/shortage/shortage_pool_page.dart';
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

      // 主框架（带底部自定义 TabBar：工作台/采购单/供应商/我的）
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
          // Tab 1: 采购单
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/orders',
                builder: (context, state) => const OrderListPage(),
              ),
            ],
          ),
          // Tab 2: 供应商
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/suppliers',
                builder: (context, state) => const SupplierListPage(),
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

      // 采购订单详情
      GoRoute(
        path: '/orders/:id',
        builder: (context, state) => OrderDetailPage(
          id: int.parse(state.pathParameters['id']!),
        ),
      ),

      // 缺料待办（缺料池一键闭环）
      GoRoute(
        path: '/shortage',
        builder: (context, state) => const ShortagePoolPage(),
      ),

      // 采购申请列表（工作台快捷入口）
      GoRoute(
        path: '/requests',
        builder: (context, state) => const RequestListPage(),
      ),

      // 发起采购申请（工作台快捷入口）
      GoRoute(
        path: '/requests/create',
        builder: (context, state) => const RequestCreatePage(),
      ),

      // 采购申请详情
      GoRoute(
        path: '/requests/:id',
        builder: (context, state) => RequestDetailPage(
          id: int.parse(state.pathParameters['id']!),
        ),
      ),

      // 拆单分配供应商（申请已审核 → 按供应商生成订单下发）
      GoRoute(
        path: '/requests/:id/split',
        builder: (context, state) => SplitPage(
          id: int.parse(state.pathParameters['id']!),
        ),
      ),

      // 新增供应商（静态路由须在 /suppliers/:id 之前，否则被参数路由捕获）
      GoRoute(
        path: '/suppliers/create',
        builder: (context, state) => const SupplierFormPage(),
      ),

      // 供应商详情
      GoRoute(
        path: '/suppliers/:id',
        builder: (context, state) => SupplierDetailPage(
          id: int.parse(state.pathParameters['id']!),
        ),
      ),

      // 编辑供应商
      GoRoute(
        path: '/suppliers/:id/edit',
        builder: (context, state) => SupplierFormPage(
          id: int.parse(state.pathParameters['id']!),
        ),
      ),

      // 重置供应商登录密码：3 个输入项且需键盘避让，从居中 AlertDialog 拆为独立页面
      // （账号与名称经 extra 传入，避开再拉一次详情）
      GoRoute(
        path: '/suppliers/:id/reset-pwd',
        builder: (context, state) {
          final extra = (state.extra as Map<String, dynamic>?) ?? const {};
          return SupplierResetPwdPage(
            supplierId: int.parse(state.pathParameters['id']!),
            account: extra['account']?.toString() ?? '',
            supplierName: extra['supplierName']?.toString() ?? '',
          );
        },
      ),

      // 系统消息（极光推送通知）
      GoRoute(
        path: '/system-messages',
        builder: (context, state) => const SystemMessagesPage(),
      ),

      // 修改密码：3 个输入项且需要键盘避让，从居中弹窗拆为独立页面（返回 true 表示改成功）
      GoRoute(
        path: '/change-password',
        builder: (context, state) => const ChangePasswordPage(),
      ),
    ],
  );
}
