import 'package:dio/dio.dart';
import '../api/client.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';

/// 服务端返回的版本检测信息
class AppVersionInfo {
  final String app; // 端标识
  final String version; // 最新版本号（如 1.0.1）
  final int build; // 最新构建号
  final String updateLog; // 更新说明
  final String apkUrl; // Android APK 下载地址
  final String iosUrl; // iOS App Store 跳转地址
  final bool forceUpdate; // 是否强制升级

  AppVersionInfo({
    required this.app,
    required this.version,
    required this.build,
    required this.updateLog,
    required this.apkUrl,
    required this.iosUrl,
    required this.forceUpdate,
  });

  factory AppVersionInfo.fromJson(Map<String, dynamic> json) {
    return AppVersionInfo(
      app: json['app'] as String? ?? '',
      version: json['version'] as String? ?? '',
      build: json['build'] as int? ?? 0,
      updateLog: json['updateLog'] as String? ?? '',
      apkUrl: json['apkUrl'] as String? ?? '',
      iosUrl: json['iosUrl'] as String? ?? '',
      forceUpdate: json['forceUpdate'] as bool? ?? false,
    );
  }
}

/// 版本检测结果
class VersionCheckResult {
  final bool hasUpdate; // 是否存在新版本
  final AppVersionInfo? info; // 服务端版本信息
  final int currentBuild; // 当前 App 构建号

  VersionCheckResult({
    required this.hasUpdate,
    required this.info,
    required this.currentBuild,
  });
}

/// 版本升级检测服务
class AppUpdater {
  /// 各端的 app 标识，由各 App 传入（business/production/purchase/supplier/warehouse）
  final String appKey;

  AppUpdater(this.appKey);

  /// 检测是否有新版本
  /// 返回 null 表示检测失败（如网络异常），此时应静默不提示
  Future<VersionCheckResult?> checkUpdate() async {
    try {
      // 1. 获取当前 App 构建号（用 build 数值比较，避免版本号解析麻烦）
      final packageInfo = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(packageInfo.buildNumber) ?? 0;

      // 2. 调用服务端版本接口
      final dio = Dio(BaseOptions(
        baseUrl: ApiClient.apiBaseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
      ));
      final resp = await dio.get(
        '/api/app/version',
        queryParameters: {'app': appKey},
      );
      final data = resp.data;
      if (data is Map<String, dynamic>) {
        final inner = data['data'];
        if (inner is Map<String, dynamic>) {
          final info = AppVersionInfo.fromJson(inner);
          // 3. 数值比较：服务端 build > 当前 build 即有新版本
          return VersionCheckResult(
            hasUpdate: info.build > currentBuild,
            info: info,
            currentBuild: currentBuild,
          );
        }
      }
      return null;
    } catch (e) {
      debugPrint('[版本检测] 请求失败: $e');
      return null;
    }
  }

  /// 判断当前平台是否为 Android（用于决定升级走下载安装还是跳 App Store）
  static bool get isAndroid => !kIsWeb && Platform.isAndroid;
}
