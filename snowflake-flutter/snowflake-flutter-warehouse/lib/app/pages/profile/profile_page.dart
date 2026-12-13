import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../../common/push/jpush_service.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../api/warehouse_api.dart';
import '../../providers/notification_provider.dart';
import '../../../common/components/app_toast.dart';

/// 仓库端 "我的" 页面 — 复刻小程序仓库角色个人中心
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic> _userInfo = {};
  List<dynamic> _warehouseList = [];
  Map<String, dynamic> _stockStats = {};
  final List<dynamic> _warnings = [];
  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    // 从 Storage 读取用户信息
    final userInfoStr = Storage.userInfo;
    if (userInfoStr != null) {
      try {
        _userInfo = jsonDecode(userInfoStr) as Map<String, dynamic>;
      } catch (_) {}
    }
    // 并行加载仓库列表、库存统计、库存预警（对齐 uniapp loadWarehouseProfileData）
    try {
      final results = await Future.wait([
        WarehouseApi.listWarehouses(),
        WarehouseApi.inventoryStats(),
        WarehouseApi.inventoryWarning(threshold: 10),
      ]);
      if (!mounted) return;
      setState(() {
        final whRes = results[0] as dynamic;
        if (whRes.isSuccess && whRes.data != null) {
          _warehouseList = (whRes.data as List<dynamic>).take(3).toList();
        }
        final statsRes = results[1] as dynamic;
        if (statsRes.isSuccess && statsRes.data != null) {
          _stockStats = statsRes.data as Map<String, dynamic>;
        }
        final warnRes = results[2] as dynamic;
        if (warnRes.isSuccess && warnRes.data != null) {
          _warnings
            ..clear()
            ..addAll((warnRes.data as List<dynamic>).take(5));
        }
      });
    } catch (e) {
      debugPrint('我的页面-加载数据失败: $e');
    }

    // 系统消息：进入页面刷新未读数，保证「我的」入口角标正确
    if (mounted) {
      await context.read<NotificationProvider>().refresh();
    }
  }

  String _getUserRole() {
    return '仓库管理员';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false, // 沉浸式：内容延伸到状态栏后面
        bottom: false, // 内容滚到屏幕底部，Dock 下方不留背景带
        child: RefreshIndicator(
          onRefresh: _loadData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            // 底部避让 Dock：滚动到底最后信息不被遮挡
            padding: const EdgeInsets.only(bottom: 140),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 顶部避让灵动岛/状态栏（沉浸式下内容需与系统区域保持距离）
                SizedBox(height: MediaQuery.of(context).padding.top + 8),
                _buildUserCard(),
                const SizedBox(height: 16),
                _buildStockOverview(),
                const SizedBox(height: 16),
                _buildWarehouseCard(),
                // 有预警才显示预警卡片（与 uniapp v-if 一致）
                if (_warnings.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _buildWarningCard(),
                ],
                const SizedBox(height: 16),
                _buildMenuItems(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUserCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          // 头像（圆形，与 uniapp 一致）
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)]),
            ),
            child: Center(
              child: Text(
                _userInfo['avatar'] != null ? '' : '👤',
                style: const TextStyle(fontSize: 28),
              ),
            ),
          ),
          const SizedBox(width: 14),
          // 用户信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _userInfo['nickName'] ?? _userInfo['userName'] ?? '仓库管理员',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kTextPrimary),
                ),
                const SizedBox(height: 4),
                // 角色纯文字（与 uniapp 灰色小字一致）
                Text(
                  _getUserRole(),
                  style: const TextStyle(fontSize: 14, color: kTextSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStockOverview() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Text('📦', style: TextStyle(fontSize: 16)),
              SizedBox(width: 6),
              Text('库存概览', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
            ],
          ),
          const SizedBox(height: 16),
          // 与 uniapp stats-grid 一致：无底色纯数字分布
          Row(
            children: [
              _buildStatItem(
                '${_stockStats['materialTypeCount'] ?? _stockStats['totalMaterials'] ?? 0}',
                '物料种类',
              ),
              _buildStatItem('${_stockStats['totalQuantity'] ?? 0}', '库存总量'),
              _buildStatItem('${_warnings.length}', '预警数量',
                color: _warnings.isNotEmpty ? kWarningColor : null),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String value, String label, {Color? color}) {
    return Expanded(
      child: Column(
        children: [
          // FittedBox: 数字过大时自动缩小字号，避免换行（如库存总量大数值）
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
              style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w700,
                color: color ?? kTextPrimary, // 与 uniapp 一致：默认黑色，预警橙
              )),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 13, color: kTextSecondary)),
        ],
      ),
    );
  }

  Widget _buildWarehouseCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Text('🏭', style: TextStyle(fontSize: 16)),
              SizedBox(width: 6),
              Text('负责仓库', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
              SizedBox(width: 6),
              Text('My Warehouses', style: TextStyle(fontSize: 11, color: kTextSecondary)),
            ],
          ),
          const SizedBox(height: 16),
          if (_warehouseList.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: const Center(
                child: Text('暂无负责的仓库', style: TextStyle(fontSize: 14, color: kTextSecondary)),
              ),
            )
          else
            ...List.generate(_warehouseList.length, (i) {
              final item = _warehouseList[i] as Map<String, dynamic>;
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: i < _warehouseList.length - 1
                  ? const BoxDecoration(
                      border: Border(bottom: BorderSide(color: Color(0x0F000000), width: 0.5)),
                    )
                  : null,
                child: Row(
                  children: [
                    const Text('🏭', style: TextStyle(fontSize: 24)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item['whName'] ?? item['label'] ?? '-',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: kTextPrimary)),
                          if (item['whCode'] != null)
                            Text(item['whCode'],
                              style: const TextStyle(fontSize: 12, color: kTextSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildWarningCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('⚠️', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
              const Text('库存预警', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: kWarningColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('${_warnings.length}条', style: const TextStyle(fontSize: 12, color: kWarningColor)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...List.generate(_warnings.length, (i) {
            final item = _warnings[i] as Map<String, dynamic>;
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item['materialName'] ?? '未知物料',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: kTextPrimary)),
                        if (item['specification'] != null)
                          Text('规格: ${item['specification']}',
                            style: const TextStyle(fontSize: 12, color: kTextSecondary)),
                      ],
                    ),
                  ),
                  // 数量橙色 + 单位（与 uniapp 一致）
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${item['quantity'] ?? 0}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kWarningColor)),
                      const Text('库存', style: TextStyle(fontSize: 12, color: kTextSecondary)),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMenuItems() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        children: [
          // 系统消息：未读数>0 时显示红点角标
          Consumer<NotificationProvider>(
            builder: (context, notif, _) {
              final unread = notif.unreadCount;
              return _buildMenuItem(
                '🔔',
                const Color(0x1A007AFF),
                '系统消息',
                () => context.push('/system-messages'),
                trailing: unread > 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: kErrorColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$unread',
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      )
                    : null,
              );
            },
          ),
          const Divider(height: 0.5, indent: 20),
          // 与 uniapp 一致：修改密码 + 退出登录，emoji 图标框样式
          _buildMenuItem('🔑', const Color(0x1A007AFF), '修改密码',
              _openChangePassword),
          const Divider(height: 0.5, indent: 20),
          _buildMenuItem('🚪', const Color(0x1AFF3B30), '退出登录', _handleLogout, isDestructive: true),
        ],
      ),
    );
  }

  Widget _buildMenuItem(String emoji, Color iconBg, String title, VoidCallback onTap,
      {bool isDestructive = false, Widget? trailing}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(child: Text(emoji, style: const TextStyle(fontSize: 18))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: isDestructive ? kErrorColor : kTextPrimary,
                )),
            ),
            if (trailing != null) trailing,
            const Text('›', style: TextStyle(fontSize: 20, color: kTextTertiary, fontWeight: FontWeight.w300)),
          ],
        ),
      ),
    );
  }

  /// 修改密码：3 个输入项 + 键盘遮挡，弹窗改为独立页面（返回 true 表示改成功）
  Future<void> _openChangePassword() async {
    final changed = await context.push<bool>('/change-password');
    if (changed != true || !mounted) return;
    AppToast.show(context, '密码修改成功', type: AppToastType.success);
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
      // 极光推送：退出登录清除别名，避免推送残留到已退出账号
      await JpushService.clearAlias();
      // 只清除登录凭证，保留记住的账号
      Storage.token = null;
      Storage.userInfo = null;
      context.go('/login');
    }
  }
}
