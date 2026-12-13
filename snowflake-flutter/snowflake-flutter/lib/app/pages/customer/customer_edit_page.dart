import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/utils/chinese_context_menu.dart';
import '../../providers/customer_provider.dart';
import '../../../common/components/app_toast.dart';

class CustomerEditPage extends StatefulWidget {
  final int? customerId;

  const CustomerEditPage({super.key, this.customerId});

  @override
  State<CustomerEditPage> createState() => _CustomerEditPageState();
}

class _CustomerEditPageState extends State<CustomerEditPage> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _companyController = TextEditingController();
  final _addressController = TextEditingController();
  final _emailController = TextEditingController();
  final _hobbyController = TextEditingController();
  final _tagController = TextEditingController();
  // 开票信息
  final _invoiceCompanyController = TextEditingController();
  final _invoiceNumberController = TextEditingController();
  final _invoiceBankController = TextEditingController();
  final _invoiceBankNumController = TextEditingController();
  final _invoiceMobileController = TextEditingController();
  final _invoiceAddressController = TextEditingController();
  // 收货信息
  final _receivingPersonController = TextEditingController();
  final _receivingMobileController = TextEditingController();
  final _receivingAddressController = TextEditingController();
  // 财务信息
  final _financialPersonController = TextEditingController();
  final _financialMobileController = TextEditingController();

  bool _isVip = false;
  String _birthday = '';
  List<String> _hobbies = [];
  List<String> _tags = [];
  bool _loading = false;
  bool _isEditMode = false;

  @override
  void initState() {
    super.initState();
    if (widget.customerId != null) {
      _isEditMode = true;
      _loadCustomer();
    }
  }

  Future<void> _loadCustomer() async {
    await context.read<CustomerProvider>().loadDetail(widget.customerId!);
    if (mounted) {
      final c = context.read<CustomerProvider>().currentCustomer;
      if (c != null) {
        setState(() {
          _nameController.text = c.contact ?? '';
          _phoneController.text = c.phone ?? '';
          _companyController.text = c.customerName ?? '';
          _addressController.text = c.address ?? '';
          _emailController.text = c.email ?? '';
          _invoiceCompanyController.text = c.invoiceCompany ?? '';
          _invoiceNumberController.text = c.invoiceNumber ?? '';
          _invoiceBankController.text = c.invoiceBank ?? '';
          _invoiceBankNumController.text = c.invoiceBankNum ?? '';
          _invoiceMobileController.text = c.invoiceMobile ?? '';
          _invoiceAddressController.text = c.invoiceAddress ?? '';
          _receivingPersonController.text = c.receivingPerson ?? '';
          _receivingMobileController.text = c.receivingMobile ?? '';
          _receivingAddressController.text = c.receivingAddress ?? '';
          _financialPersonController.text = c.financialPerson ?? '';
          _financialMobileController.text = c.financialMobile ?? '';
          _isVip = c.companyType > 1;
          _birthday = c.birthday ?? '';
          try {
            final h = c.hobby;
            if (h != null && h.isNotEmpty) {
              _hobbies = (jsonDecode(h) as List).cast<String>();
            }
          } catch (_) {}
          try {
            final t = c.contactTags;
            if (t != null && t.isNotEmpty) {
              _tags = (jsonDecode(t) as List).cast<String>();
            }
          } catch (_) {}
        });
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _companyController.dispose();
    _addressController.dispose();
    _emailController.dispose();
    _hobbyController.dispose();
    _tagController.dispose();
    _invoiceCompanyController.dispose();
    _invoiceNumberController.dispose();
    _invoiceBankController.dispose();
    _invoiceBankNumController.dispose();
    _invoiceMobileController.dispose();
    _invoiceAddressController.dispose();
    _receivingPersonController.dispose();
    _receivingMobileController.dispose();
    _receivingAddressController.dispose();
    _financialPersonController.dispose();
    _financialMobileController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_nameController.text.trim().isEmpty ||
        _phoneController.text.trim().isEmpty ||
        _companyController.text.trim().isEmpty ||
        _addressController.text.trim().isEmpty) {
      AppToast.show(context, '请填写完整信息', type: AppToastType.warning);
      return;
    }

    // 格式校验：电话允许手机/座机（数字、+、-、空格），邮箱可空但填了必须合法
    final phone = _phoneController.text.trim();
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^[0-9+\-\s]{6,15}$').hasMatch(phone) || digits.length < 6) {
      AppToast.show(context, '请输入正确的电话号码', type: AppToastType.warning);
      return;
    }
    final email = _emailController.text.trim();
    if (email.isNotEmpty &&
        !RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$').hasMatch(email)) {
      AppToast.show(context, '请输入正确的邮箱地址', type: AppToastType.warning);
      return;
    }

    setState(() => _loading = true);

    final data = <String, dynamic>{
      'contact': _nameController.text.trim(),
      'phone': _phoneController.text.trim(),
      'customerName': _companyController.text.trim(),
      'address': _addressController.text.trim(),
      'companyEmail': _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
      'contactBirthday': _birthday.isEmpty ? null : _birthday,
      'companyType': _isVip ? 2 : 1,
      'contactHobby': _hobbies.isNotEmpty ? jsonEncode(_hobbies) : '',
      'contactTags': _tags.isNotEmpty ? jsonEncode(_tags) : '',
      // 开票信息
      'invoiceCompany': _invoiceCompanyController.text.trim(),
      'invoiceNumber': _invoiceNumberController.text.trim(),
      'invoiceBank': _invoiceBankController.text.trim(),
      'invoiceBankNum': _invoiceBankNumController.text.trim(),
      'invoiceMobile': _invoiceMobileController.text.trim(),
      'invoiceAddress': _invoiceAddressController.text.trim(),
      // 收货信息
      'receivingPerson': _receivingPersonController.text.trim(),
      'receivingMobile': _receivingMobileController.text.trim(),
      'receivingAddress': _receivingAddressController.text.trim(),
      // 财务信息
      'financialPerson': _financialPersonController.text.trim(),
      'financialMobile': _financialMobileController.text.trim(),
    };

    final provider = context.read<CustomerProvider>();
    final bool success;
    if (_isEditMode) {
      success = await provider.updateCustomer(widget.customerId!, data);
    } else {
      success = await provider.createCustomer(data);
    }

    setState(() => _loading = false);

    if (success && mounted) {
      AppToast.show(context, _isEditMode ? '保存成功' : '添加成功');
      context.pop();
    } else if (mounted) {
      // 展示后端具体原因（如手机号重复），而不是统一提示
      AppToast.show(context, provider.lastError ?? '操作失败，请重试', type: AppToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(title: _isEditMode ? '编辑客户' : '新建客户'),
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          child: Column(
          children: [
            _buildVipCard(),
            const SizedBox(height: 16),
            _buildBasicInfoCard(),
            const SizedBox(height: 16),
            _buildOptionalInfoCard(),
            const SizedBox(height: 16),
            _buildInvoiceCard(),
            const SizedBox(height: 16),
            _buildReceivingCard(),
            const SizedBox(height: 16),
            _buildFinancialCard(),
            const SizedBox(height: 16),
            _buildHobbyCard(),
            const SizedBox(height: 16),
            _buildTagCard(),
          ],
          ),
        ),
      ),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  // ========== VIP 开关 ==========

  Widget _buildVipCard() {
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
                const Text('客户等级', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
                const SizedBox(height: 2),
                Text(
                  _isVip ? 'VIP 客户' : '普通客户',
                  style: TextStyle(fontSize: 12, color: _isVip ? const Color(0xFFFF9500) : const Color(0xFF8E8E93)),
                ),
              ],
            ),
          ),
          Switch(
            value: _isVip,
            activeThumbColor: const Color(0xFF34C759),
            onChanged: (v) => setState(() => _isVip = v),
          ),
        ],
      ),
    );
  }

  // ========== 基本信息 ==========

  Widget _buildBasicInfoCard() {
    return _formCard('基本信息', [
      _buildFormRow('👤', '联系人', '请输入联系人姓名', _nameController, required: true, maxLength: 160, iconBg: const Color(0xFF007AFF)),
      _buildFormRow('📱', '电话', '请输入电话号码', _phoneController, required: true, maxLength: 15, iconBg: const Color(0xFF007AFF), keyboardType: TextInputType.phone),
      _buildFormRow('💼', '公司名称', '请输入公司名称', _companyController, required: true, maxLength: 120, iconBg: const Color(0xFF5856D6)),
      _buildFormRow('📍', '地址', '请输入地址', _addressController, required: true, maxLength: 255, iconBg: const Color(0xFF34C759), isLast: true),
    ]);
  }

  // ========== 可选信息 ==========

  Widget _buildOptionalInfoCard() {
    return _formCard('可选信息', [
      _buildFormRow('📧', '邮箱', '请输入邮箱', _emailController, maxLength: 120, iconBg: const Color(0xFFAF52DE), keyboardType: TextInputType.emailAddress),
      _buildBirthdayRow(),
    ]);
  }

  Widget _buildBirthdayRow() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide.none),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _iconBox('🎁', const Color(0xFFFF2D55)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('生日', style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: _pickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      _birthday.isEmpty ? '请选择生日' : _birthday,
                      style: TextStyle(
                        fontSize: 15,
                        color: _birthday.isEmpty ? const Color(0xFFC7C7CC) : const Color(0xFF1C1C1E),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthday.isNotEmpty ? DateTime.tryParse(_birthday) ?? now : now,
      firstDate: DateTime(1950),
      lastDate: now,
      locale: const Locale('zh'),
    );
    if (picked != null) {
      setState(() {
        _birthday = '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  // ========== 开票信息 ==========

  Widget _buildInvoiceCard() {
    return _formCard('开票信息', [
      _buildFormRow('🏦', '发票单位', '请输入发票单位名称', _invoiceCompanyController, maxLength: 100, iconBg: const Color(0xFF5856D6)),
      _buildFormRow('🧾', '开票税号', '请输入开票税号', _invoiceNumberController, maxLength: 100, iconBg: const Color(0xFF5856D6)),
      _buildFormRow('🏛️', '开户银行', '请输入开户银行', _invoiceBankController, maxLength: 255, iconBg: const Color(0xFF5856D6)),
      _buildFormRow('💳', '银行账户', '请输入银行账户', _invoiceBankNumController, maxLength: 255, keyboardType: TextInputType.number, iconBg: const Color(0xFF5856D6)),
      _buildFormRow('📞', '开票电话', '请输入开票电话', _invoiceMobileController, maxLength: 255, keyboardType: TextInputType.phone, iconBg: const Color(0xFF5856D6)),
      _buildFormRow('📍', '开票地址', '请输入开票地址', _invoiceAddressController, maxLength: 255, iconBg: const Color(0xFF5856D6), isLast: true),
    ]);
  }

  // ========== 收货信息 ==========

  Widget _buildReceivingCard() {
    return _formCard('收货信息', [
      _buildFormRow('👤', '收货联系人', '请输入收货联系人', _receivingPersonController, maxLength: 255, iconBg: const Color(0xFF34C759)),
      _buildFormRow('📱', '收货电话', '请输入收货电话', _receivingMobileController, maxLength: 255, keyboardType: TextInputType.phone, iconBg: const Color(0xFF34C759)),
      _buildFormRow('📍', '收货地址', '请输入收货地址', _receivingAddressController, maxLength: 255, iconBg: const Color(0xFF34C759), isLast: true),
    ]);
  }

  // ========== 财务信息 ==========

  Widget _buildFinancialCard() {
    return _formCard('财务信息', [
      _buildFormRow('👤', '财务联系人', '请输入财务联系人', _financialPersonController, maxLength: 255, iconBg: const Color(0xFFFF9500)),
      _buildFormRow('📱', '财务电话', '请输入财务电话', _financialMobileController, maxLength: 255, keyboardType: TextInputType.phone, iconBg: const Color(0xFFFF9500), isLast: true),
    ]);
  }

  // ========== 爱好标签 ==========

  Widget _buildHobbyCard() {
    return _tagCard('💖', '爱好', Color(0xFFFF2D55), _hobbyController, _hobbies,
      onAdd: () => _addTag(_hobbyController, _hobbies, (v) => setState(() => _hobbies = v)),
      onRemove: (i) => setState(() => _hobbies.removeAt(i)),
    );
  }

  // ========== 联系人标签 ==========

  Widget _buildTagCard() {
    return _tagCard('🏷️', '标签', Color(0xFF007AFF), _tagController, _tags,
      onAdd: () => _addTag(_tagController, _tags, (v) => setState(() => _tags = v)),
      onRemove: (i) => setState(() => _tags.removeAt(i)),
    );
  }

  void _addTag(TextEditingController ctrl, List<String> list, ValueChanged<List<String>> onChanged) {
    final text = ctrl.text.trim();
    if (text.length > 20) {
      AppToast.show(context, '单个标签不能超过 20 个字', type: AppToastType.warning);
      return;
    }
    if (text.isNotEmpty && !list.contains(text)) {
      onChanged([...list, text]);
      ctrl.clear();
    }
  }

  // ========== 底部按钮 ==========

  Widget _buildBottomBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.7),
        border: const Border(top: BorderSide(color: Color(0x0D000000), width: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => context.pop(),
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F2F7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Center(
                  child: Text('取消', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              onTap: _loading ? null : _handleSave,
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFF007AFF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: _loading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(_isEditMode ? '保存' : '添加', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ========== 通用组件 ==========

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

  Widget _buildFormRow(String icon, String label, String hint, TextEditingController controller,
      {bool required = false, Color iconBg = const Color(0xFF007AFF), TextInputType? keyboardType, bool isLast = false, int? maxLength}) {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, isLast ? 16 : 12),
      decoration: BoxDecoration(
        border: isLast ? const Border(bottom: BorderSide.none) : const Border(bottom: BorderSide(color: Color(0x0D000000), width: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _iconBox(icon, iconBg),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
                    if (required) const Text(' *', style: TextStyle(color: Color(0xFFFF3B30), fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: controller,
                  keyboardType: keyboardType,
                  maxLength: maxLength,
                  // 计数器会占用行高，这里不展示
                  buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                  // 文本选择工具条强制中文
                  contextMenuBuilder: chineseContextMenuBuilder,
                  decoration: InputDecoration.collapsed(
                    hintText: hint,
                    hintStyle: const TextStyle(fontSize: 15, color: Color(0xFFC7C7CC)),
                  ),
                  style: const TextStyle(fontSize: 15, color: Color(0xFF1C1C1E)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tagCard(String icon, String title, Color iconColor, TextEditingController ctrl, List<String> items,
      {required VoidCallback onAdd, required ValueChanged<int> onRemove}) {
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
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F2F7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: ctrl,
                    maxLength: 20,
                    buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                    textAlignVertical: TextAlignVertical.center,
                    // 文本选择工具条强制中文
                    contextMenuBuilder: chineseContextMenuBuilder,
                    decoration: InputDecoration(
                      hintText: '输入后按添加',
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFFC7C7CC)),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      isDense: true,
                    ),
                    style: const TextStyle(fontSize: 13),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => onAdd(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onAdd,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF007AFF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Center(
                    child: Text('添加', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                  ),
                ),
              ),
            ],
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: items.asMap().entries.map((e) {
                final isHobby = icon == '💖';
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isHobby ? const Color(0x1AFF2D55) : const Color(0x1A007AFF),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(e.value, style: TextStyle(fontSize: 12, color: isHobby ? const Color(0xFFFF2D55) : const Color(0xFF007AFF))),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () => onRemove(e.key),
                        child: Text('×', style: TextStyle(fontSize: 16, color: isHobby ? const Color(0xFFFF2D55) : const Color(0xFF007AFF), fontWeight: FontWeight.w300)),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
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
