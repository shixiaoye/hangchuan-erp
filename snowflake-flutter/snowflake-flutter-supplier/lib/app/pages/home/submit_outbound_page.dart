import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/components/plate_input_sheet.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../api/supplier_api.dart';
import 'temp_material.dart';

/// 提交送货单页（对齐小程序 pkgSupplierPortal/submit-outbound）
class SubmitOutboundPage extends StatefulWidget {
  final String? purchaseOrderId;
  final String? purchaseOrderNo;

  const SubmitOutboundPage({
    super.key,
    this.purchaseOrderId,
    this.purchaseOrderNo,
  });

  @override
  State<SubmitOutboundPage> createState() => _SubmitOutboundPageState();
}

class _SubmitOutboundPageState extends State<SubmitOutboundPage> {
  // 送货单信息
  final _licensePlateCtrl = TextEditingController();
  final _driverNameCtrl = TextEditingController();
  final _driverPhoneCtrl = TextEditingController();
  final _remarkCtrl = TextEditingController();
  String _deliveryDate = '';

  /// 车牌默认走自绘键盘；非国标车牌（军牌/使领牌等）可切回系统键盘
  bool _plateManualMode = false;

  // 关联采购订单
  String? _purchaseOrderId;
  String _purchaseOrderNo = '';
  bool _fromPurchaseOrder = false;

  // 常用司机（上次送货信息，一键填入）
  Map<String, String> _lastDriver = {};
  bool _hasLastDriver = false;

  // 物料明细
  final List<TempMaterial> _materials = [];

  // 可捎带补发的差异单（下次发货一并带出，避免单独补发）
  List<Map<String, dynamic>> _carryList = [];
  final Set<int> _carriedSubmitIds = {};
  bool _loadingCarry = false;

  // 提交状态
  bool _submitting = false;
  bool _loadingOrder = false;

  @override
  void initState() {
    super.initState();
    _initDate();
    _loadLastDriver();
    _purchaseOrderId = widget.purchaseOrderId;
    _purchaseOrderNo = widget.purchaseOrderNo ?? '';
    _fromPurchaseOrder = widget.purchaseOrderId != null;
    if (_fromPurchaseOrder) {
      _loadPurchaseOrderDetail(int.parse(widget.purchaseOrderId!));
    }
    _loadAvailableCarry();
  }

  @override
  void dispose() {
    _licensePlateCtrl.dispose();
    _driverNameCtrl.dispose();
    _driverPhoneCtrl.dispose();
    _remarkCtrl.dispose();
    super.dispose();
  }

