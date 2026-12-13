import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'common/utils/storage.dart';
import 'app/router/app_router.dart';
import 'common/navigator_key.dart';
import 'common/update/update_manager.dart';
import 'common/push/jpush_service.dart';
import 'app/providers/notification_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Storage.init();
  // 极光推送初始化（同步快速、失败不阻塞启动）
  await JpushService.init();
  // 收到推送时自动刷新系统消息未读数（悬浮按钮角标实时更新，无需切页）
  final notificationProvider = NotificationProvider();
  JpushService.onPushReceived = () {
    notificationProvider.refresh();
  };
  runApp(ProductionApp(notificationProvider: notificationProvider));
  // 启动后延迟检测版本升级（不阻塞启动流程）
  WidgetsBinding.instance.addPostFrameCallback((_) {
    UpdateManager.checkAndPrompt(
      appNavigatorKey.currentContext!,
      'production', // 端标识：production
    );
  });
}

class ProductionApp extends StatelessWidget {
  const ProductionApp({super.key, required this.notificationProvider});

  /// 全局系统消息未读状态（单例，供悬浮角标/我的页/极光回调共用）
  final NotificationProvider notificationProvider;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: notificationProvider),
      ],
      child: MaterialApp.router(
        title: '生产端 - Snowflake ERP',
        debugShowCheckedModeBanner: false,
        // 全局点击空白收起软键盘（覆盖所有页面与弹窗，输入框/按钮等子级手势优先，不受影响）
        builder: (context, child) => GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: child ?? const SizedBox.shrink(),
        ),
        locale: const Locale('zh', 'CN'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: null, // 使用系统默认字体
          colorSchemeSeed: const Color(0xFFFF9500),
          scaffoldBackgroundColor: const Color(0xFFF2F2F7),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFFD1D1D6),
                width: 0.5,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFFD1D1D6),
                width: 0.5,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        routerConfig: AppRouter.router,
      ),
    );
  }
}
