import 'package:flutter/material.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/theme/app_text_styles.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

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
                  trailing: const Text('v1.0.0',
                      style: AppTextStyles.bodySecondary),
                ),
                const Divider(height: 1, indent: 52),
                _buildSettingItem(
                  context,
                  icon: Icons.cleaning_services_outlined,
                  title: '清除缓存',
                  onTap: () {
                    AppToast.show(context, '缓存已清除');
                  },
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
                ),
                const Divider(height: 1, indent: 52),
                _buildSettingItem(
                  context,
                  icon: Icons.shield_outlined,
                  title: '隐私政策',
                  showArrow: true,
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
