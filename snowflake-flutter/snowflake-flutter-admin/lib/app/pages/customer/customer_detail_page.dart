import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/empty_state.dart';
import '../../providers/customer_provider.dart';
import '../../models/customer.dart';
import '../../models/follow_up.dart';
import '../../../common/components/app_toast.dart';

class CustomerDetailPage extends StatefulWidget {
  final int customerId;

  const CustomerDetailPage({super.key, required this.customerId});

  @override
  State<CustomerDetailPage> createState() => _CustomerDetailPageState();
}

class _CustomerDetailPageState extends State<CustomerDetailPage> {

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  Future<void> _loadData() async {
    if (mounted) {
      context.read<CustomerProvider>().loadDetail(widget.customerId);
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _handleCall(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        AppToast.show(context, '无法拨打电话');
      }
    }
  }

  Future<void> _handleMessage(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri.parse('sms:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        AppToast.show(context, '无法发送短信');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(
          title: '客户详情',
          actions: [
            Consumer<CustomerProvider>(
              builder: (context, provider, _) {
                return IconButton(
                  icon: const Icon(Icons.edit_outlined, color: kPrimaryColor),
                  onPressed: () async {
                    await context.push('/customer/edit/${widget.customerId}');
                    if (mounted) _loadData();
                  },
                );
              },
            ),
          ],
        ),
      ),
      body: Consumer<CustomerProvider>(
        builder: (context, provider, _) {
          final customer = provider.currentCustomer;
          if (provider.loading && customer == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (customer == null) {
            return const EmptyState(message: '客户信息不存在');
          }

          return SingleChildScrollView(
              child: _buildInfoSection(customer),
          );
        },
      ),
    );
  }

  // ==================== 客户信息卡片区域 ====================

  Widget _buildInfoSection(Customer customer) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        children: [
          const SizedBox(height: 16),
          _buildVipCard(customer),
          const SizedBox(height: 16),
          _buildQuickActions(customer),
          const SizedBox(height: 16),
          _buildBasicInfoCard(customer),
          const SizedBox(height: 16),
          _buildOptionalInfoCard(customer),
          const SizedBox(height: 16),
          _buildHobbyCard(customer),
          const SizedBox(height: 16),
          _buildTagCard(customer),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  // ========== 快捷操作 ==========

  Widget _buildQuickActions(Customer customer) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 16, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('⚡ 快捷操作', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildActionItem('📝', '新建跟进', const Color(0xFF007AFF), () => _createFollowUp(customer)),
              _buildActionItem('📄', '新建合同', const Color(0xFF34C759), () => _createContract(customer)),
              _buildActionItem('⚡', '新建意向', const Color(0xFFFF9500), () => _createIntent(customer)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionItem(String icon, String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(child: Text(icon, style: const TextStyle(fontSize: 20))),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF3C3C43))),
        ],
      ),
    );
  }

  Future<void> _createFollowUp(Customer customer) async {
    await context.push(
      '/follow-up/create',
      extra: FollowUpDetail(
        id: 0,
        customerId: customer.id,
        customerName: customer.customerName,
        companyName: customer.customerName ?? '',
        contact: customer.contact,
        contactMobile: customer.phone,
      ),
    );
    if (mounted) _loadData();
  }

  Future<void> _createContract(Customer customer) async {
    await context.push('/contract/create?customerId=${customer.id}');
  }

  Future<void> _createIntent(Customer customer) async {
    final created = await context.push<bool>('/intent/create?customerId=${customer.id}');
    if (created == true && mounted) {
      _loadData();
    }
  }

  // ========== VIP 卡片 ==========

  Widget _buildVipCard(Customer customer) {
    return _glassCard(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFFF9500),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(child: Text('⭐', style: TextStyle(fontSize: 18))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('重要客户', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
                const SizedBox(height: 2),
                Text(
                  customer.isVip ? 'VIP 客户' : '普通客户',
                  style: TextStyle(fontSize: 12, color: customer.isVip ? const Color(0xFFFF9500) : const Color(0xFF8E8E93)),
                ),
              ],
            ),
          ),
          if (customer.isVip)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFF9500),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('VIP', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
        ],
      ),
    );
  }

  // ========== 基本信息卡片 ==========

  Widget _buildBasicInfoCard(Customer customer) {
    return _formCard('基本信息', [
      _buildInfoRow('👤', '联系人', customer.contact ?? '-', iconBg: const Color(0xFF007AFF)),
      _buildInfoRow('📱', '电话', customer.phone ?? '-', iconBg: const Color(0xFF007AFF),
        actions: customer.phone != null && customer.phone!.isNotEmpty
            ? [
                _actionButton('📞', () => _handleCall(customer.phone)),
                _actionButton('💬', () => _handleMessage(customer.phone)),
              ]
            : null,
      ),
      _buildInfoRow('💼', '公司名称', customer.customerName ?? '-', iconBg: const Color(0xFF5856D6)),
      _buildInfoRow('📍', '地址', customer.address ?? '-', iconBg: const Color(0xFF34C759), isLast: true),
    ]);
  }

  // ========== 可选信息卡片 ==========

  Widget _buildOptionalInfoCard(Customer customer) {
    return _formCard('可选信息', [
      _buildInfoRow('📧', '邮箱', customer.email ?? '-', iconBg: const Color(0xFFAF52DE)),
      _buildInfoRow('🎁', '生日', customer.birthday ?? '-', iconBg: const Color(0xFFFF2D55), isLast: true),
    ]);
  }

  // ========== 爱好卡片 ==========

  Widget _buildHobbyCard(Customer customer) {
    List<String> hobbies = [];
    try {
      final h = customer.hobby;
      if (h != null && h.isNotEmpty) {
        hobbies = (jsonDecode(h) as List).cast<String>();
      }
    } catch (_) {}

    return _tagCard('💖', '爱好', const Color(0xFFFF2D55), hobbies, isHobby: true);
  }

  // ========== 标签卡片 ==========

  Widget _buildTagCard(Customer customer) {
    List<String> tags = [];
    try {
      final t = customer.contactTags;
      if (t != null && t.isNotEmpty) {
        tags = (jsonDecode(t) as List).cast<String>();
      }
    } catch (_) {}

    return _tagCard('🏷️', '标签', const Color(0xFF007AFF), tags, isHobby: false);
  }

  // ==================== 通用组件 ====================

  Widget _glassCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 16, offset: const Offset(0, 4)),
        ],
      ),
      child: child,
    );
  }

  Widget _formCard(String title, List<Widget> rows) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 16, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0x0D000000), width: 0.5)),
            ),
            child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF8E8E93))),
          ),
          ...rows,
        ],
      ),
    );
  }

  Widget _buildInfoRow(String icon, String label, String value,
      {Color iconBg = const Color(0xFF007AFF), bool isLast = false, List<Widget>? actions}) {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, isLast ? 16 : 12),
      decoration: BoxDecoration(
        border: isLast ? const Border(bottom: BorderSide.none) : const Border(bottom: BorderSide(color: Color(0x0D000000), width: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _iconBox(icon, iconBg),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
                const SizedBox(height: 4),
                Text(value, style: const TextStyle(fontSize: 15, color: Color(0xFF1C1C1E))),
              ],
            ),
          ),
          if (actions != null) ...actions,
        ],
      ),
    );
  }

  Widget _actionButton(String emoji, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        margin: const EdgeInsets.only(left: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFF2F2F7),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(child: Text(emoji, style: const TextStyle(fontSize: 18))),
      ),
    );
  }

  Widget _tagCard(String icon, String title, Color iconColor, List<String> items, {required bool isHobby}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 16, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconBox(icon, iconColor),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
            ],
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: items.map((item) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isHobby ? const Color(0x1AFF2D55) : const Color(0x1A007AFF),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(item, style: TextStyle(fontSize: 12, color: isHobby ? const Color(0xFFFF2D55) : const Color(0xFF007AFF))),
                );
              }).toList(),
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text('暂无$title', style: const TextStyle(fontSize: 13, color: Color(0xFFC7C7CC)))
          ],
        ],
      ),
    );
  }

  Widget _iconBox(String icon, Color bg) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(child: Text(icon, style: const TextStyle(fontSize: 16))),
    );
  }
}
