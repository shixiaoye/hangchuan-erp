import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:snowflake_app/app/pages/intent/intent_edit_page.dart';
import 'package:snowflake_app/app/providers/auth_provider.dart';
import 'package:snowflake_app/app/providers/intent_provider.dart';
import 'package:snowflake_app/app/router/app_router.dart';
import 'package:snowflake_app/common/utils/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // mock 本地存储（shared_preferences 在测试环境无原生实现）
    SharedPreferences.setMockInitialValues({});
    await Storage.init();
  });

  // 有限帧 pump：页面可能存在 CircularProgressIndicator 等无限动画，
  // pumpAndSettle 会因永不稳定而超时，故按固定帧数推进。
  Future<void> pumpFrames(WidgetTester tester, [int count = 10]) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  group('IntentEditPage 新建模式', () {
    testWidgets('渲染表单关键元素', (tester) async {
      // 测试结束前卸载页面树，释放动画 ticker
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      await tester.pumpWidget(
        const MaterialApp(home: IntentEditPage()),
      );
      // 等待 initState 的异步加载完成（网络失败被 try/catch 兜底）
      await pumpFrames(tester);

      // 标题
      expect(find.text('新建意向单'), findsOneWidget);
      // 客户选择
      expect(find.text('客户 *'), findsOneWidget);
      // 产品名称必填项
      expect(find.text('产品名称 *'), findsOneWidget);
      // 规格/数量/单位
      expect(find.text('产品规格'), findsOneWidget);
      expect(find.text('数量'), findsOneWidget);
      expect(find.text('单位'), findsOneWidget);
      // 日期
      expect(find.text('预计交付'), findsOneWidget);
      expect(find.text('合同截止'), findsOneWidget);
      // 提交按钮在表单底部，需滚动到视口内
      await tester.dragUntilVisible(
        find.text('提交意向单'),
        find.byType(ListView),
        const Offset(0, -200),
      );
      expect(find.text('提交意向单'), findsOneWidget);
      // 编辑模式才显示状态（新建模式不显示）
      expect(find.text('状态'), findsNothing);
    });
  });

  group('AppRouter 路由', () {
    testWidgets('意向新建/编辑路由可跳转', (tester) async {
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
            ChangeNotifierProvider(create: (_) => IntentProvider()),
          ],
          child: MaterialApp.router(routerConfig: AppRouter.router),
        ),
      );
      // 等待登录页网络请求（测试环境 mock 400 被 ApiClient 兜底）
      await pumpFrames(tester);

      // 新建意向
      AppRouter.router.go('/intent/create');
      await pumpFrames(tester);
      expect(find.text('新建意向单'), findsOneWidget);

      // 编辑意向（/intent/edit/:id 动态段）
      AppRouter.router.go('/intent/edit/1');
      await pumpFrames(tester);
      expect(find.text('编辑意向单'), findsOneWidget);

      // 意向详情页（网络失败时停留在 loading，但 NavBar 标题始终存在）
      AppRouter.router.go('/intent/1');
      await pumpFrames(tester);
      expect(find.text('意向详情'), findsOneWidget);
    });
  });
}
