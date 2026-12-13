import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:warehouse_app/app/pages/warehouse/warehouse_home_page.dart';
import 'package:warehouse_app/common/utils/storage.dart';

void main() {
  testWidgets('仓库管理页面结构完整渲染', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await Storage.init();
    final router = GoRouter(
      initialLocation: '/warehouse',
      routes: [
        GoRoute(
          path: '/warehouse',
          builder: (context, state) => const WarehouseHomePage(),
        ),
        GoRoute(
          path: '/warehouse/inbound-list',
          builder: (context, state) => const Scaffold(body: Text('inbound-list')),
        ),
        GoRoute(
          path: '/warehouse/outbound-list',
          builder: (context, state) => const Scaffold(body: Text('outbound-list')),
        ),
        GoRoute(
          path: '/warehouse/stock-check',
          builder: (context, state) => const Scaffold(body: Text('stock-check')),
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump(const Duration(seconds: 1));

    // 库存概览 + 统计项
    expect(find.text('库存概览'), findsOneWidget);
    expect(find.text('物料种类'), findsOneWidget);
    expect(find.text('库存总量'), findsOneWidget);
    expect(find.text('仓库数量'), findsOneWidget);

    // 预警入口
    expect(find.textContaining('预警'), findsWidgets);

    // 快捷操作标题 + 3 个入口
    expect(find.text('快捷操作'), findsOneWidget);
    expect(find.text('入库记录'), findsOneWidget);
    expect(find.text('出库记录'), findsOneWidget);
    expect(find.text('盘点管理'), findsOneWidget);

    // 仓库列表标题 + 空状态（无数据时）
    expect(find.text('仓库列表'), findsOneWidget);
    expect(find.text('暂无仓库数据'), findsOneWidget);

    // 无溢出错误
    expect(tester.takeException(), isNull);
  });
}
