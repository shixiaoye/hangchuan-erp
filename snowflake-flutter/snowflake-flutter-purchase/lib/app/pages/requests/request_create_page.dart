import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/purchase_api.dart';

/// 发起采购申请 — 复刻小程序 purchase-request/create.vue
class RequestCreatePage extends StatefulWidget {
  const RequestCreatePage({super.key});

  @override
  State<RequestCreatePage> createState() => _RequestCreatePageState();
}

class _RequestCreatePageState extends State<RequestCreatePage> {
  final _orderNoController = TextEditingController();
  final _amountController = TextEditingController();
  final _remarkController = TextEditingController();
  String _priority = '0'; // 0一般 / 1紧急 / 2重要

  // 动态物料明细
  final List<_ItemRow> _items = [];
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // 初始一行明细
    _items.add(_ItemRow());
  }

  @override
  void dispose() {
    _orderNoController.dispose();
    _amountController.dispose();
    _remarkController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  void _addItem() {
    setState(() => _items.add(_ItemRow()));
  }

  void _removeItem(int index) {
    if (_items.length <= 1) {
      setState(() => _error = '至少保留一条明细');
      return;
    }
    setState(() {
      _items[index].dispose();
      _items.removeAt(index);
      _error = null;
    });
  }

  Future<void> _submit() async {
    setState(() => _error = null);

    // 校验生产订单号
    final orderNo = _orderNoController.text.trim();
    if (orderNo.isEmpty) {
      setState(() => _error = '请输入生产订单号');
      return;
    }

    // 校验明细
    for (final item in _items) {
      final name = item.nameController.text.trim();
      if (name.isEmpty) {
        setState(() => _error = '请填写物料名称');
        return;
      }
      final qty = double.tryParse(item.qtyController.text.trim()) ?? 0;
      if (qty <= 0) {
        setState(() => _error = '请填写正确的需求数量');
        return;
      }
    }

    setState(() => _submitting = true);
    try {
      final res = await PurchaseApi.createRequest(
        productionOrderNo: orderNo,
        priority: _priority,
        estimatedAmount: double.tryParse(_amountController.text.trim()) ?? 0,
        remark: _remarkController.text.trim(),
        detailList: _items.map((item) {
          return {
            'materialName': item.nameController.text.trim(),
            'specification': item.specController.text.trim(),
            'unit': item.unitController.text.trim(),
            'requiredQuantity': double.tryParse(item.qtyController.text.trim()) ?? 0,
          };
        }).toList(),
      );
      if (!mounted) return;
      if (res.isSuccess) {
        AppToast.show(context, '提交成功', type: AppToastType.success);
        context.go('/requests');
      } else {
        setState(() => _error = res.msg ?? '提交失败，请重试');
      }
    } catch (e) {
      if (mounted) setState(() => _error = '网络请求失败');
      debugPrint('创建申请-失败: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: const NavBar(title: '发起采购申请'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildBaseForm(),
            const SizedBox(height: 16),
            _buildItemsForm(),
            const SizedBox(height: 16),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Center(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: kErrorColor, fontSize: 13),
                  ),
                ),
              ),
            // 提交按钮
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: kPrimaryColor.withOpacity(0.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(
                  _submitting ? '提交中...' : '提交申请',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  // ========== 基本信息 ==========
  Widget _buildBaseForm() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '基本信息',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(height: 16),
          // 生产订单号
          _buildLabel('生产订单号 *'),
          const SizedBox(height: 6),
          _buildTextField(
            controller: _orderNoController,
            hint: '请输入生产订单号',
            icon: Icons.fact_check_outlined,
          ),
          const SizedBox(height: 16),
          // 优先级
          _buildLabel('优先级'),
          const SizedBox(height: 6),
          Row(
            children: [
              _buildPriorityChip('一般', '0'),
              const SizedBox(width: 8),
              _buildPriorityChip('紧急', '1'),
              const SizedBox(width: 8),
              _buildPriorityChip('重要', '2'),
            ],
          ),
          const SizedBox(height: 16),
          // 预估金额
          _buildLabel('预估金额'),
          const SizedBox(height: 6),
          _buildTextField(
            controller: _amountController,
            hint: '请输入预估金额',
            icon: Icons.payments_outlined,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 16),
          // 备注
          _buildLabel('备注'),
          const SizedBox(height: 6),
          _buildTextField(
            controller: _remarkController,
            hint: '请输入备注信息',
            icon: Icons.notes_outlined,
            maxLines: 3,
          ),
        ],
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF1C1C1E)),
    );
  }

  Widget _buildPriorityChip(String label, String value) {
    final isActive = _priority == value;
    return GestureDetector(
      onTap: () => setState(() => _priority = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? kPrimaryColor.withOpacity(0.1) : Colors.white.withOpacity(0.5),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? kPrimaryColor : Colors.white.withOpacity(0.8),
            width: isActive ? 1.2 : 0.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            color: isActive ? kPrimaryColor : kTextSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Icon(icon, size: 18, color: kTextSecondary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              maxLines: maxLines,
              keyboardType: keyboardType,
              style: const TextStyle(fontSize: 15, color: Color(0xFF1C1C1E)),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(fontSize: 15, color: Color(0xFFC7C7CC)),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ========== 物料明细 ==========
  Widget _buildItemsForm() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '物料明细（${_items.length}）',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
              ),
              // 添加行
              GestureDetector(
                onTap: _addItem,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: kPrimaryColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 16, color: kPrimaryColor),
                      SizedBox(width: 2),
                      Text('添加物料', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kPrimaryColor)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _items.length; i++) ...[
            if (i > 0) const Divider(height: 16, color: Color(0x0A000000)),
            _buildItemEditor(i, _items[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildItemEditor(int index, _ItemRow item) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 行头：序号 + 删除
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '明细 ${index + 1}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: kTextSecondary),
            ),
            GestureDetector(
              onTap: () => _removeItem(index),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: kErrorColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.delete_outline, size: 14, color: kErrorColor),
                    SizedBox(width: 2),
                    Text('删除', style: TextStyle(fontSize: 11, color: kErrorColor)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // 物料名称
        _buildLabel('物料名称 *'),
        const SizedBox(height: 6),
        _buildTextField(
          controller: item.nameController,
          hint: '请输入物料名称',
          icon: Icons.inventory_2_outlined,
        ),
        const SizedBox(height: 12),
        // 规格
        _buildLabel('规格'),
        const SizedBox(height: 6),
        _buildTextField(
          controller: item.specController,
          hint: '请输入规格型号',
          icon: Icons.straighten_outlined,
        ),
        const SizedBox(height: 12),
        // 数量 + 单位
        Row(
          children: [
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLabel('需求数量 *'),
                  const SizedBox(height: 6),
                  _buildTextField(
                    controller: item.qtyController,
                    hint: '请输入数量',
                    icon: Icons.numbers_outlined,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLabel('单位'),
                  const SizedBox(height: 6),
                  _buildTextField(
                    controller: item.unitController,
                    hint: '如：个',
                    icon: Icons.square_foot_outlined,
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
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

/// 单行物料明细的输入控制器
class _ItemRow {
  final nameController = TextEditingController();
  final specController = TextEditingController();
  final qtyController = TextEditingController();
  final unitController = TextEditingController();

  void dispose() {
    nameController.dispose();
    specController.dispose();
    qtyController.dispose();
    unitController.dispose();
  }
}
