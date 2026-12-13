import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../api/supplier_api.dart';
import '../../providers/notification_provider.dart';

/// 供应商端 "我的" 页面（供应商信息 + 退出登录）
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic> _supplierInfo = {};
  // 采购订单统计
  int _purchaseOrderCount = 0; // 采购订单数
  int _pendingCount = 0; // 待发货数
  int _partialCount = 0; // 部分到货数
  int _arrivedCount = 0; // 全部到货数
  int _finishedCount = 0; // 已完成数
  // 送货单统计
  int _submitCount = 0; // 送货单数
  int _waitingCount = 0; // 待收货数
  int _receivedCount = 0; // 已收货数
  int _discrepancyCount = 0; // 有差异数
  int _replenishCount = 0; // 待补发数
  int _rejectedCount = 0; // 已驳回数
  int _cancelledCount = 0; // 已取消数

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    // 本地供应商信息
    final infoStr = Storage.supplierInfo;
    if (infoStr != null && infoStr.isNotEmpty) {
      try {
        _supplierInfo = jsonDecode(infoStr) as Map<String, dynamic>;
      } catch (_) {}
    }
    final rawId = _supplierInfo['id'];
    if (rawId == null) {
      if (mounted) setState(() {});
      return;
    }
    final supplierId = (rawId as num).toInt();
    // 并行加载业务统计（对齐仓库端我的页面）
    try {
      final results = await Future.wait([
        // 采购订单（status 为空时后端只返回默认 1/3/4）
        SupplierApi.getMyPurchaseOrderList(pageNum: 1, pageSize: 1),
        SupplierApi.getMyPurchaseOrderList(
            pageNum: 1, pageSize: 1, status: '1'),
        SupplierApi.getMyPurchaseOrderList(
            pageNum: 1, pageSize: 1, status: '3'),
        SupplierApi.getMyPurchaseOrderList(
            pageNum: 1, pageSize: 1, status: '4'),
        SupplierApi.getMyPurchaseOrderList(
            pageNum: 1, pageSize: 1, status: '5'),
        SupplierApi.getMyPurchaseOrderList(
            pageNum: 1, pageSize: 1, status: '6'),
        // 送货单（Go 状态机：待收货=0/1/2、已收货=3、已驳回=9、已取消无对应状态）
        SupplierApi.getSubmitList(pageNum: 1, pageSize: 1),
        SupplierApi.getSubmitList(pageNum: 1, pageSize: 1, statusList: '0,1,2'),
        SupplierApi.getSubmitList(pageNum: 1, pageSize: 1, status: '3'),
        SupplierApi.getSubmitList(pageNum: 1, pageSize: 1, status: '8'),
        SupplierApi.getSubmitList(pageNum: 1, pageSize: 1, status: '9'),
        SupplierApi.getSubmitList(pageNum: 1, pageSize: 1, status: '8'),
        SupplierApi.getDiscrepancyCount(supplierId),
        SupplierApi.getReplenishCount(supplierId),
      ]);
      if (!mounted) return;
      setState(() {
        // 采购订单总数 = 默认状态(1/3/4) + 全部到货(5) + 已完成(6)
        _purchaseOrderCount = _totalOf(results[0]) +
            _totalOf(results[3]) +
            _totalOf(results[4]) +
            _totalOf(results[5]);
        _pendingCount = _totalOf(results[1]) + _totalOf(results[2]);
        _partialCount = _totalOf(results[3]);
        _arrivedCount = _totalOf(results[4]);
        _finishedCount = _totalOf(results[5]);
        _submitCount = _totalOf(results[6]);
        _waitingCount = _totalOf(results[7]);
        _receivedCount = _totalOf(results[8]);
        _rejectedCount = _totalOf(results[10]);
        // Go 状态机无"已取消"（取消以 del_flag=2 软删），恒为 0
        _cancelledCount = 0;
        _discrepancyCount = _countOf(results[12]);
        _replenishCount = _countOf(results[13]);
      });
    } catch (e) {
      debugPrint('我的页面-加载统计失败: $e');
      if (mounted) setState(() {});
    }
    // 同步刷新系统消息未读数（悬浮按钮角标与「我的」页入口保持一致）
    if (mounted) {
      await context.read<NotificationProvider>().refresh();
    }
  }

  int _totalOf(dynamic res) {
    final data = res?.data;
    if (data is Map<String, dynamic>) {
      return (data['total'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  int _countOf(dynamic res) {
    final data = res?.data;
    if (data is Map<String, dynamic>) {
      return (data['count'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: Stack(
        children: [
          ..._buildBgBlobs(),
          SafeArea(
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
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _buildProfileCard(),
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _buildStatsCard(),
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _buildMenuItems(),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildBgBlobs() {
    final size = MediaQuery.of(context).size;
    return [
      Positioned(
          top: -100,
          right: -80,
          child: _blob(220, const Color(0x404A90D9))),
      Positioned(
          bottom: 120,
          left: -120,
          child: _blob(200, const Color(0x2E9C27B0))),
      Positioned(
          top: size.height * 0.45,
          right: -60,
          child: _blob(140, const Color(0x330096FF))),
    ];
  }

  Widget _blob(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withOpacity(0)],
        ),
      ),
    );
  }

  // ---------- 供应商信息卡（对齐首页样式） ----------
  Widget _buildProfileCard() {
    final name =
        (_supplierInfo['supplierName'] as String?) ?? '供应商';
    final code = (_supplierInfo['supplierCode'] as String?) ?? '';
    final contact = (_supplierInfo['contactPerson'] as String?) ?? '';
    final phone = (_supplierInfo['contactPhone'] as String?) ?? '';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF4A90D9), Color(0xFF6FB1E8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: Text('🏭', style: TextStyle(fontSize: 26)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: kTextPrimary),
                    ),
                    if (code.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '编码: $code',
                        style: const TextStyle(
                            fontSize: 12, color: kTextSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0x1A34C759),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  '已认证',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: kSuccessColor),
                ),
              ),
            ],
          ),
          if (contact.isNotEmpty || phone.isNotEmpty) ...[
            const SizedBox(height: 14),
            Divider(color: kDividerColor.withOpacity(0.6), height: 1),
            const SizedBox(height: 10),
            Row(
              children: [
                if (contact.isNotEmpty)
                  Text('👤 $contact',
                      style: const TextStyle(
                          fontSize: 13, color: kTextSecondary)),
                if (contact.isNotEmpty && phone.isNotEmpty)
                  const SizedBox(width: 14),
                if (phone.isNotEmpty)
                  Text('📞 $phone',
                      style: const TextStyle(
                          fontSize: 13, color: kTextSecondary)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ---------- 业务概览（4 行 × 3 列，覆盖采购订单与送货单全状态） ----------
  Widget _buildStatsCard() {
    final items = [
      ('📋', _purchaseOrderCount, '采购订单', false, kInfoColor),
      ('🕐', _pendingCount, '待发货', _pendingCount > 0, kWarningColor),
      ('📥', _partialCount, '部分到货', false, kInfoColor),
      ('📤', _arrivedCount, '全部到货', false, kInfoColor),
      ('🏁', _finishedCount, '已完成', false, kSuccessColor),
      ('🚚', _submitCount, '送货单', false, kInfoColor),
      ('📦', _waitingCount, '待收货', _waitingCount > 0, kWarningColor),
      ('✅', _receivedCount, '已收货', false, kInfoColor),
      ('⚠️', _discrepancyCount, '有差异', _discrepancyCount > 0, kErrorColor),
      ('🔄', _replenishCount, '待补发', _replenishCount > 0, kWarningColor),
      ('❌', _rejectedCount, '已驳回', _rejectedCount > 0, kErrorColor),
      ('🚫', _cancelledCount, '已取消', _cancelledCount > 0, kTextTertiary),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var r = 0; r < 4; r++) ...[
            if (r > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Divider(height: 0.5, color: kDividerColor),
              ),
            Row(
              children: List.generate(3, (c) {
                final item = items[r * 3 + c];
                return Expanded(
                  child: GestureDetector(
                    onTap: () => _onStatClick(r * 3 + c),
                    child: Column(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: item.$5.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Text(item.$1,
                                style: const TextStyle(fontSize: 19)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${item.$2}',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: item.$4 ? item.$5 : kTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.$3,
                          style: const TextStyle(
                              fontSize: 12, color: kTextSecondary),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }

  void _onStatClick(int index) {
    // 用 go 跳转 Dock 内 Tab 页，确保底部 Dock 高亮同步切换
    switch (index) {
      case 0:
        context.go('/purchase-order-list');
        break;
      case 1:
        context.go('/purchase-order-list?status=pending');
        break;
      case 2:
        context.go('/purchase-order-list?status=4');
        break;
      case 3:
        context.go('/purchase-order-list?status=5');
        break;
      case 4:
        context.go('/purchase-order-list?status=6');
        break;
      case 5:
        context.go('/submit-history');
        break;
      case 6:
        context.go('/submit-history?status=3');
        break;
      case 7:
        context.go('/submit-history?status=1');
        break;
      case 8:
        context.go('/submit-history?checkStatus=2');
        break;
      case 9:
        context.go('/submit-history?replenishStatus=1');
        break;
      case 10:
        context.go('/submit-history?status=2');
        break;
      case 11:
        context.go('/submit-history?status=9');
        break;
    }
  }

  // ---------- 菜单 ----------
  Widget _buildMenuItems() {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // 系统消息入口（未读时展示红色角标，点击进入系统消息列表）
          Consumer<NotificationProvider>(
            builder: (context, notif, _) => _buildMenuItem(
              '🔔',
              const Color(0x1A007AFF),
              '系统消息',
              () => context.push('/system-messages'),
              trailing: notif.unreadCount > 0
                  ? _buildUnreadBadge(notif.unreadCount)
                  : null,
            ),
          ),
          _buildMenuItem('⚙️', const Color(0x1A5856D6), '设置',
              () => context.push('/settings')),
        ],
      ),
    );
  }

  /// 未读角标（99+ 封顶）
  Widget _buildUnreadBadge(int count) {
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      height: 20,
      decoration: BoxDecoration(
        color: const Color(0xFFFF3B30),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: Text(
          count > 99 ? '99+' : '$count',
          style: const TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
        ),
      ),
    );
  }

  Widget _buildMenuItem(String emoji, Color iconBg, String title,
      VoidCallback onTap,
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
            const Text('›', style: TextStyle(fontSize: 20, color: kTextTertiary, fontWeight: FontWeight.w300)),
            // 自定义右侧部件（如未读角标）
            if (trailing != null) ...[trailing, const SizedBox(width: 4)],
          ],
        ),
      ),
    );
  }
}