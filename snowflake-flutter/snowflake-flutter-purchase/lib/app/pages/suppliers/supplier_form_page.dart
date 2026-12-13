import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../common/components/app_bottom_sheet.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/purchase_api.dart';

/// 供应商表单页（新增/编辑共用）
class SupplierFormPage extends StatefulWidget {
  final int? id; // null=新增，否则编辑

  const SupplierFormPage({super.key, this.id});

  @override
  State<SupplierFormPage> createState() => _SupplierFormPageState();
}

class _SupplierFormPageState extends State<SupplierFormPage> {
  bool _loading = false; // 编辑时先拉详情
  bool _saving = false;

  // 基本信息
  final _nameCtrl = TextEditingController();
  // 登录账号（供应商门户登录用，可后置在详情页设置）
  final _accountCtrl = TextEditingController();
  final _personCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  // 省市区（三级联动下拉选择）
  final List<_RegionNode> _regions = [];
  String _province = '';
  String _city = '';
  String _district = '';
  // 经营信息
  final _productsCtrl = TextEditingController();
  final _paymentCtrl = TextEditingController();
  final _deliveryCtrl = TextEditingController();
  final _settlementCtrl = TextEditingController();
  // 信用信息（手动维护，后端无自动计算）
  final _scoreCtrl = TextEditingController();
  String _level = '3'; // 1=优秀 2=良好 3=一般 4=较差 5=差
  // 备注
  final _remarkCtrl = TextEditingController();
  // 状态（编辑时可切换）
  bool _active = true;

  bool get _isEdit => widget.id != null;

  @override
  void initState() {
    super.initState();
    _loading = _isEdit;
    _loadRegions();
    if (_isEdit) _loadDetail();
  }