  void _initDate() {
    final now = DateTime.now();
    _deliveryDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  // ==================== 常用司机（零输入：一键填入上次送货信息） ====================

  void _loadLastDriver() {
    final json = Storage.getString('last_driver_info');
    if (json == null || json.isEmpty) return;
    try {
      final map = jsonDecode(json) as Map<String, dynamic>;
      _lastDriver = {
        'licensePlate': map['licensePlate']?.toString() ?? '',
        'driverName': map['driverName']?.toString() ?? '',
        'driverPhone': map['driverPhone']?.toString() ?? '',
      };
      _hasLastDriver =
          _lastDriver['driverName']!.isNotEmpty ||
              _lastDriver['licensePlate']!.isNotEmpty;
    } catch (_) {
      _hasLastDriver = false;
    }
  }

  void _fillLastDriver() {
    if (!_hasLastDriver) return;
    setState(() {
      _licensePlateCtrl.text = _lastDriver['licensePlate'] ?? '';
      _driverNameCtrl.text = _lastDriver['driverName'] ?? '';
      _driverPhoneCtrl.text = _lastDriver['driverPhone'] ?? '';
    });
    _showToast('已填入上次送货信息', type: AppToastType.success);
  }

  /// 提交成功后记住本次司机信息，下次送货一键填入
  void _saveDriver() {
    final plate = _licensePlateCtrl.text.trim();
    final name = _driverNameCtrl.text.trim();
    final phone = _driverPhoneCtrl.text.trim();
    if (plate.isEmpty && name.isEmpty && phone.isEmpty) return;
    Storage.setString(
      'last_driver_info',
      jsonEncode({
        'licensePlate': plate,
        'driverName': name,
        'driverPhone': phone,
      }),
    );
  }

  /// 加载可捎带补发的差异单（未处理差异，可随本次发货一并带出）
  Future<void> _loadAvailableCarry() async {
    setState(() => _loadingCarry = true);
    final res = await SupplierApi.getAvailableDiscrepancies();
    if (!mounted) return;
    setState(() {
      _carryList = res.data?.whereType<Map<String, dynamic>>().toList() ?? [];
      _loadingCarry = false;
    });
  }

  /// 勾选/取消勾选差异单：勾选后差异明细追加到物料列表（捎带补发）
  void _toggleCarry(Map<String, dynamic> sub) {
    final submitId = (sub['id'] as num?)?.toInt() ?? 0;
    if (submitId <= 0) return;
    if (_carriedSubmitIds.contains(submitId)) {
      // 取消：移除该单追加的捎带行
      setState(() {
        _materials.removeWhere((m) =>
            m.parentDetailId > 0 &&
            _detailSubmitIdOf(m.parentDetailId) == submitId);
        _carriedSubmitIds.remove(submitId);
      });
      return;
    }
    final details = (sub['details'] as List?) ?? [];
    if (details.isEmpty) {
      _showToast('该差异单无待补物料');
      return;
    }
    final rows = details.whereType<Map<String, dynamic>>().map((d) {
      final qty = ((d['discrepancyQuantity'] as num?) ?? 0) > 0
          ? (d['discrepancyQuantity'] as num)
          : 0;
      final price = (d['unitPrice'] as num?)?.toDouble() ?? 0;
      return TempMaterial()
        ..materialId = (d['materialId'] as num?)?.toString()
        ..materialCode = (d['materialCode'] as String?) ?? ''
        ..name = (d['materialName'] as String?) ?? ''
        ..spec = (d['specification'] as String?) ?? ''
        ..length = (d['length'] as String?) ?? ''
        ..material = (d['materialType'] as String?) ?? ''
        ..quantity = qty.toString()
        ..unit = (d['unit'] as String?) ?? ''
        ..unitPrice = price.toString()
        ..amount = (qty * price).toStringAsFixed(2)
        ..categoryId = (d['categoryId'] as num?)?.toString()
        ..categoryName = (d['categoryName'] as String?) ?? ''
        ..remark = '捎带补发：原送货单[${sub['submitNo']}]差异物料'
        ..parentDetailId = (d['id'] as num?)?.toInt() ?? 0;
    }).where((m) => m.parentDetailId > 0).toList();
    if (rows.isEmpty) {
      _showToast('该差异单无待补物料');
      return;
    }
    setState(() {
      _materials.addAll(rows);
      _carriedSubmitIds.add(submitId);
    });
    _showToast('已捎带 ${rows.length} 条差异物料', type: AppToastType.success);
  }

  /// 物料行的来源差异单ID（_detailSubmitIds 反向查找）
  int _detailSubmitIdOf(int parentDetailId) {
    for (final sub in _carryList) {
      final details = (sub['details'] as List?) ?? [];
      for (final d in details.whereType<Map<String, dynamic>>()) {
        if ((d['id'] as num?)?.toInt() == parentDetailId) {
          return (sub['id'] as num?)?.toInt() ?? 0;
        }
      }
    }
    return 0;
  }


  /// 加载采购订单明细并预填物料
  Future<void> _loadPurchaseOrderDetail(int orderId) async {
    setState(() => _loadingOrder = true);
    final res = await SupplierApi.getMyPurchaseOrderDetail(orderId);
    if (!mounted) return;
    final order = res.data;
    if (order != null) {
      final detailList = (order['detailList'] as List?) ?? [];
      final materials = detailList
          .whereType<Map<String, dynamic>>()
          .map((d) {
            // 待发数量：pendingQuantity 为 0 表示已发完（不发货），建单时已初始化为订单数量，无需回退
            final pending = (d['pendingQuantity'] as num?) ?? 0;
            final qty = pending > 0 ? pending.toString() : '';
            final price = (d['unitPrice'] as num?)?.toString() ?? '';
            final q = double.tryParse(qty) ?? 0;
            final p = double.tryParse(price) ?? 0;
            return TempMaterial()
              ..materialId = (d['materialId'] as num?)?.toString()
              ..materialCode = (d['materialCode'] as String?) ?? ''
              ..name = (d['materialName'] as String?) ?? ''
              ..spec = (d['specification'] as String?) ?? ''
              ..length = (d['materialLength'] as String?) ?? ''
              ..material = (d['materialType'] as String?) ?? ''
              ..quantity = qty
              ..unit = (d['unit'] as String?) ?? ''
              ..unitPrice = price
              ..amount = (q * p).toStringAsFixed(2)
              ..categoryId = (d['categoryId'] as num?)?.toString()
              ..categoryName = (d['categoryName'] as String?) ?? '';
          })
          // 仅预填待发数量 > 0 的物料（已全部到货的明细不预填）
          .where((m) => (double.tryParse(m.quantity) ?? 0) > 0)
          .toList();
      setState(() {
        _materials
          ..clear()
          ..addAll(materials);
        _purchaseOrderNo = (order['orderNo'] as String?) ??
            _purchaseOrderNo;
        _loadingOrder = false;
      });
      if (materials.isNotEmpty) {
        _showToast('已预填 ${materials.length} 条物料',
            type: AppToastType.success);
      } else if (detailList.isNotEmpty) {
        // 关联了订单但全部明细已发完（pendingQuantity 全为 0）
        _showToast('该订单所有物料均已发货，无可发物料',
            type: AppToastType.info);
      }
    } else {
      setState(() => _loadingOrder = false);
      _showToast('加载订单失败', type: AppToastType.error);
    }
  }

  String _getTotalAmount() {
    double total = 0;
    for (final m in _materials) {
      total += double.tryParse(m.amount) ?? 0;
    }
    return total.toStringAsFixed(2);
  }

  // ==================== 物料编辑 ====================

  /// 新增物料：编辑页保存后才落列表，取消不留空行
  Future<void> _addMaterial() async {
    final edited = await context.push<TempMaterial>(
      '/material-edit',
      extra: {'isAdd': true, 'initial': TempMaterial()},
    );
    if (edited == null || !mounted) return;
    setState(() => _materials.add(edited));
  }

  /// 编辑物料：编辑页持行副本，取消不影响原行，保存才替换
  Future<void> _editMaterial(int index) async {
    if (index < 0 || index >= _materials.length) return;
    final edited = await context.push<TempMaterial>(
      '/material-edit',
      extra: {'isAdd': false, 'initial': _materials[index]},
    );
    if (edited == null || !mounted) return;
    // 编辑期间列表可能因删除、捎带而变化，下标越界则丢弃本次编辑
    if (index >= _materials.length) return;
    setState(() => _materials[index] = edited);
  }

  void _deleteMaterial(int index) {
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除'),
        content: const Text('确定要删除该物料吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除',
                style: TextStyle(color: kErrorColor)),
          ),
        ],
      ),
    ).then((ok) {
      if (ok == true && mounted) {
        setState(() => _materials.removeAt(index));
      }
    });
  }

  // ==================== 提交 ====================

  Future<void> _submitForm() async {
    if (_materials.isEmpty) {
      _showToast('请添加至少一个物料');
      return;
    }

    // 校验物料名称
    final invalidNames = <int>[];
    for (var i = 0; i < _materials.length; i++) {
      if (_materials[i].name.trim().isEmpty) {
        invalidNames.add(i + 1);
      }
    }
    if (invalidNames.isNotEmpty) {
      _showDialog(
        title: '物料信息不完整',
        content: '第 ${invalidNames.join('、')} 个物料缺少名称，请点击编辑进行修改',
      );
      return;
    }

    // 校验发货数量（捎带补发行数量来自差异单，跳过）
    final qtyInvalid = <int>[];
    for (var i = 0; i < _materials.length; i++) {
      final m = _materials[i];
      if (m.parentDetailId > 0) continue;
      final qty = double.tryParse(m.quantity);
      if (m.quantity.isEmpty || qty == null || qty <= 0) {
        qtyInvalid.add(i + 1);
      }
    }
    if (qtyInvalid.isNotEmpty) {
      _showDialog(
        title: '物料信息不完整',
        content: '第 ${qtyInvalid.join('、')} 个物料缺少发货数量或数量无效，请点击编辑进行修改',
      );
      return;
    }

    // 校验单价与金额（捎带补发行不校验：补发物料不重复计价）
    final priceInvalid = <int>[];
    final amountInvalid = <int>[];
    for (var i = 0; i < _materials.length; i++) {
      final m = _materials[i];
      if (m.parentDetailId > 0) continue;
      final price = double.tryParse(m.unitPrice);
      final amount = double.tryParse(m.amount);
      if (m.unitPrice.isEmpty || price == null || price <= 0) {
        priceInvalid.add(i + 1);
      }
      if (m.amount.isEmpty || amount == null || amount <= 0) {
        amountInvalid.add(i + 1);
      }
    }
    if (priceInvalid.isNotEmpty) {
      _showDialog(
        title: '物料信息不完整',
        content: '第 ${priceInvalid.join('、')} 个物料缺少单价或单价无效，请点击编辑进行修改',
      );
      return;
    }
    if (amountInvalid.isNotEmpty) {
      _showDialog(
        title: '物料信息不完整',
        content: '第 ${amountInvalid.join('、')} 个物料缺少金额或金额无效，请点击编辑进行修改',
      );
      return;
    }

    // 确认提交
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('提交确认'),
        content: Text('确定要提交 ${_materials.length} 条物料数据吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _doSubmit();
  }

  Future<void> _doSubmit() async {
    // 兜底：提交前按 数量×单价 强制重算金额，防止编辑链路漏算导致金额为 0
    for (final m in _materials) {
      final qty = double.tryParse(m.quantity) ?? 0;
      final price = double.tryParse(m.unitPrice) ?? 0;
      m.amount = (qty * price).toStringAsFixed(2);
    }
    setState(() => _submitting = true);

    final submitData = {
      // purchaseOrderId 为 String?，需转为数字，否则后端 int64 绑定失败
      'purchaseOrderId': int.tryParse(_purchaseOrderId ?? '') ?? 0,
      'purchaseOrderNo': _purchaseOrderNo,
      // 送货单号系统自动生成（后端生成），前端不再填写
      'deliveryNoteNo': '',
      'deliveryDate': _deliveryDate,
      'licensePlate': _licensePlateCtrl.text.trim(),
      'driverName': _driverNameCtrl.text.trim(),
      'driverPhone': _driverPhoneCtrl.text.trim(),
      'totalAmount': double.tryParse(_getTotalAmount()) ?? 0,
      'remark': _remarkCtrl.text.trim(),
      'materials': _materials.map((m) {
        // materialId/categoryId 为 String?，需转为数字，否则后端 int64 绑定失败
        return {
          'materialId':
              m.materialId != null ? int.tryParse(m.materialId!) : null,
          'materialCode': m.materialCode,
          'name': m.name,
          'spec': m.spec,
          'length': m.length,
          'material': m.material,
          'quantity': double.tryParse(m.quantity) ?? 0,
          'unit': m.unit,
          'unitPrice': double.tryParse(m.unitPrice) ?? 0,
          'amount': double.tryParse(m.amount) ?? 0,
          'categoryId':
              m.categoryId != null ? int.tryParse(m.categoryId!) : null,
          'categoryName': m.categoryName,
          'remark': m.remark,
          // 捎带补发：来源原差异单明细ID（0=正常行），后端据此标记原差异单待补发
          'parentDetailId': m.parentDetailId,
        };
      }).toList(),
    };

    try {
      final res = await SupplierApi.submitOutbound(submitData);
      if (!mounted) return;
      if (res.isSuccess) {
        _saveDriver(); // 记住司机信息，下次一键填入
        _showToast('提交成功', type: AppToastType.success);
        Future.delayed(const Duration(milliseconds: 600), () {
          // 带返回值返回：上一页据此刷新数据
          if (mounted) context.pop(true);
        });
      } else {
        _showToast(res.msg ?? '提交失败', type: AppToastType.error);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showToast(String msg, {AppToastType type = AppToastType.info}) {
    if (!mounted) return;
    AppToast.show(context, msg, type: type);
  }

  void _showDialog({required String title, required String content}) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('我知道了'),
          ),
        ],
      ),
    );
  }

  // ==================== 构建 ====================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: Stack(
        children: [
          Column(
            children: [
              const NavBar(title: '提交送货单'),
              Expanded(
                child: Stack(
                  children: [
                    SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 关联采购订单提示
                          if (_fromPurchaseOrder) _buildPurchaseOrderBar(),
                          const SizedBox(height: 14),
                          // 常用司机一键填入
                          if (_hasLastDriver)
                            GestureDetector(
                              onTap: _fillLastDriver,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEAF6FF),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: const Color(0x33007AFF)),
                                ),
                                child: Row(
                                  children: [
                                    const Text('🚗',
                                        style: TextStyle(fontSize: 15)),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '上次司机: ${_lastDriver['driverName']} '
                                        '${_lastDriver['licensePlate']}',
                                        style: const TextStyle(
                                            fontSize: 13,
                                            color: kTextPrimary),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const Text('一键填入 ›',
                                        style: TextStyle(
                                            fontSize: 13,
                                            color: kInfoColor,
                                            fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              ),
                            ),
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
                                hint: '点击唤起车牌键盘',
                                readOnly: !_plateManualMode,
                                onTap: _plateManualMode ? null : _openPlateInput,
                                suffixIcon: _plateManualMode
                                    ? null
                                    : Icons.keyboard_alt_outlined),
                            _buildInputField('司机姓名', _driverNameCtrl,
                                hint: '请输入司机姓名'),
                            _buildInputField('司机电话', _driverPhoneCtrl,
                                hint: '请输入司机电话',
                                keyboardType: TextInputType.phone),
                          ]),
                          const SizedBox(height: 14),
                          // 上次差异捎带补发（避免单独补发一车，供应商可随本次发货带出）
                          if (_carryList.isNotEmpty) ...[
                            _buildSectionHeader('🔄 上次差异捎带补发', required: false),
                            const SizedBox(height: 10),
                            ..._carryList.map((sub) =>
                                _buildCarryCard(sub)),
                            const SizedBox(height: 14),
                          ],
                          // 物料明细
                          _buildSectionHeader(
                              '📦 物料明细（${_materials.length}）',
                              required: true),
                          const SizedBox(height: 10),
                          if (_materials.isEmpty)
                            _buildEmptyMaterials()
                          else
                            ..._materials.asMap().entries.map((entry) =>
                                _buildMaterialCard(entry.key, entry.value)),
                          const SizedBox(height: 10),
                          GestureDetector(
                            onTap: _addMaterial,
                            child: Container(
                              height: 46,
                              decoration: BoxDecoration(
                                color: const Color(0x1A007AFF),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: kInfoColor.withOpacity(0.4)),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add,
                                      size: 20, color: kInfoColor),
                                  SizedBox(width: 6),
                                  Text('添加物料',
                                      style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: kInfoColor)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _buildSection('📝 备注', [
                            TextField(
                              controller: _remarkCtrl,
                              maxLines: 3,
                              // 文本选择工具条强制中文（复制/粘贴/全选）
                              contextMenuBuilder: buildZhContextMenu,
                              decoration: InputDecoration(
                                hintText: '选填，补充说明',
                                hintStyle: const TextStyle(
                                    fontSize: 14, color: kTextTertiary),
                                filled: true,
                                fillColor: Colors.white,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                      color: Colors.white, width: 1),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                      color: Colors.white, width: 1),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                      color: Colors.white, width: 1),
                                ),
                              ),
                            ),
                          ]),
                        ],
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
                                            fontSize: 12,
                                            color: kTextSecondary)),
                                    Text(
                                      '¥${_getTotalAmount()}',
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
                                  onPressed:
                                      _submitting ? null : _submitForm,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: kInfoColor,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    disabledBackgroundColor:
                                        kInfoColor.withOpacity(0.5),
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: Text(
                                    _submitting ? '提交中...' : '提交送货单',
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
              ),
            ],
          ),
          // 订单加载
          if (_loadingOrder)
            const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }

  Widget _buildPurchaseOrderBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF6FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x33007AFF)),
      ),
      child: Row(
        children: [
          const Text('📋', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _purchaseOrderNo.isEmpty
                  ? '已关联采购订单'
                  : '采购订单: $_purchaseOrderNo',
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: kTextPrimary),
              overflow: TextOverflow.ellipsis,
            ),
          ),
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
            color: kInfoColor,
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
    bool readOnly = false,
    VoidCallback? onTap,
    IconData? suffixIcon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 14, color: kTextSecondary)),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: keyboardType,
              // 自绘键盘接管时只展示不回焦，避开系统输入法
              readOnly: readOnly,
              showCursor: readOnly ? false : null,
              onTap: onTap,
              // 文本选择工具条强制中文（复制/粘贴/全选）
              contextMenuBuilder: buildZhContextMenu,
              style: const TextStyle(fontSize: 14, color: kTextPrimary),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(
                    fontSize: 14, color: kTextTertiary),
                suffixIcon: suffixIcon == null
                    ? null
                    : Icon(suffixIcon, size: 18, color: kTextTertiary),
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
                  borderSide: const BorderSide(color: kInfoColor),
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
            width: 80,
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

  /// 车牌号：弹自绘键盘；选「改用系统键盘」则后续直接走系统输入法
  Future<void> _openPlateInput() async {
    final result = await PlateInputSheet.show(
      context,
      initial: _licensePlateCtrl.text.trim(),
    );
    if (!mounted) return;
    if (result.useSystemKeyboard) {
      setState(() => _plateManualMode = true);
      return;
    }
    final plate = result.plate;
    if (plate != null) {
      setState(() => _licensePlateCtrl.text = plate);
    }
  }

  Widget _buildEmptyMaterials() {
    // 空态占满剩余区域并居中展示（避免挤在列表头部）
    final height = MediaQuery.of(context).size.height * 0.55;
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white, width: 1),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('📦', style: TextStyle(fontSize: 34)),
          SizedBox(height: 10),
          Text('暂无物料，请添加或使用采购订单预填',
              style: TextStyle(fontSize: 13, color: kTextSecondary)),
        ],
      ),
    );
  }

  /// 捎带补发卡片：勾选后差异明细追加到物料列表（随本次发货带出）
  Widget _buildCarryCard(Map<String, dynamic> sub) {
    final submitId = (sub['id'] as num?)?.toInt() ?? 0;
    final checked = _carriedSubmitIds.contains(submitId);
    final details = (sub['details'] as List?) ?? [];
    final diffCount = details.length;
    final summary = details
        .whereType<Map<String, dynamic>>()
        .map((d) {
          final qty = ((d['discrepancyQuantity'] as num?) ?? 0) > 0
              ? (d['discrepancyQuantity'] as num)
              : 0;
          return '${d['materialName']}×$qty';
        })
        .join('、');
    return GestureDetector(
      onTap: () => _toggleCarry(sub),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: checked ? kWarningColor.withOpacity(0.08) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: checked ? kWarningColor : kWarningColor.withOpacity(0.3),
              width: 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              checked ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 20,
              color: checked ? kWarningColor : kTextTertiary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${sub['submitNo']}（$diffCount 项差异待补）',
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: kTextPrimary),
                  ),
                  if (summary.isNotEmpty) ...[...[
                    const SizedBox(height: 4),
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, color: kTextSecondary),
                    ),
                  ]],
                  const SizedBox(height: 4),
                  Text(
                    checked ? '✓ 已加入本次发货，点击取消' : '点击勾选，随本次发货一并补发',
                    style: TextStyle(
                        fontSize: 11,
                        color: checked ? kWarningColor : kTextTertiary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMaterialCard(int index, TempMaterial m) {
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
                  color: kInfoColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: kInfoColor),
                ),
              ),
              if (m.parentDetailId > 0) ...[...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: kWarningColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '补发',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: kWarningColor),
                  ),
                ),
              ]],
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  m.name.isEmpty ? '未命名物料' : m.name,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: kTextPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              GestureDetector(
                onTap: () => _editMaterial(index),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.edit_outlined,
                      size: 17, color: kInfoColor),
                ),
              ),
              GestureDetector(
                onTap: () => _deleteMaterial(index),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.delete_outline,
                      size: 17, color: kErrorColor),
                ),
              ),
            ],
          ),
          if (m.spec.isNotEmpty || m.material.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              [m.spec, m.material, m.length].where((e) => e.isNotEmpty).join(' / '),
              style: const TextStyle(fontSize: 12, color: kTextSecondary),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '数量: ${m.quantity} ${m.unit}',
                  style: const TextStyle(
                      fontSize: 13, color: kTextPrimary),
                ),
              ),
              Text(
                '单价: ¥${m.unitPrice.isEmpty ? '0.00' : m.unitPrice}',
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
                '金额: ¥${m.amount.isEmpty ? '0.00' : m.amount}',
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
