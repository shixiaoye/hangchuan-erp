import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'common/utils/storage.dart';
import 'common/theme/app_theme.dart';
import 'app/router/app_router.dart';
import 'app/providers/tab_provider.dart';
import 'app/providers/auth_provider.dart';
import 'app/providers/contract_provider.dart';
import 'app/providers/follow_up_provider.dart';
import 'app/providers/admin_dashboard_provider.dart';
import 'app/providers/notification_provider.dart';
import 'common/navigator_key.dart';
import 'common/push/jpush_service.dart';
import 'common/update/update_manager.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Storage.init();
  // 极光推送初始化（同步快速、失败不阻塞启动）
  await JpushService.init();
  runApp(const SnowflakeApp());
  // 启动后延迟检测版本升级（不阻塞启动流程），主界面渲染后再弹
  WidgetsBinding.instance.addPostFrameCallback((_) {
    UpdateManager.checkAndPrompt(
      appNavigatorKey.currentContext!,
      'admin', // 端标识：管理端
    );
  });
}

class SnowflakeApp extends StatelessWidget {
  const SnowflakeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => AdminDashboardProvider()),
        ChangeNotifierProvider(create: (_) => ContractProvider()),
        ChangeNotifierProvider(create: (_) => FollowUpProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => TabRefreshNotifier()),
      ],
      child: MaterialApp.router(
        title: '管理端',
        theme: AppTheme.lightTheme,
        routerConfig: AppRouter.router,
        debugShowCheckedModeBanner: false,
        // 全局点击空白收起软键盘（覆盖所有页面与弹窗，输入框/按钮等子级手势优先，不受影响）
        builder: (context, child) => GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: child ?? const SizedBox.shrink(),
        ),
        // 强制中文：文本选择工具栏（复制/粘贴/全选）等提示跟随 App 语言，避免设备为英文时显示英文
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
      ),
    );
  }
}
