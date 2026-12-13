import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/supplier_api.dart';

/// 补发出货单页（对齐小程序 pkgSupplierPortal/replenish-outbound）
class ReplenishOutboundPage extends StatefulWidget {
  final Map<String, dynamic>? extra;

  const ReplenishOutboundPage({super.key, this.extra});

  @override
  State<ReplenishOutboundPage> createState() =>
      _ReplenishOutboundPageState();
}

class _ReplenishOutboundPageState extends State<ReplenishOutboundPage> {
  // 原差异单信息
  String _parentSubmitId = '';
  String _parentSubmitNo = '';
  String _warehouseName = '';
  String _purchaseOrderNo = '';

  // 送货单信息
  final _licensePlateCtrl = TextEditingController();
  final _driverNameCtrl = TextEditingController();
  final _driverPhoneCtrl = TextEditingController();
  String _deliveryDate = '';

  // 补发物料
  List<Map<String, dynamic>> _materials = [];

  // 提交状态
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _initDate();
    final extra = widget.extra;
    if (extra != null) {
      _parentSubmitId = (extra['parentSubmitId'] ?? '').toString();
      _parentSubmitNo = (extra['parentSubmitNo'] ?? '').toString();
      _warehouseName = (extra['warehouseName'] ?? '').toString();
      _purchaseOrderNo = (extra['purchaseOrderNo'] ?? '').toString();
    }

