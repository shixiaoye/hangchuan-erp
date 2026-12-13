import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../../common/theme/app_colors.dart';
import 'temp_material.dart';

/// 物料编辑页 — 由提交送货单页「新增物料 / 编辑物料」进入
///
/// 原为底部弹层：9 个输入字段（名称、规格、长度、材质、数量、单位、单价、金额、备注），
/// 键盘弹起后可用高度被压到 260 左右，改一个字段要反复滚动；且面板挂在
/// showModalBottomSheet 的独立子树上，金额联动要靠 _sheetSetState 反向挂钩。
/// 按「输入项 ≥3 → 独立页面」改造：保存返回编辑后的 TempMaterial，
/// 取消/返回不返回数据，由列表页决定新增还是替换。
class MaterialEditPage extends StatefulWidget {
  final bool isAdd;
  final TempMaterial initial;

  const MaterialEditPage({
    super.key,
    required this.isAdd,
    required this.initial,
  });

  @override
  State<MaterialEditPage> createState() => _MaterialEditPageState();
}

class _MaterialEditPageState extends State<MaterialEditPage> {
  /// 页面内独立副本：取消时不污染列表里的原行
  late final TempMaterial _m;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _specCtrl;
  late final TextEditingController _lengthCtrl;
  late final TextEditingController _materialCtrl;
  late final TextEditingController _quantityCtrl;
  late final TextEditingController _unitCtrl;
  late final TextEditingController _unitPriceCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _remarkCtrl;

  @override
  void initState() {
    super.initState();
    _m = widget.initial.copy();
    _nameCtrl = TextEditingController(text: _m.name);
    _specCtrl = TextEditingController(text: _m.spec);
    _lengthCtrl = TextEditingController(text: _m.length);
    _materialCtrl = TextEditingController(text: _m.material);
    _quantityCtrl = TextEditingController(text: _m.quantity);
    _unitCtrl = TextEditingController(text: _m.unit);
    _unitPriceCtrl = TextEditingController(text: _m.unitPrice);
    _amountCtrl = TextEditingController(text: _m.amount);
    _remarkCtrl = TextEditingController(text: _m.remark);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _specCtrl.dispose();
    _lengthCtrl.dispose();
    _materialCtrl.dispose();
    _quantityCtrl.dispose();
    _unitCtrl.dispose();
    _unitPriceCtrl.dispose();
    _amountCtrl.dispose();
    _remarkCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (_m.name.trim().isEmpty) {
      AppToast.show(context, '请输入物料名称');
      return;
    }
    context.pop(_m);
  }

  void _stepQty(int delta) {
    final cur = double.tryParse(_m.quantity) ?? 0;
    final next = cur + delta;
    if (next < 0) return;
    // 整数不留 .0（直接回填输入框，2422.0 观感差）
    final text =
        next == next.truncateToDouble() ? next.toStringAsFixed(0) : '$next';
    _quantityCtrl.text = text;
    _m.quantity = text;
    _recalcAmount();
  }

  /// 金额 = 数量 × 单价，并回填金额输入框
  void _recalcAmount() {
    final qty = double.tryParse(_m.quantity) ?? 0;
    final price = double.tryParse(_m.unitPrice) ?? 0;
    _m.amount = (qty * price).toStringAsFixed(2);
    _amountCtrl.text = _m.amount;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: Column(
        children: [
          NavBar(title: widget.isAdd ? '新增物料' : '编辑物料'),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusScope.of(context).unfocus(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.8),
                        width: 0.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.06),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        _field('物料名称', '请输入物料名称', _nameCtrl,
                            onChanged: (v) => _m.name = v,
                            isRequired: true),
                        _field('规格型号', '请输入规格型号', _specCtrl,
                            onChanged: (v) => _m.spec = v),
                        _field('长度', '请输入长度', _lengthCtrl,
                            onChanged: (v) => _m.length = v),
                        _field('材质', '请输入材质', _materialCtrl,
                            onChanged: (v) => _m.material = v),
                        _field('数量', '请输入数量', _quantityCtrl,
                            onChanged: (v) {
                              _m.quantity = v;
                              _recalcAmount();
                            },
                            decimalInput: true,
                            suffix: _qtyStepper()),
                        _field('单位', '请输入单位', _unitCtrl,
                            onChanged: (v) => _m.unit = v),
                        _field('单价', '请输入单价', _unitPriceCtrl,
                            onChanged: (v) {
                              _m.unitPrice = v;
                              _recalcAmount();
                            },
                            decimalInput: true),
                        _field('金额', '自动计算', _amountCtrl,
                            onChanged: (v) => _m.amount = v,
                            keyboardType: TextInputType.number),
                        // 物料分类不在供应商端采集：值沿用采购订单明细带出的分类，
                        // 供应商无从判断分类，仅提交时原样上送
                        _field('备注', '选填', _remarkCtrl,
                            onChanged: (v) => _m.remark = v),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              top: BorderSide(color: Color(0x14000000), width: 0.5),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => context.pop(),
                  child: Container(
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F7),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text(
                      '取消',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: kTextSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: GestureDetector(
                  onTap: _save,
                  child: Container(
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: kInfoColor,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: kInfoColor.withOpacity(0.32),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Text(
                      '保存',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 字段行（左标签 + 右灰底输入框），排版沿用原弹层以保证观感一致
  Widget _field(
    String label,
    String hint,
    TextEditingController controller, {
    ValueChanged<String>? onChanged,
    TextInputType? keyboardType,
    // 小数输入：键盘带小数点，限 2 位小数
    bool decimalInput = false,
    bool isRequired = false,
    Widget? suffix,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          SizedBox(
            width: 76,
            child: Text(
              isRequired ? '$label *' : label,
              style: const TextStyle(fontSize: 14, color: kTextSecondary),
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              keyboardType: decimalInput
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : keyboardType,
              // 文本选择工具条强制中文（复制/粘贴/全选）
              contextMenuBuilder: buildZhContextMenu,
              style: const TextStyle(fontSize: 14, color: kTextPrimary),
              inputFormatters:
                  decimalInput || keyboardType == TextInputType.number
                      ? [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'^\d*\.?\d{0,2}')),
                        ]
                      : null,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle:
                    const TextStyle(fontSize: 13, color: kTextTertiary),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFF2F2F7),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: kInfoColor),
                ),
              ),
            ),
          ),
          if (suffix != null) ...[const SizedBox(width: 8), suffix],
        ],
      ),
    );
  }

  /// 数量步进器（−/＋，免键盘输入）
  Widget _qtyStepper() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _stepBtn('-', () => _stepQty(-1)),
        const SizedBox(width: 8),
        _stepBtn('+', () => _stepQty(1)),
      ],
    );
  }

  Widget _stepBtn(String icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFE8F4FF),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: kInfoColor.withOpacity(0.3)),
        ),
        child: Text(
          icon,
          style: const TextStyle(
              fontSize: 18,
              color: kInfoColor,
              fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
