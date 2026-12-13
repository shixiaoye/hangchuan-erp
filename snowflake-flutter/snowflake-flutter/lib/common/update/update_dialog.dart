import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:open_file/open_file.dart';
import 'package:url_launcher/url_launcher.dart';
import 'app_updater.dart';
import '../components/app_toast.dart';

/// 版本升级弹窗
/// Android：显示更新内容 + 「立即升级 / 稍后」，升级走 APK 下载安装
/// iOS：显示更新内容 + 「前往 App Store 更新」，跳转 App Store
class UpdateDialog extends StatefulWidget {
  final AppVersionInfo info;
  final bool isAndroid;

  const UpdateDialog({super.key, required this.info, required this.isAndroid});

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  // 下载状态
  bool _downloading = false;
  double _downloadProgress = 0;
  String _downloadError = '';
  CancelToken? _cancelToken;
  String? _downloadedPath;
  String _statusText = '';

  AppVersionInfo get info => widget.info;

  @override
  void dispose() {
    _cancelToken?.cancel('dialog disposed');
    super.dispose();
  }

  void _handleDismiss() {
    if (_downloading) return; // 下载中不可关闭
    Navigator.of(context).pop();
  }

  /// iOS：跳转 App Store
  Future<void> _goAppStore() async {
    final uri = Uri.parse(info.iosUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showToast('无法打开 App Store，请手动前往');
    }
  }

  /// Android：开始下载并安装
  Future<void> _startUpgrade() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _downloadError = '';
      _downloadedPath = null;
      _downloadProgress = 0;
      _statusText = '正在下载...';
    });
    await _downloadAndInstall();
  }

  Future<void> _downloadAndInstall() async {
    final path = info.apkUrl;
    if (path.isEmpty) {
      setState(() {
        _downloading = false;
        _statusText = '下载地址为空，请联系管理员';
      });
      return;
    }

    // 重试循环（最多 3 次）
    const maxRetry = 3;
    for (var attempt = 1; attempt <= maxRetry; attempt++) {
      if (!mounted) return;
      _cancelToken = CancelToken();
      try {
        // 下载到临时目录
        final dir = await getTemporaryDirectory();
        final fileName = 'app_update_${info.build}.apk';
        final savePath = '${dir.path}/$fileName';
        final dio = Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(minutes: 5),
        ));
        await dio.download(
          path,
          savePath,
          cancelToken: _cancelToken,
          onReceiveProgress: (received, total) {
            if (!mounted) return;
            final progress = total > 0 ? received / total : 0.0;
            setState(() {
              _downloadProgress = progress;
              _statusText = '下载中 ${(progress * 100).toStringAsFixed(0)}%';
            });
          },
        );
        if (!mounted) return;
        setState(() {
          _downloadedPath = savePath;
          _statusText = '下载完成，准备安装...';
        });

        // 检查并申请安装未知来源权限（Android 8+ 需要）
        final granted = await _requestInstallPermission();
        if (!mounted) return;
        if (!granted) {
          setState(() {
            _downloading = false;
            _statusText = '安装权限被拒绝，请手动安装 APK';
          });
          return;
        }

        // 调起系统安装器
        final result = await OpenFile.open(savePath);
        if (result.type == ResultType.done) {
          setState(() {
            _downloading = false;
            _statusText = '安装完成';
          });
        } else {
          setState(() {
            _downloading = false;
            _statusText = '唤起安装器失败（${result.message}）';
          });
        }
        return;
      } on DioException catch (e) {
        // 考虑断点续传：仅网络异常重试
        if (e.type == DioExceptionType.cancel) {
          return;
        }
        if (attempt < maxRetry) {
          if (!mounted) return;
          setState(() {
            _statusText = '下载失败（第 $attempt 次），正在重试...';
          });
          await Future.delayed(const Duration(seconds: 2));
          continue;
        }
        if (!mounted) return;
        setState(() {
          _downloading = false;
          _statusText = '下载失败：${e.message ?? '网络异常'}，请重试';
        });
        return;
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _downloading = false;
          _statusText = '升级失败：$e';
        });
        return;
      }
    }
  }

  /// 请求安装未知来源应用权限（Android 8+ 需用户允许安装未知应用）
  Future<bool> _requestInstallPermission() async {
    // 申请「安装未知应用」权限
    var status = await Permission.requestInstallPackages.status;
    if (status == PermissionStatus.granted) return true;

    status = await Permission.requestInstallPackages.request();
    if (status == PermissionStatus.granted) return true;

    // 永久拒绝或在系统设置里也未开启，则引导去设置页
    if (status == PermissionStatus.permanentlyDenied) {
      await openAppSettings();
      return false;
    }
    return false;
  }

  void _showToast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg, duration: const Duration(seconds: 2));
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return PopScope(
      canPop: !_downloading,
      onPopInvokedWithResult: (didPop, _) {
        // 下载中禁止返回
      },
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(primary),
              const SizedBox(height: 16),
              _buildUpdateContent(),
              const SizedBox(height: 20),
              _buildActions(primary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(Color primary) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            AppUpdater.isAndroid ? Icons.system_update : Icons.storefront,
            color: primary,
            size: 26,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '发现新版本',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                '最新版本 v${info.version}',
                style: TextStyle(
                  fontSize: 13,
                  color: primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        if (!_downloading)
          GestureDetector(
            onTap: _handleDismiss,
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close, size: 20, color: Color(0xFF8E8E93)),
            ),
          ),
      ],
    );
  }

  Widget _buildUpdateContent() {
    if (_downloading) {
      return _buildDownloadProgress();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '更新内容',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF5F6FA),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            info.updateLog,
            style: const TextStyle(fontSize: 13, height: 1.6, color: Color(0xFF1D1D1F)),
          ),
        ),
      ],
    );
  }

  Widget _buildDownloadProgress() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              _statusText,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: _downloadedPath != null ? 1.0 : _downloadProgress,
            minHeight: 8,
            backgroundColor: const Color(0xFFE5E5EA),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${(_downloadProgress * 100).toStringAsFixed(0)}%',
          style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
        ),
        if (_downloadError.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _downloadError,
            style: const TextStyle(fontSize: 12, color: Color(0xFFFF3B30)),
          ),
        ],
      ],
    );
  }

  Widget _buildActions(Color primary) {
    if (_downloading) {
      // 下载中取消按钮
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: () {
            _cancelToken?.cancel();
            setState(() {
              _downloading = false;
              _statusText = '已取消下载';
            });
          },
          child: const Text('取消下载'),
        ),
      );
    }
    return Row(
      children: [
        if (!info.forceUpdate) ...[
          Expanded(
            child: OutlinedButton(
              onPressed: _handleDismiss,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text('稍后'),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          flex: 2,
          child: ElevatedButton(
            onPressed: widget.isAndroid ? _startUpgrade : _goAppStore,
            style: ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(widget.isAndroid ? '立即升级' : '前往 App Store 更新'),
          ),
        ),
      ],
    );
  }
}
