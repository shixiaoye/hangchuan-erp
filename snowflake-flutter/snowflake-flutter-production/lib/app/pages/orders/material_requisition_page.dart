import 'package:flutter/material.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/production_api.dart';
import '../../../common/components/app_toast.dart';

/// 领料申请（按吨）— 贴合实际场景：生产人员在仓库按吨过磅领料
///
/// 流程：选仓库 → 原料行自动带出「理论需求(原单位: 米/KG) ≈ 理论重量(吨)」，
/// 每行可填本次实际领用吨数（默认=理论吨，可多可少）→ 生成提料单 →
/// 仓库端按单发料确认（扣原料库存）。生产入库已改为按构件勾支数（见「构件入库」页），领料/入库不强制勾稽。
class MaterialRequisitionPage extends StatefulWidget {
  final int orderId;

  const MaterialRequisitionPage({super.key, required this.orderId});

  @override
  State<MaterialRequisitionPage> createState() => _MaterialRequisitionPageState();
}

class _MaterialRequisitionPageState extends State<MaterialRequisitionPage> {
  Map<String, dynamic>? _orderInfo;
  List<Map<String, dynamic>> _materials = [];
  List<Map<String, dynamic>> _warehouses = [];

  /// 每行吨数输入框（key = bomDetailId），换仓库/刷新时不覆盖已填值
  final Map<int, TextEditingController> _tonCtrls = {};

