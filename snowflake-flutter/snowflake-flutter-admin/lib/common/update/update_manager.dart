import 'package:flutter/material.dart';
import 'app_updater.dart';
import 'update_dialog.dart';

/// 版本升级管理入口
/// 各端在启动后调用 check(context, appKey) 即可
/// 内含：静默检测（失败不提示）、同一次会话去重、新版本弹窗
class UpdateManager {
  /// 进程内标记本次会话是否已弹过升级提示（避免重复弹）
  static bool _dialogShownThisSession = false;

  /// 检测并提示版本升级。失败时静默。
  /// [appKey]：business/production/purchase/supplier/warehouse
  static Future<void> checkAndPrompt(BuildContext context, String appKey) async {
    if (_dialogShownThisSession) return;

    final updater = AppUpdater(appKey);
    final result = await updater.checkUpdate();

    // 检测失败（null）或无新版本 → 静默
    if (result == null || !result.hasUpdate) return;
    if (result.info == null) return;

    _dialogShownThisSession = true;

    if (!context.mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false, // 强制升级/下载中不可点外部关闭
      builder: (_) => UpdateDialog(
        info: result.info!,
        isAndroid: AppUpdater.isAndroid,
      ),
    );
  }
}