    // 解析预填的补发物料
    final materialsStr = extra?['materials']?.toString() ?? '';
    if (materialsStr.isNotEmpty) {
      try {
        final decoded = materialsStr.startsWith('%')
            ? Uri.decodeComponent(materialsStr)
            : materialsStr;
        final list = jsonDecode(decoded) as List<dynamic>;
        setState(() {
          _materials = list
              .whereType<Map<String, dynamic>>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        });
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _licensePlateCtrl.dispose();
    _driverNameCtrl.dispose();
    _driverPhoneCtrl.dispose();
    super.dispose();
  }

  void _initDate() {
    final now = DateTime.now();
    _deliveryDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  double _getTotalAmount() {
    double total = 0;
    for (final m in _materials) {
      total += double.tryParse((m['amount'] ?? '0').toString()) ?? 0;
    }
    return total;
  }

  Future<void> _submitForm() async {
    if (_submitting) return;

    // 校验
    if (_parentSubmitId.isEmpty) {
      _showToast('缺少原差异单信息');
      return;
    }
    if (_materials.isEmpty) {
      _showToast('请添加至少一个物料');
      return;
    }

    setState(() => _submitting = true);

    final submitData = {
      'parentSubmitId': int.tryParse(_parentSubmitId) ?? 0,
      // 送货单号系统自动生成（后端生成），前端不再填写
      'deliveryNoteNo': '',
      'deliveryDate': _deliveryDate,
      'licensePlate': _licensePlateCtrl.text.trim(),
      'driverName': _driverNameCtrl.text.trim(),
      'driverPhone': _driverPhoneCtrl.text.trim(),
      'totalAmount': _getTotalAmount(),
      'materials': _materials.map((m) {
        return {
          'materialId': m['materialId'] != null
              ? int.tryParse(m['materialId'].toString())
              : null,
          'materialCode': (m['materialCode'] ?? '').toString(),
          'name': (m['name'] ?? m['materialName'] ?? '').toString(),
          'spec': (m['spec'] ?? '').toString(),
          'length': (m['length'] ?? '').toString(),
          'material': (m['material'] ?? '').toString(),
          'quantity': double.tryParse((m['quantity'] ?? '0').toString()) ?? 0,
          'unit': (m['unit'] ?? '').toString(),
          'unitPrice':
              double.tryParse((m['unitPrice'] ?? '0').toString()) ?? 0,
          'amount': double.tryParse((m['amount'] ?? '0').toString()) ?? 0,
          'categoryId': m['categoryId'] != null
              ? int.tryParse(m['categoryId'].toString())
              : null,
          'categoryName': (m['categoryName'] ?? '').toString(),
        };
      }).toList(),
    };

    try {
      final res = await SupplierApi.replenishOutbound(submitData);
      if (!mounted) return;
      if (res.isSuccess) {
        _showToast('补发提交成功', type: AppToastType.success);
        Future.delayed(const Duration(milliseconds: 1500), () {
          if (mounted) context.pop();
        });
      } else {
        setState(() => _submitting = false);
        _showToast(res.msg ?? '补发提交失败', type: AppToastType.error);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        _showToast('补发提交失败：$e', type: AppToastType.error);
      }
    }
  }

  void _showToast(String msg, {AppToastType type = AppToastType.info}) {
    if (!mounted) return;
    AppToast.show(context, msg, type: type);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: Column(
        children: [
          const NavBar(title: '补发出货'),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 原差异单信息
                  _buildParentInfo(),
                  const SizedBox(height: 14),
                  // 送货单信息
                  _buildSection('🚚 送货单信息', [
                    // 送货单号系统自动生成，无需填写
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text(
                        '送货单号提交后由系统自动生成',
                        style: TextStyle(
                            fontSize: 12, color: kTextTertiary),
                      ),
                    ),
                    _buildDateField(),
                    _buildInputField('车牌号', _licensePlateCtrl,
                        hint: '请输入车牌号'),
                    _buildInputField('司机姓名', _driverNameCtrl,
                        hint: '请输入司机姓名'),
                    _buildInputField('司机电话', _driverPhoneCtrl,
                        hint: '请输入司机电话',
                        keyboardType: TextInputType.phone),
                  ]),
                  const SizedBox(height: 14),
                  // 补发物料
                  _buildSectionHeader(
                      '📦 补发物料（${_materials.length}）',
                      required: true),
                  const SizedBox(height: 10),
                  if (_materials.isEmpty)
                    _buildEmpty()
                  else
                    ..._materials.asMap().entries.map(
                        (e) => _buildMaterialCard(e.key, e.value)),
                ],
              ),
            ),
          ),
          // 底部提交栏
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(
                      color: kDividerColor.withOpacity(0.5),
                      width: 0.5),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('合计金额',
                              style: TextStyle(
                                  fontSize: 12, color: kTextSecondary)),
                          Text(
                            '¥${_getTotalAmount().toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: kErrorColor),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 140,
                      height: 46,
                      child: ElevatedButton(
                        onPressed: _submitting ? null : _submitForm,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kWarningColor,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          disabledBackgroundColor:
                              kWarningColor.withOpacity(0.5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          _submitting ? '提交中...' : '提交补发',
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParentInfo() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x33FF9500)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🔄', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _parentSubmitNo.isEmpty
                      ? '原差异单补发'
                      : '原差异单: $_parentSubmitNo',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: kTextPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (_warehouseName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '目标仓库: $_warehouseName',
              style: const TextStyle(
                  fontSize: 12, color: kTextSecondary),
            ),
          ],
          if (_purchaseOrderNo.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '采购订单: $_purchaseOrderNo',
              style: const TextStyle(
                  fontSize: 12, color: kTextSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(title),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title, {bool required = false}) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: kWarningColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: title,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary),
              ),
              if (required)
                const TextSpan(
                  text: ' *',
                  style: TextStyle(fontSize: 15, color: kErrorColor),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInputField(
    String label,
    TextEditingController controller, {
    String? hint,
    TextInputType? keyboardType,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 14, color: kTextSecondary)),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: keyboardType,
              // 文本选择工具条强制中文（复制/粘贴/全选）
              contextMenuBuilder: buildZhContextMenu,
              style: const TextStyle(fontSize: 14, color: kTextPrimary),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(
                    fontSize: 14, color: kTextTertiary),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFF2F2F7)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFF2F2F7)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: kWarningColor),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateField() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          const SizedBox(
            width: 92,
            child: Text.rich(TextSpan(children: [
              TextSpan(
                  text: '送货日期',
                  style: TextStyle(fontSize: 14, color: kTextSecondary)),
              TextSpan(
                  text: ' *',
                  style: TextStyle(fontSize: 14, color: kErrorColor)),
            ])),
          ),
          Expanded(
            child: GestureDetector(
              onTap: _pickDate,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF2F2F7)),
                ),
                child: Row(
                  children: [
                    Text(
                      _deliveryDate,
                      style: const TextStyle(
                          fontSize: 14, color: kTextPrimary),
                    ),
                    const Spacer(),
                    const Icon(Icons.calendar_today_outlined,
                        size: 15, color: kTextTertiary),
                  ],
                ),
              ),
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
      initialDate: DateTime(now.year, now.month, now.day),
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null && mounted) {
      setState(() {
        _deliveryDate =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white, width: 1),
      ),
      child: const Column(
        children: [
          Text('📦', style: TextStyle(fontSize: 30)),
          SizedBox(height: 6),
          Text('暂无补发物料',
              style: TextStyle(fontSize: 13, color: kTextSecondary)),
        ],
      ),
    );
  }

  Widget _buildMaterialCard(int index, Map<String, dynamic> m) {
    final name = (m['name'] ?? m['materialName'] ?? '未命名物料').toString();
    final spec = (m['spec'] ?? '').toString();
    final qty = (m['quantity'] ?? '0').toString();
    final unit = (m['unit'] ?? '').toString();
    final price = (m['unitPrice'] ?? '0').toString();
    final amount = (m['amount'] ?? '0').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: kWarningColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: kWarningColor),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: kTextPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (spec.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(spec,
                style: const TextStyle(
                    fontSize: 12, color: kTextSecondary)),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '数量: $qty $unit',
                  style: const TextStyle(
                      fontSize: 13, color: kTextPrimary),
                ),
              ),
              Text(
                '单价: ¥${double.tryParse(price)?.toStringAsFixed(2) ?? price}',
                style: const TextStyle(
                    fontSize: 13, color: kTextPrimary),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Spacer(),
              Text(
                '金额: ¥${double.tryParse(amount)?.toStringAsFixed(2) ?? amount}',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: kErrorColor),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
