import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../../common/theme/app_colors.dart';
import '../../../common/theme/app_text_styles.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/update/update_manager.dart';
import 'agreement_page.dart';
import '../../../common/components/app_toast.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  /// 应用版本，取自原生包信息（pubspec version）
  String _version = '';
  /// 缓存目录占用，空串表示尚未计算完成
  String _cacheSize = '';
  bool _clearing = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _loadVersion();
    _loadCacheSize();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final build = info.buildNumber;
      setState(() {
        _version = build.isEmpty ? 'v${info.version}' : 'v${info.version}+$build';
      });
    } catch (_) {
      // 读取失败时保持占位，不影响设置页使用
    }
  }

  Future<int> _calcCacheSize() async {
    try {
      final dir = await getTemporaryDirectory();
      if (!await dir.exists()) return 0;
      var total = 0;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          try {
            total += await entity.length();
          } catch (_) {}
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _loadCacheSize() async {
    final size = await _calcCacheSize();
    if (!mounted) return;
    setState(() => _cacheSize = _formatSize(size));
  }

  Future<void> _clearCache() async {
    if (_clearing) return;
    setState(() => _clearing = true);
    final before = await _calcCacheSize();
    try {
      final dir = await getTemporaryDirectory();
      if (await dir.exists()) {
        await for (final entity in dir.list(followLinks: false)) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      }
      // 同时清理内存中的图片缓存
      imageCache.clear();
      imageCache.clearLiveImages();
      if (!mounted) return;
      setState(() => _cacheSize = '0 B');
      AppToast.show(context, before > 0 ? '已清除 ${_formatSize(before)} 缓存' : '缓存已清除');
    } catch (_) {
      if (!mounted) return;
      AppToast.show(context, '清除失败，请重试', type: AppToastType.error);
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _checkUpdate() async {
    if (_checking) return;
    setState(() => _checking = true);
    final outcome = await UpdateManager.checkManually(context, kSelfAppKey);
    if (!mounted) return;
    setState(() => _checking = false);
    // 有新版本时 checkManually 已弹升级弹窗，这里只补“无更新/失败”的反馈
    final tip = switch (outcome) {
      UpdateCheckOutcome.upToDate => '已是最新版本',
      UpdateCheckOutcome.failed => '检查失败，请检查网络后重试',
      UpdateCheckOutcome.prompted => null,
    };
    if (tip != null) {
      AppToast.show(context, tip);
    }
  }

  static String _formatSize(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  void _openAgreement({required bool isPrivacy}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AgreementPage(isPrivacy: isPrivacy),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: const NavBar(title: '设置'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _buildSettingItem(
                  context,
                  icon: Icons.info_outline,
                  title: '版本号',
                  trailing: Text(
                    _version.isEmpty ? '--' : _version,
                    style: AppTextStyles.bodySecondary,
                  ),
                ),
                const Divider(height: 1, indent: 52),
                _buildSettingItem(
                  context,
                  icon: Icons.system_update_outlined,
                  title: '检查更新',
                  trailing: _checking
                      ? Text('检查中...', style: AppTextStyles.bodySecondary)
                      : null,
                  showArrow: !_checking,
                  onTap: _checking ? null : _checkUpdate,
                ),
                const Divider(height: 1, indent: 52),
                _buildSettingItem(
                  context,
                  icon: Icons.cleaning_services_outlined,
                  title: '清除缓存',
                  trailing: Text(
                    _clearing ? '清理中...' : (_cacheSize.isEmpty ? '--' : _cacheSize),
                    style: AppTextStyles.bodySecondary,
                  ),
                  onTap: _clearing ? null : _clearCache,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _buildSettingItem(
                  context,
                  icon: Icons.description_outlined,
                  title: '用户协议',
                  showArrow: true,
                  onTap: () => _openAgreement(isPrivacy: false),
                ),
                const Divider(height: 1, indent: 52),
                _buildSettingItem(
                  context,
                  icon: Icons.shield_outlined,
                  title: '隐私政策',
                  showArrow: true,
                  onTap: () => _openAgreement(isPrivacy: true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    Widget? trailing,
    bool showArrow = false,
    VoidCallback? onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: kPrimaryColor, size: 22),
      title: Text(title, style: AppTextStyles.bodyText),
      trailing: trailing ??
          (showArrow
              ? const Icon(Icons.chevron_right, color: kTextTertiary, size: 20)
              : null),
      onTap: onTap,
    );
  }
}