  Future<void> _loadRegions() async {
    try {
      final raw = await rootBundle.loadString('assets/region/region_data.json');
      final list = jsonDecode(raw) as List<dynamic>;
      if (!mounted) return;
      setState(() {
        _regions.addAll(list.map((e) => _RegionNode.fromJson(e as Map<String, dynamic>)));
      });
    } catch (e) {
      debugPrint('加载省市区数据失败: $e');
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _accountCtrl.dispose();
    _personCtrl.dispose();
    _phoneCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _productsCtrl.dispose();
    _paymentCtrl.dispose();
    _deliveryCtrl.dispose();
    _settlementCtrl.dispose();
    _scoreCtrl.dispose();
    _remarkCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    final res = await PurchaseApi.supplierDetail(widget.id!);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      final s = res.data!;
      setState(() {
        _nameCtrl.text = s['supplierName']?.toString() ?? '';
        _accountCtrl.text = s['account']?.toString() ?? '';
        _personCtrl.text = s['contactPerson']?.toString() ?? '';
        _phoneCtrl.text = s['contactPhone']?.toString() ?? '';
        _mobileCtrl.text = s['contactMobile']?.toString() ?? '';
        _emailCtrl.text = s['contactEmail']?.toString() ?? '';
        _addressCtrl.text = s['contactAddress']?.toString() ?? '';
        _province = s['province']?.toString() ?? '';
        _city = s['city']?.toString() ?? '';
        _district = s['district']?.toString() ?? '';
        _productsCtrl.text = s['mainProducts']?.toString() ?? '';
        _paymentCtrl.text = s['paymentTerms']?.toString() ?? '';
        _deliveryCtrl.text = s['deliveryCycle']?.toString() ?? '';
        _settlementCtrl.text = s['settlementMethod']?.toString() ?? '';
        // 信用评分（整数省略小数位展示）
        final sc = (s['creditScore'] as num?)?.toDouble() ?? 0;
        _scoreCtrl.text = sc == 0
            ? ''
            : (sc == sc.truncateToDouble() ? '${sc.toInt()}' : sc.toString());
        _level = s['creditLevel']?.toString() ?? '3';
        _remarkCtrl.text = s['remark']?.toString() ?? '';
        _active = '${s['status'] ?? '1'}' == '1';
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
      _toast(res.msg ?? '加载供应商信息失败');
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _toast('请输入供应商名称');
      return;
    }
    setState(() => _saving = true);
    final data = <String, dynamic>{
      'supplierName': name,
      'account': _accountCtrl.text.trim(),
      'contactPerson': _personCtrl.text.trim(),
      'contactPhone': _phoneCtrl.text.trim(),
      'contactMobile': _mobileCtrl.text.trim(),
      'contactEmail': _emailCtrl.text.trim(),
      'contactAddress': _addressCtrl.text.trim(),
      'province': _province,
      'city': _city,
      'district': _district,
      'mainProducts': _productsCtrl.text.trim(),
      'paymentTerms': _paymentCtrl.text.trim(),
      // 后端 deliveryCycle 为 int（天数）：空值传 null，非空转整数
      'deliveryCycle': _deliveryCtrl.text.trim().isEmpty
          ? null
          : int.tryParse(_deliveryCtrl.text.trim()) ?? 0,
      'settlementMethod': _settlementCtrl.text.trim(),
      // 信用评分/等级（空评分默认 60，与后端默认一致）
      'creditScore': double.tryParse(_scoreCtrl.text.trim()) ?? 60,
      'creditLevel': _level.isEmpty ? '3' : _level,
      'remark': _remarkCtrl.text.trim(),
      'status': _active ? '1' : '0',
    };
    final res = _isEdit
        ? await PurchaseApi.updateSupplier(widget.id!, data)
        : await PurchaseApi.createSupplier(data);
    if (!mounted) return;
    setState(() => _saving = false);
    if (res.isSuccess) {
      _toast(_isEdit ? '保存成功' : '新增成功');
      Navigator.pop(context, true);
    } else {
      _toast(res.msg ?? '保存失败');
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: NavBar(title: _isEdit ? '编辑供应商' : '新增供应商'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : GestureDetector(
              // 点击空白处收起键盘
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusScope.of(context).unfocus(),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSection(
                      '基本信息',
                      children: [
                        _buildTextField(controller: _nameCtrl, hint: '供应商名称 *', icon: Icons.business_outlined),
                        const SizedBox(height: 10),
                        _buildTextField(controller: _accountCtrl, hint: '登录账号（供应商门户登录）', icon: Icons.person_outline),
                        const SizedBox(height: 10),
                        _buildTextField(controller: _personCtrl, hint: '联系人', icon: Icons.person_outline),
                        const SizedBox(height: 10),
                        _buildTextField(controller: _phoneCtrl, hint: '联系电话', icon: Icons.phone_outlined, keyboardType: TextInputType.phone),
                        const SizedBox(height: 10),
                        _buildTextField(controller: _mobileCtrl, hint: '手机号', icon: Icons.smartphone_outlined, keyboardType: TextInputType.phone),
                        const SizedBox(height: 10),
                        _buildTextField(controller: _emailCtrl, hint: '邮箱', icon: Icons.mail_outline, keyboardType: TextInputType.emailAddress),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: _buildRegionField('省', _province)),
                            const SizedBox(width: 8),
                            Expanded(child: _buildRegionField('市', _city)),
                            const SizedBox(width: 8),
                            Expanded(child: _buildRegionField('区', _district)),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _buildTextField(controller: _addressCtrl, hint: '详细地址', icon: Icons.location_on_outlined),
                        if (_isEdit) ...[
                          const SizedBox(height: 10),
                          _buildStatusSwitch(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildSection(
                      '经营信息',
                      children: [
                        _buildTextField(controller: _productsCtrl, hint: '主营产品', icon: Icons.category_outlined),
                        const SizedBox(height: 10),
                        _buildTextField(controller: _paymentCtrl, hint: '付款条件', icon: Icons.payments_outlined),
                        const SizedBox(height: 10),
                        _buildTextField(
                          controller: _deliveryCtrl,
                          hint: '交货周期',
                          icon: Icons.timer_outlined,
                          keyboardType: TextInputType.number,
                          formatters: [FilteringTextInputFormatter.digitsOnly],
                          suffix: '天',
                        ),
                        const SizedBox(height: 10),
                        _buildTextField(controller: _settlementCtrl, hint: '结算方式', icon: Icons.account_balance_wallet_outlined),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildSection(
                      '其他信息',
                      children: [
                        _buildTextField(
                          controller: _scoreCtrl,
                          hint: '信用评分（0-100）',
                          icon: Icons.star_outline,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          formatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                            LengthLimitingTextInputFormatter(5),
                          ],
                          suffix: '分',
                        ),
                        const SizedBox(height: 10),
                        _buildLevelField(),
                        const SizedBox(height: 10),
                        _buildTextField(controller: _remarkCtrl, hint: '备注', icon: Icons.notes_outlined, maxLines: 3),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, -4))],
        ),
        child: SizedBox(
          height: 46,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kPrimaryColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('保存', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
        ),
      ),
    );
  }

  // ========== 分组卡片 ==========
  Widget _buildSection(String title, {required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  // ========== 省市区选择器（同输入框样式，点击弹三级联动） ==========
  Widget _buildRegionField(String label, String value) {
    return GestureDetector(
      onTap: _regions.isEmpty ? null : _pickRegion,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white, width: 1),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.map_outlined, size: 18, color: kTextSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                value.isEmpty ? label : value,
                style: TextStyle(
                  fontSize: 15,
                  color: value.isEmpty ? const Color(0xFFC7C7CC) : kTextPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 18, color: kTextSecondary),
          ],
        ),
      ),
    );
  }

  // ========== 信用等级选择器（同输入框样式，点击弹层单选） ==========
  Widget _buildLevelField() {
    final name = _levelName(_level);
    return GestureDetector(
      onTap: _pickLevel,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white, width: 1),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.workspace_premium_outlined, size: 18, color: kTextSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _level.isEmpty ? '信用等级' : '信用等级：$name',
                style: TextStyle(
                  fontSize: 15,
                  color: _level.isEmpty ? const Color(0xFFC7C7CC) : kTextPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 18, color: kTextSecondary),
          ],
        ),
      ),
    );
  }