  int _selectedWhId = 0;
  bool _loading = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _initAll();
  }

  @override
  void dispose() {
    for (final c in _tonCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _initAll() async {
    await Future.wait([_loadOrder(), _loadWarehouses()]);
    if (_selectedWhId > 0 && mounted) {
      await _loadMaterials();
    }
  }

  Future<void> _loadOrder() async {
    try {
      final res = await ProductionApi.getOrder(widget.orderId);
      if (mounted && res.isSuccess && res.data != null) {
        setState(() => _orderInfo = res.data);
      }
    } catch (e) {
      debugPrint('领料申请-加载订单失败: $e');
    }
  }

  Future<void> _loadWarehouses() async {
    try {
      final res = await ProductionApi.listWarehouses();
      if (mounted && res.isSuccess && res.data != null) {
        final list = res.data!.map((e) => e as Map<String, dynamic>).toList();
        setState(() {
          _warehouses = list;
          if (list.isNotEmpty) {
            _selectedWhId = (list.first['id'] as num?)?.toInt() ?? 0;
          }
        });
      }
    } catch (e) {
      debugPrint('领料申请-加载仓库失败: $e');
    }
  }

  /// 原料清单：换仓库后仅刷新库存展示，已填吨数保留
  Future<void> _loadMaterials() async {
    if (_loading || _selectedWhId <= 0) return;
    setState(() => _loading = true);
    try {
      final res = await ProductionApi.orderMaterials(
        widget.orderId,
        warehouseId: _selectedWhId,
      );
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _materials = res.data!.map((e) => e as Map<String, dynamic>).toList();
          // 首次出现该行时创建默认吨数（=理论总重 KG/1000），已填过的不覆盖
          for (final row in _materials) {
            final id = (row['bomDetailId'] as num?)?.toInt() ?? 0;
            if (id <= 0 || _tonCtrls.containsKey(id)) continue;
            final defaultTons = _defaultTons(row);
            final ctrl = TextEditingController(
              text: defaultTons > 0 ? _fmtNum(defaultTons) : '',
            );
            _tonCtrls[id] = ctrl;
          }
        });
      } else if (mounted && res.code == 401) {
        _toast('登录已过期，请重新登录');
      }
    } catch (e) {
      debugPrint('领料申请-加载原料失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ========== 换算辅助 ==========

  /// 该行 1 个原单位对应多少 KG（total_weight ÷ required_quantity 推导）
  double _kgPerUnit(Map<String, dynamic> row) {
    final req = (row['requiredQuantity'] as num?)?.toDouble() ?? 0;
    final totalKg = (row['totalWeight'] as num?)?.toDouble() ?? 0;
    if (req > 0 && totalKg > 0) return totalKg / req;
    final unit = row['unit']?.toString() ?? '';
    if (unit == 'KG' || unit == 'kg' || unit == '千克') return 1;
    if (unit == '吨' || unit == 'T' || unit == 't') return 1000;
    return 0;
  }

  /// 默认领用吨数 = 理论总重 KG ÷ 1000；无法计算返回 0（该行按理论量整领、不可改）
  double _defaultTons(Map<String, dynamic> row) {
    final totalKg = (row['totalWeight'] as num?)?.toDouble() ?? 0;
    if (totalKg > 0) return totalKg / 1000;
    final req = (row['requiredQuantity'] as num?)?.toDouble() ?? 0;
    final kgPerUnit = _kgPerUnit(row);
    if (kgPerUnit > 0) return req * kgPerUnit / 1000;
    return 0;
  }

  /// 是否允许按吨编辑（后端同样条件：能推出 kgPerUnit 才可折算）
  bool _editable(Map<String, dynamic> row) {
    final req = (row['requiredQuantity'] as num?)?.toDouble() ?? 0;
    final totalKg = (row['totalWeight'] as num?)?.toDouble() ?? 0;
    return (req > 0 && totalKg > 0) || _kgPerUnit(row) > 0;
  }

  String _fmtNum(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  // ========== 提交 ==========

  Future<void> _submit() async {
    if (_submitting || _selectedWhId <= 0) return;
    if (_materials.isEmpty) {
      _toast('原料清单为空，无法提料');
      return;
    }
    // 逐行校验输入并组装
    final bomDetailIds = <int>[];
    final items = <Map<String, dynamic>>[];
    for (final row in _materials) {
      final id = (row['bomDetailId'] as num?)?.toInt() ?? 0;
      if (id <= 0) continue;
      final editable = _editable(row);
      final text = _tonCtrls[id]?.text.trim() ?? '';
      if (editable) {
        if (text.isEmpty) continue; // 未填 = 本次不领
        final tons = double.tryParse(text);
        if (tons == null || tons <= 0) {
          _toast('「${row['materialCode'] ?? '原料'}」吨数格式不正确');
          return;
        }
        bomDetailIds.add(id);
        items.add({'bomDetailId': id, 'tons': tons});
      } else {
        // 单重不可换算的行：按 BOM 理论需求量整领
        final req = (row['requiredQuantity'] as num?)?.toDouble() ?? 0;
        if (req > 0) bomDetailIds.add(id);
      }
    }
    if (bomDetailIds.isEmpty) {
      _toast('请至少填写一行领用吨数');
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await ProductionApi.generateRequisition(
        orderId: widget.orderId,
        warehouseId: _selectedWhId,
        bomDetailIds: bomDetailIds,
        items: items,
      );
      if (!mounted) return;
      if (res.isSuccess && res.data != null) {
        await _showResultDialog(res.data!);
        if (mounted) Navigator.pop(context);
      } else {
        _toast(res.msg ?? '生成提料单失败');
      }
    } catch (e) {
      debugPrint('领料申请-生成提料单失败: $e');
      if (mounted) _toast('生成提料单失败');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showResultDialog(Map<String, dynamic> data) async {
    final shortage = (data['shortageCount'] as num?)?.toInt() ?? 0;
    final transferable = (data['transferableCount'] as num?)?.toInt() ?? 0;
    final prId = (data['purchaseRequestId'] as num?)?.toInt() ?? 0;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Text('✅ ', style: TextStyle(fontSize: 18)),
            const Text('提料单已生成', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _resultRow('提料单号', data['requisitionNo']?.toString() ?? '-'),
            _resultRow('物料项数', '${data['totalItems'] ?? 0} 项'),
            _resultRow('库存不足', '$shortage 项', shortage > 0 ? kErrorColor : kSuccessColor),
            if (transferable > 0) _resultRow('可调拨', '$transferable 项（其他仓库有货）', kInfoColor),
            if (prId > 0) _resultRow('采购申请', '已自动生成草稿 #$prId', kInfoColor),
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kPurpleColor),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('完成'),
          ),
        ],
      ),
    );
  }

  Widget _resultRow(String label, String value, [Color? color]) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 76, child: Text(label, style: const TextStyle(fontSize: 13, color: kTextSecondary))),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color ?? kTextPrimary),
            ),
          ),
        ],
      ),
    );
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg, duration: const Duration(seconds: 2));
  }

  // ========== UI ==========

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            const NavBar(title: '领料申请'),
            if (_orderInfo != null) _buildOrderBar(),
            _buildWarehouseArea(),
            Expanded(child: _buildMaterialList()),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderBar() {
    final order = _orderInfo!;
    final status = '${order['status']}';
    final color = status == '4' ? kPurpleColor : kSuccessColor;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: _glassDecoration(),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  order['orderNo']?.toString() ?? '',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kTextPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  order['productName']?.toString() ?? '-',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              status == '4' ? '生产中' : '已审核',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWarehouseArea() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('领料仓库（按仓库实际发料确认）', style: TextStyle(fontSize: 13, color: kTextSecondary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final wh in _warehouses) _warehouseChip(wh),
            ],
          ),
        ],
      ),
    );
  }

  Widget _warehouseChip(Map<String, dynamic> wh) {
    final id = (wh['id'] as num?)?.toInt() ?? 0;
    final name = wh['whName']?.toString() ?? wh['warehouseName']?.toString() ?? '仓库$id';
    final isActive = id == _selectedWhId;
    return GestureDetector(
      onTap: () {
        if (isActive || id <= 0) return;
        setState(() => _selectedWhId = id);
        _loadMaterials();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? kPurpleColor : kBackgroundColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isActive ? kPurpleColor : const Color(0x14000000), width: 0.5),
        ),
        child: Text(
          name,
          style: TextStyle(
            fontSize: 13,
            color: isActive ? Colors.white : kTextPrimary,
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  Widget _buildMaterialList() {
    if (_loading && _materials.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_materials.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Column(
          children: const [
            Text('🧾', style: TextStyle(fontSize: 48)),
            SizedBox(height: 12),
            Text('暂无原料清单（请先在 PC 端导入 BOM）', style: TextStyle(fontSize: 14, color: kTextSecondary)),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadMaterials,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        itemCount: _materials.length,
        itemBuilder: (context, index) => _buildMaterialCard(_materials[index]),
      ),
    );
  }

  Widget _buildMaterialCard(Map<String, dynamic> row) {
    final id = (row['bomDetailId'] as num?)?.toInt() ?? 0;
    final unit = row['unit']?.toString() ?? '';
    final req = (row['requiredQuantity'] as num?)?.toDouble() ?? 0;
    final totalKg = (row['totalWeight'] as num?)?.toDouble() ?? 0;
    final stock = (row['currentStock'] as num?)?.toDouble() ?? 0;
    final kgPerUnit = _kgPerUnit(row);
    final editable = _editable(row);
    final hasStock = (row['currentStock'] as num?) != null;
    final stockSufficient = hasStock && stock >= req && req > 0;
    final ctrl = _tonCtrls[id];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row['productName']?.toString().isNotEmpty == true
                      ? row['productName'].toString()
                      : (row['materialCode']?.toString() ?? '原料-$id'),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kTextPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              _stockChip(stock, hasStock, stockSufficient),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${row['materialCode'] ?? ''}${row['specification']?.toString().isNotEmpty == true ? ' ｜ ${row['specification']}' : ''}',
            style: const TextStyle(fontSize: 11, color: kTextSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            '理论需求: ${_fmtNum(req)} $unit ≈ ${_fmtNum(totalKg / 1000)} 吨',
            style: const TextStyle(fontSize: 12, color: kTextSecondary),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('本次领用', style: TextStyle(fontSize: 13, color: kTextPrimary)),
              const SizedBox(width: 10),
              Expanded(
                child: editable
                    ? TextField(
                        controller: ctrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: '0.0',
                          suffixText: '吨',
                          isDense: true,
                          filled: true,
                          fillColor: kBackgroundColor,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: kBackgroundColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          kgPerUnit > 0 ? '按理论量整领（缺单重换算）' : '无法按吨换算',
                          style: const TextStyle(fontSize: 12, color: kTextTertiary),
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stockChip(double stock, bool hasStock, bool sufficient) {
    final (String label, Color color) = !hasStock
        ? ('无库存台账', kTextTertiary)
        : sufficient
            ? ('库存 ${_fmtNum(stock)}', kSuccessColor)
            : ('库存不足', kErrorColor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: color),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        border: Border(top: BorderSide(color: Colors.black.withOpacity(0.04))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kPurpleColor,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            onPressed: _submitting ? null : _submit,
            child: Text(
              _submitting ? '生成中...' : '生成提料单',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _glassDecoration() {
    return BoxDecoration(
      color: Colors.white.withOpacity(0.6),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
      boxShadow: [
        BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
      ],
    );
  }
}
