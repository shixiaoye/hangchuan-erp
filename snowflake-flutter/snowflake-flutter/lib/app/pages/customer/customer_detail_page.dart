import 'dart:convert';
import 'package:flutter/material.dart' hide Intent;
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/empty_state.dart';
import '../../providers/customer_provider.dart';
import '../../models/customer.dart';
import '../../models/follow_up.dart';
import '../../models/contract.dart';
import '../../models/intent.dart';
import '../../api/follow_up_api.dart';
import '../../api/contract_api.dart';
import '../../api/intent_api.dart';
import '../../../common/components/app_toast.dart';

class CustomerDetailPage extends StatefulWidget {
  final int customerId;

  const CustomerDetailPage({super.key, required this.customerId});

  @override
  State<CustomerDetailPage> createState() => _CustomerDetailPageState();
}

class _CustomerDetailPageState extends State<CustomerDetailPage> {
  // 关联业务（跟进/合同/意向）
  List<FollowUp> _relatedFollowUps = [];
  List<Contract> _relatedContracts = [];
  List<Intent> _relatedIntents = [];
  int _followUpTotal = 0;
  int _contractTotal = 0;
  bool _relatedLoading = true;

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
      _loadRelated();
    }
  }

  /// 加载该客户的关联业务：跟进、合同、意向
  Future<void> _loadRelated() async {
    setState(() => _relatedLoading = true);
    final followFuture = _fetchFollowUps();
    final contractFuture = _fetchContracts();
    final intentFuture = _fetchIntents();
    final followUps = await followFuture;
    final contracts = await contractFuture;
    final intents = await intentFuture;
    if (!mounted) return;
    setState(() {
      _relatedFollowUps = followUps;
      _relatedContracts = contracts;
      _relatedIntents = intents;
      _relatedLoading = false;
    });
  }

  Future<List<FollowUp>> _fetchFollowUps() async {
    final res =
        await FollowUpApi.list(customerId: widget.customerId, pageSize: 5);
    if (!res.isSuccess || res.data == null) return [];
    _followUpTotal = res.data!['total'] as int? ?? 0;
    return (res.data!['rows'] as List<dynamic>? ?? [])
        .map((e) => FollowUp.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<Contract>> _fetchContracts() async {
    final res =
        await ContractApi.list(customerId: widget.customerId, pageSize: 5);
    if (!res.isSuccess || res.data == null) return [];
    _contractTotal = res.data!['total'] as int? ?? 0;
    return (res.data!['rows'] as List<dynamic>? ?? [])
        .map((e) => Contract.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<Intent>> _fetchIntents() async {
    final res = await IntentApi.list(customerId: widget.customerId);
    if (!res.isSuccess || res.data == null) return [];
    return res.data!
        .map((e) => Intent.fromJson(e as Map<String, dynamic>))
        .take(5)
        .toList();
  }

  Future<void> _editCustomer() async {
    await context.push('/customer/edit/${widget.customerId}');
    if (mounted) _loadData();
  }

  /// 删除客户（软删除，二次确认）
  Future<void> _confirmDeleteCustomer() async {
    final customer = context.read<CustomerProvider>().currentCustomer;
    if (customer == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除客户'),
        content: Text('确认删除「${customer.customerName ?? '该客户'}」？该客户下的跟进/合同不会自动删除。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除',
                style: TextStyle(color: Color(0xFFFF3B30))),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final provider = context.read<CustomerProvider>();
    final ok = await provider.deleteCustomer(widget.customerId);
    if (!mounted) return;
    AppToast.show(context, ok ? '客户已删除' : (provider.lastError ?? '删除失败，请重试'));
    if (ok && context.canPop()) context.pop();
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
                return PopupMenuButton<String>(
                  icon: const Icon(Icons.more_horiz, color: kPrimaryColor),
                  onSelected: (value) {
                    if (value == 'edit') {
                      _editCustomer();
                    } else if (value == 'delete') {
                      _confirmDeleteCustomer();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('编辑客户'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline,
                              size: 18, color: Color(0xFFFF3B30)),
                          SizedBox(width: 8),
                          Text('删除客户',
                              style: TextStyle(color: Color(0xFFFF3B30))),
                        ],
                      ),
                    ),
                  ],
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
            final error = provider.detailError;
            return EmptyState(
              message: error ?? '客户信息不存在',
              icon: error != null
                  ? Icons.cloud_off_outlined
                  : Icons.inbox_outlined,
              onRetry: error != null ? _loadData : null,
            );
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
          _buildRelatedSection(),
          const SizedBox(height: 16),
          _buildBasicInfoCard(customer),
          const SizedBox(height: 16),
          _buildOptionalInfoCard(customer),
          if (customer.hasInvoiceInfo) ...[
            const SizedBox(height: 16),
            _buildInvoiceCard(customer),
          ],
          if (customer.hasReceivingInfo) ...[
            const SizedBox(height: 16),
            _buildReceivingCard(customer),
          ],
          if (customer.hasFinancialInfo) ...[
            const SizedBox(height: 16),
            _buildFinancialCard(customer),
          ],
          const SizedBox(height: 16),
          _buildHobbyCard(customer),
          const SizedBox(height: 16),
          _buildTagCard(customer),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  // ========== 关联业务（跟进/合同/意向） ==========

  Widget _buildRelatedSection() {
    return _glassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('\u{1F4CE} 关联业务',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C1C1E))),
              const Spacer(),
              if (_relatedLoading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _buildRelatedBlock(
            title: '跟进记录',
            total: _followUpTotal,
            emptyText: '暂无跟进记录',
            rows: _relatedFollowUps.map((f) {
              return _buildRelatedRow(
                title: (f.content ?? '').isEmpty ? '未命名跟进' : f.content!,
                subtitle:
                    '${f.statusName} · ${_shortTime(f.upFollowTime)}',
                color: Color(f.statusColorHex),
                onTap: () async {
                  await context.push('/follow-up/${f.id}');
                  if (mounted) _loadData();
                },
              );
            }).toList(),
          ),
          const Divider(height: 20, color: Color(0xFFEEEEEE)),
          _buildRelatedBlock(
            title: '合同',
            total: _contractTotal,
            emptyText: '暂无合同',
            rows: _relatedContracts.map((c) {
              return _buildRelatedRow(
                title: (c.contractName ?? '').isEmpty ? '未命名合同' : c.contractName!,
                subtitle: c.statusLabel,
                color: _contractStatusColor(c.status),
                onTap: () async {
                  await context.push('/contract/${c.id}');
                  if (mounted) _loadData();
                },
              );
            }).toList(),
          ),
          const Divider(height: 20, color: Color(0xFFEEEEEE)),
          _buildRelatedBlock(
            title: '意向单',
            total: _relatedIntents.length,
            emptyText: '暂无意向单',
            rows: _relatedIntents.map((i) {
              return _buildRelatedRow(
                title: (i.productName ?? '').isEmpty ? '未命名意向' : i.productName!,
                subtitle: i.statusName,
                color: const Color(0xFFFF9500),
                onTap: () async {
                  await context.push('/intent/${i.id}');
                  if (mounted) _loadData();
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildRelatedBlock({
    required String title,
    required int total,
    required String emptyText,
    required List<Widget> rows,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF3C3C43))),
            const SizedBox(width: 8),
            if (total > 0)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF007AFF).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('$total',
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFF007AFF))),
              ),
          ],
        ),
        const SizedBox(height: 4),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(emptyText,
                style: const TextStyle(
                    fontSize: 12, color: Color(0xFFC7C7CC))),
          )
        else
          ...rows,
      ],
    );
  }

  Widget _buildRelatedRow({
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, color: Color(0xFF1C1C1E))),
            ),
            const SizedBox(width: 8),
            Text(subtitle,
                style: const TextStyle(
                    fontSize: 11, color: Color(0xFF8E8E93))),
            const Icon(Icons.chevron_right,
                size: 16, color: Color(0xFFC7C7CC)),
          ],
        ),
      ),
    );
  }

  Color _contractStatusColor(int status) {
    switch (status) {
      case 0:
        return const Color(0xFFFF9500);
      case 1:
        return const Color(0xFF34C759);
      case 2:
        return const Color(0xFFFF3B30);
      default:
        return const Color(0xFF8E8E93);
    }
  }

  String _shortTime(String? time) {
    if (time == null || time.isEmpty) return '-';
    try {
      final dt = DateTime.parse(time).toLocal();
      return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}'
          ' ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return time.length >= 16 ? time.substring(5, 16) : time;
    }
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
    final name = (customer.customerName ?? '').trim();
    final levelText = customer.isVip ? 'VIP 客户' : '普通客户';
    return _glassCard(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: customer.isVip
                  ? const Color(0xFFFF9500)
                  : const Color(0xFF8E8E93),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(child: Text('⭐', style: TextStyle(fontSize: 18))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? '未命名客户' : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                ),
                const SizedBox(height: 2),
                Text(
                  levelText,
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

  // ========== 开票信息卡片 ==========

  Widget _buildInvoiceCard(Customer customer) {
    return _formCard('开票信息', [
      _buildInfoRow('🏦', '发票单位', _orDash(customer.invoiceCompany), iconBg: const Color(0xFF5856D6)),
      _buildInfoRow('🧾', '开票税号', _orDash(customer.invoiceNumber), iconBg: const Color(0xFF5856D6)),
      _buildInfoRow('🏛️', '开户银行', _orDash(customer.invoiceBank), iconBg: const Color(0xFF5856D6)),
      _buildInfoRow('💳', '银行账户', _orDash(customer.invoiceBankNum), iconBg: const Color(0xFF5856D6)),
      _buildInfoRow('📞', '开票电话', _orDash(customer.invoiceMobile), iconBg: const Color(0xFF5856D6)),
      _buildInfoRow('📍', '开票地址', _orDash(customer.invoiceAddress), iconBg: const Color(0xFF5856D6), isLast: true),
    ]);
  }

  // ========== 收货信息卡片 ==========

  Widget _buildReceivingCard(Customer customer) {
    return _formCard('收货信息', [
      _buildInfoRow('👤', '收货联系人', _orDash(customer.receivingPerson), iconBg: const Color(0xFF34C759)),
      _buildInfoRow('📱', '收货电话', _orDash(customer.receivingMobile), iconBg: const Color(0xFF34C759)),
      _buildInfoRow('📍', '收货地址', _orDash(customer.receivingAddress), iconBg: const Color(0xFF34C759), isLast: true),
    ]);
  }

  // ========== 财务信息卡片 ==========

  Widget _buildFinancialCard(Customer customer) {
    return _formCard('财务信息', [
      _buildInfoRow('👤', '财务联系人', _orDash(customer.financialPerson), iconBg: const Color(0xFFFF9500)),
      _buildInfoRow('📱', '财务电话', _orDash(customer.financialMobile), iconBg: const Color(0xFFFF9500), isLast: true),
    ]);
  }

  String _orDash(String? value) =>
      value == null || value.trim().isEmpty ? '-' : value.trim();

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