  // ========== 信用等级底部弹层（1=优秀 ~ 5=差） ==========
  Future<void> _pickLevel() async {
    final idx = await showAppPickerSheet(
      context,
      title: '选择信用等级',
      options: [
        for (final opt in _levelOptions) AppPickerOption(label: '${opt.$1}. ${opt.$2}'),
      ],
      selectedIndex: _levelOptions.indexWhere((opt) => opt.$1 == _level),
    );
    if (idx == null || !mounted) return;
    setState(() => _level = _levelOptions[idx].$1);
  }

  // ========== 省市区三级联动底部弹层 ==========
  Future<void> _pickRegion() async {
    if (_regions.isEmpty) return;
    var selP = _regions.indexWhere((p) => p.name == _province);
    if (selP < 0) selP = 0;
    var selC = -1;
    var selD = -1;
    if (_city.isNotEmpty && selP < _regions.length) {
      selC = _regions[selP].children.indexWhere((c) => c.name == _city);
    }
    if (selC >= 0 && _district.isNotEmpty) {
      selD = _regions[selP].children[selC].children.indexWhere((d) => d.name == _district);
    }

    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFFF2F2F7),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final cities = _regions[selP].children;
          final selCity = (selC >= 0 && selC < cities.length) ? cities[selC] : null;
          final districts = selCity?.children ?? const <_RegionNode>[];
          final selDistrict = (selD >= 0 && selD < districts.length) ? districts[selD] : null;
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.6,
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Row(
                      children: [
                        const Text(
                          '选择省市区',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: const Text('取消', style: TextStyle(fontSize: 14, color: kTextSecondary)),
                        ),
                        const SizedBox(width: 16),
                        GestureDetector(
                          onTap: () {
                            if (!mounted) return;
                            setState(() {
                              _province = _regions[selP].name;
                              _city = selCity?.name ?? '';
                              _district = selDistrict?.name ?? '';
                            });
                            Navigator.pop(ctx);
                          },
                          child: const Text(
                            '完成',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kInfoColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 0.5, color: Color(0x14000000)),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _RegionList(
                            items: _regions,
                            selected: selP,
                            onTap: (i) => setSheet(() {
                              selP = i;
                              selC = -1;
                              selD = -1;
                            }),
                          ),
                        ),
                        Expanded(
                          child: _RegionList(
                            items: cities,
                            selected: selC,
                            onTap: (i) => setSheet(() {
                              selC = i;
                              selD = -1;
                            }),
                          ),
                        ),
                        Expanded(
                          child: _RegionList(
                            items: districts,
                            selected: selD,
                            onTap: (i) => setSheet(() {
                              selD = i;
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ========== 输入框（对齐供应商搜索框：白底 + 白色外边框圆角14 + 淡阴影） ==========
  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    int maxLines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? formatters,
    String? suffix,
  }) {
    final multi = maxLines > 1;
    return Container(
      height: multi ? null : 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        // 单行垂直居中图标与文字；多行时顶部对齐
        crossAxisAlignment: multi ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          if (multi)
            Padding(
              padding: const EdgeInsets.only(top: 13),
              child: Icon(icon, size: 18, color: kTextSecondary),
            )
          else
            Icon(icon, size: 18, color: kTextSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              maxLines: maxLines,
              keyboardType: keyboardType,
              style: const TextStyle(fontSize: 15, color: kTextPrimary),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(color: Color(0xFFC7C7CC), fontSize: 15),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Colors.white, width: 1),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Colors.white, width: 1),
                ),
                contentPadding: multi ? const EdgeInsets.only(top: 12) : EdgeInsets.zero,
                isDense: true,
              ),
              inputFormatters: [
                if (formatters != null) ...formatters,
                FilteringTextInputFormatter.deny(RegExp(r'[^\u0000-\uFFFF]')),
              ],
              contextMenuBuilder: buildZhContextMenu,
            ),
          ),
          if (suffix != null) ...[
            const SizedBox(width: 6),
            Text(suffix, style: const TextStyle(fontSize: 14, color: kTextSecondary)),
          ],
        ],
      ),
    );
  }

  // ========== 状态开关（仅编辑模式） ==========
  Widget _buildStatusSwitch() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.toggle_on_outlined, size: 18, color: kTextSecondary),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('供应商状态', style: TextStyle(fontSize: 15, color: Color(0xFF1C1C1E))),
          ),
          Text(
            _active ? '合作中' : '已停用',
            style: TextStyle(fontSize: 13, color: _active ? kSuccessColor : kTextTertiary),
          ),
          Switch(
            value: _active,
            activeTrackColor: kSuccessColor,
            onChanged: (v) => setState(() => _active = v),
          ),
        ],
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
}

