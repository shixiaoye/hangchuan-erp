import 'package:go_router/go_router.dart';
import '../../common/navigator_key.dart';
import '../pages/main_shell.dart';
import '../pages/login_page.dart';
import '../pages/home/home_page.dart';
import '../pages/warehouse/warehouse_home_page.dart';
import '../pages/warehouse/warehouse_stock_detail_page.dart';
import '../pages/warehouse/inbound_list_page.dart';
import '../pages/warehouse/inbound_detail_page.dart';
import '../pages/warehouse/manual_inbound_page.dart';
import '../pages/warehouse/outbound_list_page.dart';
import '../pages/warehouse/outbound_detail_page.dart';
import '../pages/warehouse/outbound_create_page.dart';
import '../pages/warehouse/material_stock_page.dart';
import '../pages/warehouse/material_detail_page.dart';
import '../pages/warehouse/stock_check_page.dart';
import '../pages/warehouse/stock_check_detail_page.dart';
import '../pages/warehouse/requisition_list_page.dart';
import '../pages/warehouse/requisition_detail_page.dart';
import '../pages/warehouse/requisition_create_page.dart';
import '../pages/warehouse/submit_list_page.dart';
import '../pages/warehouse/submit_detail_page.dart';
import '../pages/warehouse/submit_inbound_page.dart';
import '../pages/profile/profile_page.dart';
import '../pages/profile/change_password_page.dart';
import '../pages/profile/settings_page.dart';
import '../pages/notification/system_messages_page.dart';

class AppRouter {
  static final GoRouter router = GoRouter(
    navigatorKey: appNavigatorKey,
    initialLocation: '/login',
    routes: [
      // 登录页（无底部 Tab）
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),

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
          // Tab 1: 仓库管理
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/warehouse',
                builder: (context, state) => const WarehouseHomePage(),
              ),
            ],
          ),
          // Tab 2: 物料管理
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/material-stock',
                builder: (context, state) => const MaterialStockPage(),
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

      // 子页面（无底部 Tab，全屏）
      GoRoute(
        path: '/warehouse/inbound-list',
        builder: (context, state) => const InboundListPage(),
      ),
      // 入库单详情：明细行数由数据决定，从列表页浮层拆为独立页面
      GoRoute(
        path: '/warehouse/inbound-detail',
        builder: (context, state) => InboundDetailPage(
          id: int.tryParse(state.uri.queryParameters['id'] ?? '') ?? 0,
        ),
      ),
      // 手动入库：明细由用户动态添加，从列表页弹窗拆为独立页面
      GoRoute(
        path: '/warehouse/manual-inbound',
        builder: (context, state) => const ManualInboundPage(),
      ),
      GoRoute(
        path: '/warehouse/outbound-list',
        builder: (context, state) => const OutboundListPage(),
      ),
      // 出库单详情：明细/日志行数由数据决定，从列表页浮层拆为独立页面
      GoRoute(
        path: '/warehouse/outbound-detail',
        builder: (context, state) => OutboundDetailPage(
          id: int.tryParse(state.uri.queryParameters['id'] ?? '') ?? 0,
        ),
      ),
      // 出库登记：明细由用户动态添加，从列表页弹窗拆为独立页面
      GoRoute(
        path: '/warehouse/outbound-create',
        builder: (context, state) => const OutboundCreatePage(),
      ),
      GoRoute(
        path: '/warehouse/stock-check',
        builder: (context, state) => const StockCheckPage(),
      ),
      GoRoute(
        path: '/warehouse/stock-check-detail',
        builder: (context, state) => StockCheckDetailPage(
          id: int.tryParse(state.uri.queryParameters['id'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: '/warehouse/requisition-list',
        builder: (context, state) => const RequisitionListPage(),
      ),
      // 领料单详情：明细行数由数据决定，从列表页浮层拆为独立页面
      GoRoute(
        path: '/warehouse/requisition-detail',
        builder: (context, state) => RequisitionDetailPage(
          id: int.tryParse(state.uri.queryParameters['id'] ?? '') ?? 0,
        ),
      ),
      // 领料登记：明细由用户动态添加，从列表页弹窗拆为独立页面
      GoRoute(
        path: '/warehouse/requisition-create',
        builder: (context, state) => const RequisitionCreatePage(),
      ),
      GoRoute(
        path: '/warehouse/submit-list',
        builder: (context, state) => const SubmitListPage(),
      ),
      GoRoute(
        path: '/warehouse/submit-detail',
        builder: (context, state) => SubmitDetailPage(
          id: int.tryParse(state.uri.queryParameters['id'] ?? '') ?? 0,
        ),
      ),
      // 确认入库/处理差异：26 行×5 输入的长录入，从详情页弹窗拆为独立页面（返回 true 表示已提交，详情页需刷新）
      GoRoute(
        path: '/warehouse/submit-inbound',
        builder: (context, state) => SubmitInboundPage(
          id: int.tryParse(state.uri.queryParameters['id'] ?? '') ?? 0,
        ),
      ),
      // 仓库库存详情：库存物料行数由数据决定，从仓库管理页居中浮层拆为独立页面
      // （仓库基础信息经 extra 传入，库存明细页内请求）
      GoRoute(
        path: '/warehouse/stock-detail',
        builder: (context, state) => WarehouseStockDetailPage(
          warehouse: (state.extra as Map<String, dynamic>?) ?? const {},
        ),
      ),
      // 物料详情：各仓库存行数由数据决定，从列表页居中弹窗拆为独立页面
      // （接口无单条查询，列表项整体经 extra 传入）
      GoRoute(
        path: '/warehouse/material-detail',
        builder: (context, state) => MaterialDetailPage(
          material: (state.extra as Map<String, dynamic>?) ?? const {},
        ),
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

      // 系统消息（极光推送通知）
      GoRoute(
        path: '/system-messages',
        builder: (context, state) => const SystemMessagesPage(),
      ),
    ],
  );
}
