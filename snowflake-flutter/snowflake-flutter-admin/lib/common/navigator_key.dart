import 'package:flutter/material.dart';

/// 全局导航 key，供版本升级弹窗等无 BuildContext 场景使用
/// 由各端 MaterialApp/router 传入
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