/// 信用等级选项（对齐字典 sys_credit_level：1=优秀 ~ 5=差）
const _levelOptions = [
  ('1', '优秀'),
  ('2', '良好'),
  ('3', '一般'),
  ('4', '较差'),
  ('5', '差'),
];

/// 等级编码 → 中文名（未知编码显示原值）
String _levelName(String code) {
  for (final opt in _levelOptions) {
    if (opt.$1 == code) return opt.$2;
  }
  return code.isEmpty ? '' : code;
}

/// 省市区节点（assets/region/region_data.json）
class _RegionNode {
  final String code;
  final String name;
  final List<_RegionNode> children;

  const _RegionNode({required this.code, required this.name, required this.children});

  factory _RegionNode.fromJson(Map<String, dynamic> json) => _RegionNode(
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        children: ((json['children'] as List<dynamic>?) ?? [])
            .map((e) => _RegionNode.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// 省市区弹层单列列表
class _RegionList extends StatelessWidget {
  final List<_RegionNode> items;
  final int selected;
  final ValueChanged<int> onTap;

  const _RegionList({required this.items, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: items.length,
      itemBuilder: (ctx, i) {
        final active = i == selected;
        return GestureDetector(
          onTap: () => onTap(i),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            color: active ? kInfoColor.withOpacity(0.1) : Colors.transparent,
            child: Text(
              items[i].name,
              style: TextStyle(
                fontSize: 14,
                color: active ? kInfoColor : const Color(0xFF1C1C1E),
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      },
    );
  }
}
