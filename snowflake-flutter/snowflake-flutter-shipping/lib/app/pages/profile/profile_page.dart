import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import 'change_password_modal.dart';

/// 发货端 "我的" 页面
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic> _userInfo = {};
  String _deptName = '';

  @override
  void initState() {
    super.initState();
    final userInfoStr = Storage.userInfo;
    if (userInfoStr != null) {
      try {
        final info = jsonDecode(userInfoStr) as Map<String, dynamic>;
        _userInfo = info;
        _deptName = (info['deptName'] ?? '') as String;
        // 无 deptName 时从昵称列兜底
        if (_deptName.isEmpty) {
          _deptName = (info['roles'] ?? '') as String;
        }
      } catch (_) {}
    }
  }

  String get _displayName =>
      (_userInfo['nickName'] ?? _userInfo['userName'] ?? '发货主管') as String;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false,
        bottom: false,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 140),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: MediaQuery.of(context).padding.top + 8),
              _buildUserCard(),
              const SizedBox(height: 16),
              _buildSettingsCard(),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [Color(0xFF2563EB), Color(0xFF60A5FA)]),
            ),
            child: const Center(child: Text('👤', style: TextStyle(fontSize: 32))),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _displayName,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
                ),
                const SizedBox(height: 4),
                Text(
                  _deptName.isNotEmpty ? _deptName : '发货主管',
                  style: const TextStyle(fontSize: 14, color: kTextSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _glassDecoration(),
      child: Column(
        children: [
          _buildMenuItem('🔑', const Color(0x1A007AFF), '修改密码', () => ChangePasswordModal.show(context)),
          const Divider(height: 0.5, indent: 20),
          _buildMenuItem('🚪', const Color(0x1AFF3B30), '退出登录', _handleLogout, isDestructive: true),
        ],
      ),
    );
  }

  Widget _buildMenuItem(String emoji, Color iconBg, String title, VoidCallback onTap,
      {bool isDestructive = false}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
              child: Center(child: Text(emoji, style: const TextStyle(fontSize: 18))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: isDestructive ? kErrorColor : Color(0xFF1C1C1E),
                ),
              ),
            ),
            const Text('›', style: TextStyle(fontSize: 20, color: kTextTertiary, fontWeight: FontWeight.w300)),
          ],
        ),
      ),
    );
  }

  BoxDecoration _glassDecoration() {
    return BoxDecoration(
      color: Colors.white.withOpacity(0.6),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
      boxShadow: [
        BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
      ],
    );
  }

  void _handleLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('确定要退出当前账号吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('退出', style: TextStyle(color: kErrorColor)),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      Storage.token = null;
      Storage.userInfo = null;
      await Storage.remove('user_id');
      if (!mounted) return;
      context.go('/login');
    }
  }
}
