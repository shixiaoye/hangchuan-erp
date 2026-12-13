import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../api/warehouse_api.dart';
import '../../../common/components/app_toast.dart';
import 'material_library_sheet.dart';

/// 手动入库页 —— 由入库记录页 FAB「手动入库」进入
///
/// 原为列表页内的手搓居中弹窗（88% 屏高，内部再套一层滚动），明细行数由用户
/// 添加决定，弹窗高度不够就要在弹窗里滚两层；改为独立页面后可以利用整屏，
/// 返回键/侧滑返回也走系统路由。
/// 提交成功后 pop 出提示文案，列表页负责刷新并展示。
class ManualInboundPage extends StatefulWidget {
  const ManualInboundPage({super.key});

  @override
  State<ManualInboundPage> createState() => _ManualInboundPageState();
}

class _ManualInboundPageState extends State<ManualInboundPage> {
  bool _submitting = false;
  bool _loadingWarehouses = true;
  List<Map<String, dynamic>> _warehouses = [];
  String _whId = '';
  String _whName = '';

  final TextEditingController _remarkCtrl = TextEditingController();
  final TextEditingController _keeperCtrl = TextEditingController();

  final List<Map<String, dynamic>> _details = [];

  // 物料编辑（底部弹层）
  int _editingIndex = -1;
  int _mMaterialId = 0;
  final TextEditingController _mNameCtrl = TextEditingController();
  final TextEditingController _mNoCtrl = TextEditingController();
  final TextEditingController _mSpecCtrl = TextEditingController();
  final TextEditingController _mUnitCtrl = TextEditingController();
  final TextEditingController _mQtyCtrl = TextEditingController();
  final TextEditingController _mPriceCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadWarehouses();
  }

  @override
  void dispose() {
    _remarkCtrl.dispose();
    _keeperCtrl.dispose();
    _mNameCtrl.dispose();
    _mNoCtrl.dispose();
    _mSpecCtrl.dispose();
    _mUnitCtrl.dispose();
    _mQtyCtrl.dispose();
    _mPriceCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadWarehouses() async {
    final res = await WarehouseApi.listWarehouses();
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      setState(() {
        _warehouses = res.data!
            .whereType<Map<String, dynamic>>()
            .map(
              (e) => {
                'id': e['id']?.toString() ?? '',
                'whName': e['whName']?.toString() ?? '未知仓库',
              },
            )
            .toList();
        _loadingWarehouses = false;
      });
    } else {
      setState(() => _loadingWarehouses = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg, type: AppToastType.success);
  }

  // ==================== 仓库选择 ====================

  Future<void> _pickWarehouse() async {
    if (_loadingWarehouses) {
      _toast('仓库加载中，请稍候');
      return;
    }
    if (_warehouses.isEmpty) {
      _toast('暂无可用仓库');
      return;
    }
    final selected = await showAppPickerSheet(
      context,
      title: '🏭 选择入库仓库',
      options: [
        for (final w in _warehouses)
          AppPickerOption(label: w['whName'] as String? ?? '未知仓库'),
      ],
      selectedIndex: _warehouses.indexWhere((w) => w['id'] == _whId),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _whId = _warehouses[selected]['id'] as String? ?? '';
      _whName = _warehouses[selected]['whName'] as String? ?? '';
    });
  }

  // ==================== 物料明细 ====================

  void _openMaterialEditor([int? index]) {
    _editingIndex = index ?? -1;
    if (index != null) {
      final d = _details[index];
      _mMaterialId = (d['materialId'] as num?)?.toInt() ?? 0;
      _mNameCtrl.text = d['materialName']?.toString() ?? '';
      _mNoCtrl.text = d['materialNo']?.toString() ?? '';
      _mSpecCtrl.text = d['spec']?.toString() ?? '';
      _mUnitCtrl.text = d['unit']?.toString() ?? '';
      _mQtyCtrl.text = (d['quantity'] as num?)?.toString() ?? '';
      _mPriceCtrl.text = (d['unitPrice'] as num? ?? 0).toString();
    } else {
      _mMaterialId = 0;
      _mNameCtrl.clear();
      _mNoCtrl.clear();
      _mSpecCtrl.clear();
      _mUnitCtrl.clear();
      _mQtyCtrl.clear();
      _mPriceCtrl.clear();
    }

    showAppActionSheet(
      context,
      AppActionSheetConfig(
        title: _editingIndex >= 0 ? '📦 编辑物料' : '📦 添加物料',
        hint: '请从物料库选择物料，手工输入无法关联库存',
        children: [
          _sheetField(
            label: '物料名称',
            required: true,
            child: Row(
              children: [
                Expanded(
                  child: AppSheetInput(controller: _mNameCtrl, hint: '请输入物料名称'),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _openMaterialLibrary,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F4FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: kInfoColor.withOpacity(0.3)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 16,
                          color: kInfoColor,
                        ),
                        SizedBox(width: 4),
                        Text(
                          '物料库',
                          style: TextStyle(
                            fontSize: 13,
                            color: kInfoColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _sheetField(
                  label: '物料编号',
                  child: AppSheetInput(controller: _mNoCtrl, hint: '请输入编号'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _sheetField(
                  label: '规格',
                  child: AppSheetInput(controller: _mSpecCtrl, hint: '请输入规格'),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _sheetField(
                  label: '数量',
                  required: true,
                  child: Row(
                    children: [
                      Expanded(
                        child: AppSheetInput(
                          controller: _mQtyCtrl,
                          hint: '数量',
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _qtyStepBtn('-', () => _stepQty(-1)),
                      const SizedBox(width: 6),
                      _qtyStepBtn('+', () => _stepQty(1)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _sheetField(
                  label: '单位',
                  child: AppSheetInput(controller: _mUnitCtrl, hint: '件/个/吨'),
                ),
              ),
            ],
          ),
          _sheetField(
            label: '单价(元)',
            child: AppSheetInput(
              controller: _mPriceCtrl,
              hint: '单价',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ),
        ],
        confirmText: '确定',
        onConfirm: _confirmMaterial,
        dismissible: false,
      ),
    );
  }

  Widget _sheetField({
    required String label,
    required Widget child,
    bool required = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                if (required) ...[
                  const Text(
                    '*',
                    style: TextStyle(fontSize: 14, color: kErrorColor),
                  ),
                  const SizedBox(width: 2),
                ],
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }

  Future<bool> _confirmMaterial() async {
    final name = _mNameCtrl.text.trim();
    final qty = double.tryParse(_mQtyCtrl.text.trim());
    if (name.isEmpty || qty == null || qty <= 0) {
      _toast('请填写物料名称和有效数量');
      return false;
    }
    if (_mMaterialId <= 0) {
      _toast('请点「物料库」选择物料，手工输入无法关联库存');
      return false;
    }
    final unitPrice = double.tryParse(_mPriceCtrl.text.trim()) ?? 0;
    final d = <String, dynamic>{
      'materialId': _mMaterialId,
      'materialNo': _mNoCtrl.text.trim(),
      'materialName': name,
      'spec': _mSpecCtrl.text.trim(),
      'unit': _mUnitCtrl.text.trim(),
      'quantity': qty,
      'unitPrice': unitPrice,
      'amount': (qty * unitPrice).toStringAsFixed(2),
    };
    setState(() {
      if (_editingIndex >= 0 && _editingIndex < _details.length) {
        _details[_editingIndex] = d;
      } else {
        _details.add(d);
      }
    });
    return true;
  }

  void _stepQty(int delta) {
    final cur = double.tryParse(_mQtyCtrl.text.trim()) ?? 0;
    final next = cur + delta;
    if (next < 0) return;
    _mQtyCtrl.text = next.toString();
  }

  Widget _qtyStepBtn(String icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFE8F4FF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kInfoColor.withOpacity(0.3)),
        ),
        child: Text(
          icon,
          style: const TextStyle(
            fontSize: 18,
            color: kInfoColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  /// 物料库：数据量大且要搜全库，保留服务端搜索，单独一个底部弹层
  Future<void> _openMaterialLibrary() async {
    final picked = await showMaterialLibrarySheet(context);
    if (picked == null || !mounted) return;
    setState(() {
      _mMaterialId = (picked['id'] as num?)?.toInt() ?? 0;
      _mNameCtrl.text = picked['materialName']?.toString() ?? '';
      _mNoCtrl.text = picked['materialCode']?.toString() ?? '';
      _mSpecCtrl.text = picked['specification']?.toString() ?? '';
      _mUnitCtrl.text = picked['unit']?.toString() ?? '';
      if (_mQtyCtrl.text.trim().isEmpty) _mQtyCtrl.text = '1';
    });
  }

  void _removeDetail(int index) {
    setState(() => _details.removeAt(index));
  }

  double _totalAmount() {
    double t = 0;
    for (final d in _details) {
      t +=
          (d['quantity'] as num? ?? 0).toDouble() *
          (d['unitPrice'] as num? ?? 0).toDouble();
    }
    return t;
  }

  // ==================== 提交 ====================

  Future<void> _submit() async {
    if (_whId.isEmpty) {
      _toast('请选择入库仓库');
      return;
    }
    if (_details.isEmpty) {
      _toast('请添加入库明细');
      return;
    }
    setState(() => _submitting = true);
    final res = await WarehouseApi.manualInbound(
      whId: int.parse(_whId),
      keeperName: _keeperCtrl.text.trim(),
      remark: _remarkCtrl.text.trim(),
      details: _details,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (res.isSuccess) {
      // 提示交给列表页展示：本页马上要被 pop 掉，SnackBar 会跟着 Scaffold 一起消失
      context.pop('入库成功，库存已更新');
    } else {
      _toast(res.msg ?? '入库失败');
    }
  }

  // ==================== UI ====================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: Column(
            children: [
              const NavBar(title: '手动入库'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    _card(
                      icon: '🏭',
                      title: '入库仓库',
                      required: true,
                      child: _pickerTile(
                        value: _whName,
                        placeholder: '请选择仓库',
                        onTap: _pickWarehouse,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _card(
                      icon: '📦',
                      title: '物料明细',
                      required: true,
                      trailing: GestureDetector(
                        onTap: () => _openMaterialEditor(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '+',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 4),
                              Text(
                                '添加物料',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      child: _details.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Column(
                                children: [
                                  Text('📦', style: TextStyle(fontSize: 36)),
                                  SizedBox(height: 8),
                                  Text(
                                    '暂无物料，请点击上方添加',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: kTextSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Column(
                              children: List.generate(
                                _details.length,
                                (i) => _buildDetailItem(i, _details[i]),
                              ),
                            ),
                    ),
                    if (_details.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _statsCard(),
                    ],
                    const SizedBox(height: 12),
                    _card(
                      icon: '👷',
                      title: '入库员',
                      required: false,
                      child: _input(_keeperCtrl, '入库员（可选）'),
                    ),
                    const SizedBox(height: 12),
                    _card(
                      icon: '📝',
                      title: '备注',
                      required: false,
                      child: _multiline(_remarkCtrl, '请输入备注信息（可选）'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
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
          child: GestureDetector(
            onTap: _submitting ? null : _submit,
            child: Container(
              height: 50,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF007AFF).withOpacity(0.4),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Text(
                _submitting ? '提交中...' : '提交入库单',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card({
    required String icon,
    required String title,
    required bool required,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 32,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(icon, style: const TextStyle(fontSize: 15)),
              const SizedBox(width: 6),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: kTextPrimary,
                ),
              ),
              if (required) ...[
                const SizedBox(width: 2),
                const Text(
                  '*',
                  style: TextStyle(fontSize: 14, color: kErrorColor),
                ),
              ],
              const Spacer(),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _pickerTile({
    required String value,
    required String placeholder,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.8),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value.isEmpty ? placeholder : value,
                style: TextStyle(
                  fontSize: 14,
                  color: value.isEmpty ? kTextTertiary : kTextPrimary,
                ),
              ),
            ),
            const Text(
              '›',
              style: TextStyle(fontSize: 18, color: Color(0xFFC7C7CC)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _input(
    TextEditingController ctrl,
    String hint, {
    bool numeric = false,
  }) {
    return Container(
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
      child: TextField(
        controller: ctrl,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        // 文本选择工具条强制中文
        contextMenuBuilder: buildZhContextMenu,
        style: const TextStyle(fontSize: 14, color: kTextPrimary),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: kTextTertiary),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.white, width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.white, width: 1),
          ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
        ),
      ),
    );
  }

  Widget _multiline(TextEditingController ctrl, String hint) {
    return Container(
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
      child: TextField(
        controller: ctrl,
        maxLines: 3,
        minLines: 2,
        // 文本选择工具条强制中文
        contextMenuBuilder: buildZhContextMenu,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: kTextTertiary),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.white, width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.white, width: 1),
          ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
        ),
        style: const TextStyle(fontSize: 14, color: kTextPrimary, height: 1.4),
      ),
    );
  }

  Widget _buildDetailItem(int index, Map<String, dynamic> d) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.8),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                  color: Color(0xFF007AFF),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  d['materialName'] ?? '',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => _openMaterialEditor(index),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: kInfoColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '编辑',
                    style: TextStyle(fontSize: 12, color: kInfoColor),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => _removeDetail(index),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: kErrorColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '删除',
                    style: TextStyle(fontSize: 12, color: kErrorColor),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '编号：${d['materialNo'] ?? '-'}    规格：${d['spec'] != null && d['spec'].toString().isNotEmpty ? d['spec'] : '-'}',
            style: const TextStyle(fontSize: 12, color: kTextSecondary),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '数量：${d['quantity']} ${d['unit'] ?? ''}',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
              ),
              const Spacer(),
              if ((d['unitPrice'] as num? ?? 0) > 0)
                Text(
                  '单价：¥${(d['unitPrice'] as num).toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statsCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 32,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                Text(
                  '${_details.length} 种',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '物料数量',
                  style: TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  '¥${_totalAmount().toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF34C759),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '总金额',
                  style: TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
