import 'package:flutter/material.dart';
import 'app_updater.dart';
import 'update_dialog.dart';

/// 当前端标识（启动检测与设置页手动检测共用）
const String kSelfAppKey = 'business';

/// 手动检查的结果，供调用方给出对应反馈
enum UpdateCheckOutcome { upToDate, failed, prompted }

/// 版本升级管理入口
/// 各端在启动后调用 checkAndPrompt(context, appKey) 即可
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
    if (!context.mounted) return;

    _showUpdateDialog(context, result.info!);
  }

  /// 手动检查版本升级（设置页“检查更新”）
  ///
  /// 与启动静默检测的区别：不受会话去重限制，且失败/已最新都要返回结果由调用方提示。
  static Future<UpdateCheckOutcome> checkManually(BuildContext context, String appKey) async {
    final result = await AppUpdater(appKey).checkUpdate();
    if (result == null) return UpdateCheckOutcome.failed;
    if (!result.hasUpdate || result.info == null) return UpdateCheckOutcome.upToDate;
    // 等待接口期间页面已关闭，无法弹窗；调用方也会用 mounted 自查，这里归为失败
    if (!context.mounted) return UpdateCheckOutcome.failed;

    _showUpdateDialog(context, result.info!);
    return UpdateCheckOutcome.prompted;
  }

  static void _showUpdateDialog(BuildContext context, AppVersionInfo info) {
    if (!context.mounted) return;
    _dialogShownThisSession = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false, // 强制升级/下载中不可点外部关闭
      builder: (_) => UpdateDialog(
        info: info,
        isAndroid: AppUpdater.isAndroid,
      ),
    );
  }
}
