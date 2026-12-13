import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/shipping_api.dart';
import '../../providers/tab_provider.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/components/plate_input_sheet.dart';

/// 新建发货 — 选订单 → 构件单击累加 → 车辆信息 → 提交
class ShippingCreatePage extends StatefulWidget {
  const ShippingCreatePage({super.key});

  @override
  State<ShippingCreatePage> createState() => _ShippingCreatePageState();
}

/// 选中的发货构件
class _SelectedComp {
  final int bomDetailId;
  final String componentCode;
  final String productName;
  final String spec;
  final String unit;
  final double unitWeight;
  final double availableQty;
  double qty;

  _SelectedComp({
    required this.bomDetailId,
    required this.componentCode,
    required this.productName,
    required this.spec,
    required this.unit,
    required this.unitWeight,
    required this.availableQty,
    required this.qty,
  });

  double get weightTon => unitWeight * qty / 1000;
}

class _ShippingCreatePageState extends State<ShippingCreatePage> {
  Map<String, dynamic>? _order;

  // 构件清单
  bool _compsLoading = false;
  final List<Map<String, dynamic>> _comps = [];
  final Map<int, _SelectedComp> _selected = {};

  // 车辆 & 提交
  final _licenseController = TextEditingController();
  final _driverNameController = TextEditingController();
  final _driverPhoneController = TextEditingController();
  final _remarkController = TextEditingController();
  DateTime? _deliveryDate;

  bool _submitting = false;
  String? _submitError;

  // 页内分页：0=构件装车 1=车辆与备注（避免构件多时滚动很久）
  int _tab = 0;
  bool _selectedExpanded = false;
  bool _licenseEmpty = true;
  bool _plateManualMode = false;
  bool _orderExpanded = false;

  // 构件搜索
  final _compSearchController = TextEditingController();
  String _compKeyword = '';

  @override
  void initState() {
    super.initState();
    // 车牌号从空变为非空时刷新页签上的必填红点
    _licenseController.addListener(_onLicenseChanged);
    // 进入新建页即从选企业开始（避免用户面对空白选单）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _order == null) {
        _pickOrder();
      }
    });
  }

  void _onLicenseChanged() {
    final empty = _licenseController.text.trim().isEmpty;
    if (empty != _licenseEmpty && mounted) {
      setState(() => _licenseEmpty = empty);
    }
  }

  @override
  void dispose() {
    _licenseController.removeListener(_onLicenseChanged);
    _licenseController.dispose();
    _compSearchController.dispose();
    _driverNameController.dispose();
    _driverPhoneController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  // 打开选单底部弹层（企业 → 项目 → 订单）
  Future<void> _pickOrder() async {
    final res = await ShippingApi.listOrders();
    if (!mounted) return;
    final orders = (res.isSuccess ? res.data ?? [] : <dynamic>[])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ShippingOrderPicker(
        orders: orders,
        onSelected: (order) {
          if (!mounted) return;
          setState(() {
            _order = order;
            _selected.clear();
            _tab = 0;
            _selectedExpanded = false;
            _orderExpanded = false;
            _compSearchController.clear();
            _compKeyword = '';
          });
          _loadComponents(order);
        },
      ),
    );
  }

  Future<void> _loadComponents(Map<String, dynamic> order) async {
    setState(() {
      _compsLoading = true;
      _comps.clear();
    });
    final res = await ShippingApi.components(order['id'] as int);
    if (mounted && res.isSuccess) {
      setState(() {
        _comps.clear();
        _comps.addAll(res.data.orEmpty.map((e) => e as Map<String, dynamic>));
        _compsLoading = false;
      });
    } else {
      setState(() => _compsLoading = false);
    }
  }

  // 单击构件行：累加 1 件
  void _tapComp(Map<String, dynamic> comp) {
    final id = (comp['bomDetailId'] as num).toInt();
    final avail = (comp['availableQty'] as num).toDouble();
    final existing = _selected[id];
    setState(() {
      if (existing != null) {
        if (existing.qty < avail) existing.qty += 1;
      } else {
        if (avail > 0) {
          _selected[id] = _SelectedComp(
            bomDetailId: id,
            componentCode: comp['componentCode']?.toString() ?? '',
            productName: comp['productName']?.toString() ?? '',
            spec: comp['spec']?.toString() ?? '',
            unit: comp['unit']?.toString() ?? '',
            unitWeight: (comp['unitWeight'] as num?)?.toDouble() ?? 0,
            availableQty: avail,
            qty: 1,
          );
        }
      }
    });
  }

  void _addQty(_SelectedComp c) {
    setState(() {
      if (c.qty < c.availableQty) c.qty += 1;
    });
  }

  void _subQty(_SelectedComp c) {
    setState(() {
      if (c.qty > 1) {
        c.qty -= 1;
      } else {
        _selected.remove(c.bomDetailId);
        if (_selected.isEmpty) _selectedExpanded = false;
      }
    });
  }

  void _removeComp(_SelectedComp c) {
    setState(() {
      _selected.remove(c.bomDetailId);
      if (_selected.isEmpty) _selectedExpanded = false;
    });
  }

  /// 构件搜索：编号 / 产品 / 规格
  List<Map<String, dynamic>> get _filteredComps {
    final kw = _compKeyword.toLowerCase();
    if (kw.isEmpty) return _comps;
    return _comps
        .where((c) {
          final code = (c['componentCode'] ?? '').toString().toLowerCase();
          final name = (c['productName'] ?? '').toString().toLowerCase();
          final spec = (c['spec'] ?? '').toString().toLowerCase();
          return code.contains(kw) || name.contains(kw) || spec.contains(kw);
        })
        .toList(growable: false);
  }

  void _clearCompSearch() {
    _compSearchController.clear();
    setState(() => _compKeyword = '');
  }

  /// 手动输入本次装车数量（0 = 取消该构件，超过可发数按可发数截断）
  Future<void> _editQty(Map<String, dynamic> comp) async {
    final id = (comp['bomDetailId'] as num).toInt();
    final avail = (comp['availableQty'] as num).toDouble();
    if (avail <= 0) return;
    final current = (_selected[id]?.qty ?? 0).toDouble();
    final qty = await showDialog<double>(
      context: context,
      builder: (_) => _QtyInputDialog(
        title: comp['componentCode']?.toString() ?? '装车数量',
        available: avail,
        initial: current,
      ),
    );
    if (qty == null || !mounted) return;
    _applyCompQty(comp, qty);
  }

  void _applyCompQty(Map<String, dynamic> comp, double rawQty) {
    final id = (comp['bomDetailId'] as num).toInt();
    final avail = (comp['availableQty'] as num).toDouble();
    final qty = rawQty.floor().clamp(0, avail.floor()).toDouble();
    setState(() {
      if (qty <= 0) {
        _selected.remove(id);
        if (_selected.isEmpty) _selectedExpanded = false;
        return;
      }
      final existing = _selected[id];
      if (existing != null) {
        existing.qty = qty;
      } else {
        _selected[id] = _SelectedComp(
          bomDetailId: id,
          componentCode: comp['componentCode']?.toString() ?? '',
          productName: comp['productName']?.toString() ?? '',
          spec: comp['spec']?.toString() ?? '',
          unit: comp['unit']?.toString() ?? '',
          unitWeight: (comp['unitWeight'] as num?)?.toDouble() ?? 0,
          availableQty: avail,
          qty: qty,
        );
      }
    });
  }

  double get _totalQty => _selected.values.fold(0, (s, c) => s + c.qty);
  double get _totalWeight =>
      _selected.values.fold(0, (s, c) => s + c.weightTon);

  Future<void> _pickDeliveryDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _deliveryDate = picked);
  }

  /// 车牌号：弹自绘键盘；选「改用系统键盘」则后续直接走系统输入法
  Future<void> _openPlateInput() async {
    final result = await PlateInputSheet.show(
      context,
      initial: _licenseController.text.trim(),
    );
    if (!mounted) return;
    if (result.useSystemKeyboard) {
      setState(() => _plateManualMode = true);
      return;
    }
    final plate = result.plate;
    if (plate != null) {
      setState(() => _licenseController.text = plate);
    }
  }

  Future<void> _submit() async {
    if (_order == null) {
      _showSnack('请先选择生产订单');
      _pickOrder();
      return;
    }
    if (_selected.isEmpty) {
      setState(() => _tab = 0);
      _showSnack('请选择发货构件');
      return;
    }
    if (_licenseController.text.trim().isEmpty) {
      setState(() => _tab = 1);
      _showSnack('请填写车牌号');
      return;
    }
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    final detailList = _selected.values
        .map((c) => {'bomDetailId': c.bomDetailId, 'shipQty': c.qty})
        .toList();
    final res = await ShippingApi.create({
      'productionOrderId': _order!['id'],
      'licensePlate': _licenseController.text.trim(),
      'driverName': _driverNameController.text.trim(),
      'driverPhone': _driverPhoneController.text.trim(),
      if (_deliveryDate != null)
        'deliveryDate':
            '${_deliveryDate!.year}-${_deliveryDate!.month.toString().padLeft(2, '0')}-${_deliveryDate!.day.toString().padLeft(2, '0')}',
      if (_remarkController.text.trim().isNotEmpty)
        'remark': _remarkController.text.trim(),
      'detailList': detailList,
    });
    if (!mounted) return;
    setState(() => _submitting = false);
    if (res.isSuccess) {
      final id = (res.data?['id'] as num?)?.toInt();
      _showSnack('创建成功');
      // 通知工作台/发货单 Tab 重新加载，创建后返回即可看到新单与最新统计
      context.read<TabRefreshNotifier>().triggerRefresh();
      if (id != null) {
        // 用 pushReplacement 保留底部 Tab 宿主，返回键才能回到工作台
        context.pushReplacement('/shipping/$id');
      } else {
        context.go('/shipping');
      }
    } else {
      setState(() => _submitError = res.msg ?? '创建失败');
      _showSnack(res.msg ?? '创建失败');
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            SizedBox(height: MediaQuery.of(context).padding.top + 4),
            _buildHeader(),
            if (_order == null)
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: _buildPickOrderCard(),
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Column(
                  children: [
                    _buildOrderInfo(),
                    const SizedBox(height: 10),
                    _buildTabBar(),
                  ],
                ),
              ),
              Expanded(child: _tab == 0 ? _buildCompTab() : _buildVehicleTab()),
            ],
            _buildSubmitBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => context.pop(),
            child: const Icon(
              Icons.arrow_back_ios_new,
              size: 20,
              color: Color(0xFF1C1C1E),
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            '新建发货',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1C1C1E),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPickOrderCard() {
    return GestureDetector(
      onTap: _pickOrder,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _glassDecoration(),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: kPrimaryColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.business_outlined,
                size: 22,
                color: kPrimaryColor,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '选择企业及生产订单',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C1C1E),
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    '先选企业，再选该企业下的生产订单',
                    style: TextStyle(fontSize: 12, color: kTextSecondary),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 20, color: kTextTertiary),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderInfo() {
    final order = _order!;
    final project = order['project_name']?.toString() ?? '-';
    final customer = order['customer_name']?.toString() ?? '-';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order['order_no']?.toString() ?? '',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1C1C1E),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              GestureDetector(
                onTap: _pickOrder,
                child: const Text(
                  '更换订单',
                  style: TextStyle(fontSize: 12.5, color: kPrimaryColor),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => setState(() => _orderExpanded = !_orderExpanded),
                behavior: HitTestBehavior.opaque,
                child: Icon(
                  _orderExpanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 18,
                  color: kTextSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          if (_orderExpanded) ...[
            _infoRow('项目', project),
            _infoRow('产品', order['product_name']?.toString() ?? '-'),
            _infoRow('客户', customer),
            _infoRow('合同', order['contract_no']?.toString() ?? '-'),
          ] else
            GestureDetector(
              onTap: () => setState(() => _orderExpanded = true),
              behavior: HitTestBehavior.opaque,
              child: Text(
                '$project · $customer',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFE6E6EB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(child: _buildTabBtn(0, '构件装车', badge: _selected.length)),
          const SizedBox(width: 3),
          Expanded(child: _buildTabBtn(1, '车辆与备注', warn: _licenseEmpty)),
        ],
      ),
    );
  }

  Widget _buildTabBtn(
    int index,
    String label, {
    int badge = 0,
    bool warn = false,
  }) {
    final active = _tab == index;
    return GestureDetector(
      onTap: () => setState(() => _tab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? const Color(0xFF1C1C1E) : kTextSecondary,
              ),
            ),
            if (badge > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: kPrimaryColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$badge',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            if (warn) ...[
              const SizedBox(width: 5),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: kErrorColor,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCompTab() {
    final list = _filteredComps;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '发货构件',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1C1C1E),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _buildCompSearch()),
              const SizedBox(width: 6),
              Text(
                _compKeyword.isEmpty
                    ? '${_comps.length} 种'
                    : '${list.length}/${_comps.length}',
                style: const TextStyle(fontSize: 11, color: kTextSecondary),
              ),
            ],
          ),
          const SizedBox(height: 3),
          const Text(
            '点击行 +1，点 − 减少，点数量可手填',
            style: TextStyle(fontSize: 11.5, color: kTextSecondary),
          ),
          if (_selected.isNotEmpty) ...[
            const SizedBox(height: 6),
            _buildSelectedSummary(),
          ],
          const SizedBox(height: 6),
          Expanded(
            child: _compsLoading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _comps.isEmpty
                ? const Center(
                    child: Text(
                      '该订单暂无满发构件',
                      style: TextStyle(fontSize: 14, color: kTextSecondary),
                    ),
                  )
                : list.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          '未找到匹配构件',
                          style: TextStyle(fontSize: 13, color: kTextSecondary),
                        ),
                        TextButton(
                          onPressed: _clearCompSearch,
                          child: const Text('清空搜索'),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) => _buildCompRow(list[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompSearch() {
    return SizedBox(
      height: 32,
      child: TextField(
        controller: _compSearchController,
        onChanged: (v) => setState(() => _compKeyword = v.trim()),
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 12.5),
        cursorHeight: 15,
        decoration: InputDecoration(
          hintText: '搜索编号/产品',
          hintStyle: const TextStyle(fontSize: 11.5, color: kTextTertiary),
          prefixIcon: const Icon(Icons.search, size: 16, color: kTextSecondary),
          prefixIconConstraints: const BoxConstraints(minWidth: 28),
          suffixIcon: _compKeyword.isEmpty
              ? null
              : GestureDetector(
                  onTap: _clearCompSearch,
                  child: const Icon(
                    Icons.close,
                    size: 15,
                    color: kTextTertiary,
                  ),
                ),
          suffixIconConstraints: const BoxConstraints(minWidth: 28),
          isDense: true,
          filled: true,
          fillColor: const Color(0xFFF2F2F7),
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedSummary() {
    return Container(
      decoration: BoxDecoration(
        color: kPrimaryColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          GestureDetector(
            onTap: () => setState(() => _selectedExpanded = !_selectedExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle,
                    size: 16,
                    color: kPrimaryColor,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '已选 ${_selected.length} 种 · ${_totalQty.toStringAsFixed(0)} 件 · ${_totalWeight.toStringAsFixed(2)} 吨',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: kPrimaryColor,
                      ),
                    ),
                  ),
                  Text(
                    _selectedExpanded ? '收起' : '明细',
                    style: const TextStyle(fontSize: 12, color: kPrimaryColor),
                  ),
                  Icon(
                    _selectedExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: kPrimaryColor,
                  ),
                ],
              ),
            ),
          ),
          if (_selectedExpanded)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 168),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                shrinkWrap: true,
                children: [
                  for (final c in _selected.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${c.componentCode.isEmpty ? c.productName : c.componentCode} · ${c.weightTon.toStringAsFixed(2)} 吨',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF1C1C1E),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          _qtyBtn(Icons.remove, () => _subQty(c)),
                          Container(
                            constraints: const BoxConstraints(minWidth: 30),
                            alignment: Alignment.center,
                            child: Text(
                              c.qty.toStringAsFixed(0),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1C1C1E),
                              ),
                            ),
                          ),
                          _qtyBtn(Icons.add, () => _addQty(c)),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () => _removeComp(c),
                            child: const Icon(
                              Icons.close,
                              size: 16,
                              color: kTextTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCompRow(Map<String, dynamic> comp) {
    final avail = (comp['availableQty'] as num).toDouble();
    final id = (comp['bomDetailId'] as num).toInt();
    final selQty = (_selected[id])?.qty ?? 0.0;
    final disabled = avail <= 0;
    return GestureDetector(
      onTap: disabled ? null : () => _tapComp(comp),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: disabled ? Colors.grey.withValues(alpha: 0.06) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selQty > 0
                ? kPrimaryColor.withValues(alpha: 0.4)
                : const Color(0xFFE5E5EA),
            width: 0.5,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        comp['componentCode']?.toString() ?? '-',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1C1C1E),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${comp['productName'] ?? ''}${(comp['spec'] ?? '').toString().isNotEmpty ? ' · ${comp['spec']}' : ''}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: kTextSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      _tag('可发 ${comp['availableQty'] ?? 0}', kSuccessColor),
                      _tag('需求 ${comp['requiredQuantity'] ?? 0}', kInfoColor),
                      _tag('已发 ${comp['shippedQty'] ?? 0}', kTextSecondary),
                      _tag('${comp['unitWeight'] ?? 0}kg', kWarningColor),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F7),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _stepBtn(
                    Icons.remove,
                    enabled: selQty > 0,
                    onTap: () {
                      final c = _selected[id];
                      if (c != null) _subQty(c);
                    },
                  ),
                  GestureDetector(
                    onTap: disabled ? null : () => _editQty(comp),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 34,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selQty > 0
                            ? kPrimaryColor.withValues(alpha: 0.08)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        selQty.toStringAsFixed(0),
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: selQty > 0 ? kPrimaryColor : kTextTertiary,
                        ),
                      ),
                    ),
                  ),
                  _stepBtn(
                    Icons.add,
                    enabled: !disabled && selQty < avail,
                    onTap: () => _tapComp(comp),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepBtn(
    IconData icon, {
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: enabled
              ? kPrimaryColor.withValues(alpha: 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Icon(
          icon,
          size: 15,
          color: enabled ? kPrimaryColor : kTextTertiary.withValues(alpha: 0.4),
        ),
      ),
    );
  }

  Widget _tag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, color: color)),
    );
  }

  Widget _qtyBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: kPrimaryColor.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 16, color: kPrimaryColor),
      ),
    );
  }

  Widget _buildVehicleTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      child: Column(
        children: [
          _buildVehicleCard(),
          const SizedBox(height: 14),
          _buildRemarkCard(),
        ],
      ),
    );
  }

  Widget _buildVehicleCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '车辆信息',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1C1C1E),
            ),
          ),
          const SizedBox(height: 12),
          _plateField(),
          const SizedBox(height: 10),
          _field(_driverNameController, '司机', hint: '司机姓名（可选）'),
          const SizedBox(height: 10),
          _field(
            _driverPhoneController,
            '司机电话',
            hint: '联系电话（可选）',
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: _pickDeliveryDate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD1D1D6), width: 0.5),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _deliveryDate != null
                        ? '发货日期：${_deliveryDate!.year}-${_deliveryDate!.month.toString().padLeft(2, '0')}-${_deliveryDate!.day.toString().padLeft(2, '0')}'
                        : '选择发货日期（可选）',
                    style: TextStyle(
                      fontSize: 15,
                      color: _deliveryDate != null
                          ? Color(0xFF1C1C1E)
                          : kTextSecondary,
                    ),
                  ),
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 18,
                    color: kTextSecondary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRemarkCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '备注',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1C1C1E),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _remarkController,
            maxLines: 3,
            maxLength: 200,
            decoration: const InputDecoration(hintText: '选填', counterText: ''),
          ),
        ],
      ),
    );
  }

  Widget _plateField() {
    return TextField(
      controller: _licenseController,
      readOnly: !_plateManualMode,
      onTap: _plateManualMode ? null : _openPlateInput,
      decoration: InputDecoration(
        labelText: '车牌号',
        hintText: _plateManualMode ? '请输入车牌号' : '点击唤起车牌键盘',
        suffixIcon: _plateManualMode
            ? null
            : const Icon(
                Icons.keyboard_alt_outlined,
                size: 20,
                color: kTextSecondary,
              ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(labelText: label, hintText: hint),
    );
  }

  Widget _buildSubmitBar() {
    var resMsg = _submitError;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  '共 ${_totalQty.toStringAsFixed(0)} 件 · ${_totalWeight.toStringAsFixed(2)} 吨',
                  style: const TextStyle(fontSize: 13, color: kTextSecondary),
                ),
                const Spacer(),
                Text(
                  _selected.isNotEmpty ? '本次发货' : '',
                  style: const TextStyle(fontSize: 13, color: kTextSecondary),
                ),
              ],
            ),
            if (resMsg != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  resMsg,
                  style: const TextStyle(fontSize: 12, color: kErrorColor),
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        '提交发货单',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: kTextSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, color: Color(0xFF1C1C1E)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _glassDecoration() {
    return BoxDecoration(
      color: Colors.white.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.8),
        width: 0.5,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.08),
          blurRadius: 32,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.04),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}

/// 手动输入装车数量：控制器由弹窗自身持有，避免路由退场动画期间提前 dispose
class _QtyInputDialog extends StatefulWidget {
  const _QtyInputDialog({
    required this.title,
    required this.available,
    required this.initial,
  });

  final String title;
  final double available;
  final double initial;

  @override
  State<_QtyInputDialog> createState() => _QtyInputDialogState();
}

class _QtyInputDialogState extends State<_QtyInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initial > 0 ? widget.initial.toStringAsFixed(0) : '',
    );
    if (_controller.text.isNotEmpty) {
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final n = int.tryParse(_controller.text.trim());
    if (n == null) return;
    Navigator.of(context).pop(n.toDouble());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '可发 ${widget.available.toStringAsFixed(0)} 件 · 输入 0 移除',
            style: const TextStyle(fontSize: 12.5, color: kTextSecondary),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(hintText: '0', isDense: true),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimaryColor,
            foregroundColor: Colors.white,
          ),
          child: const Text('确定'),
        ),
      ],
    );
  }
}

/// 选单底部弹层 — 三级下钻（企业 → 项目 → 生产订单）
/// 独立 StatefulWidget：showModalBottomSheet 的 builder 只构建一次，
/// 若层级状态挂在外部页面上则点击后弹层不会刷新，故由自身管理层级状态。
class _ShippingOrderPicker extends StatefulWidget {
  const _ShippingOrderPicker({required this.orders, required this.onSelected});

  final List<Map<String, dynamic>> orders;
  final ValueChanged<Map<String, dynamic>> onSelected;

  @override
  State<_ShippingOrderPicker> createState() => _ShippingOrderPickerState();
}

class _ShippingOrderPickerState extends State<_ShippingOrderPicker> {
  int _pickLevel = 0; // 0=企业 1=订单
  String? _pickEnterprise;

  // 企业列表（按 customer_name 去重，去除空值）
  List<String> get _enterpriseList {
    final set = <String>{};
    for (final o in widget.orders) {
      final name = (o['customer_name'] ?? '').toString().trim();
      if (name.isNotEmpty) set.add(name);
    }
    return set.toList();
  }

  /// 企业下的可发订单数（企业卡片副标题）
  int _orderCountOf(String enterprise) => widget.orders
      .where((o) => (o['customer_name'] ?? '').toString().trim() == enterprise)
      .length;

  // 当前企业下的订单列表（项目/产品信息直接展示在订单卡片里，不再单独分级）
  List<Map<String, dynamic>> get _orderListFiltered {
    return widget.orders
        .where(
          (o) =>
              (o['customer_name'] ?? '').toString().trim() == _pickEnterprise,
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: Color(0xFFF2F2F7),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 14),
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: kTextTertiary,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                if (_pickLevel > 0)
                  GestureDetector(
                    onTap: () => setState(() => _pickLevel--),
                    child: const Icon(
                      Icons.arrow_back_ios_new,
                      size: 20,
                      color: Color(0xFF1C1C1E),
                    ),
                  )
                else
                  const Icon(
                    Icons.business_outlined,
                    size: 20,
                    color: Color(0xFF1C1C1E),
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _pickLevel == 0 ? '选择企业' : '选择生产订单',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C1C1E),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                if (_pickEnterprise != null)
                  Expanded(
                    child: Text(
                      '企业：$_pickEnterprise',
                      style: const TextStyle(
                        fontSize: 12,
                        color: kTextSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: _buildListBody(context)),
        ],
      ),
    );
  }

  Widget _buildListBody(BuildContext context) {
    if (_pickLevel == 0) {
      final list = _enterpriseList;
      if (list.isEmpty) {
        return const Center(
          child: Text(
            '暂无可发货企业',
            style: TextStyle(fontSize: 14, color: kTextSecondary),
          ),
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: list.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          if (index == 0) return _tipBanner();
          final name = list[index - 1];
          return _selectCard(
            title: name,
            subtitle: '共 ${_orderCountOf(name)} 个可发订单 · 点击选择订单',
            leading: Icons.apartment,
            onTap: () => setState(() {
              _pickEnterprise = name;
              _pickLevel = 1;
            }),
          );
        },
      );
    }
    return _buildOrderList(context);
  }

  Widget _buildOrderList(BuildContext context) {
    final orders = _orderListFiltered;
    if (orders.isEmpty) {
      return const Center(
        child: Text(
          '暂无该范围可发订单',
          style: TextStyle(fontSize: 14, color: kTextSecondary),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: orders.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == 0) return _tipBanner();
        return _orderCard(context, orders[index - 1]);
      },
    );
  }

  Widget _tipBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: kPrimaryColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Text(
        '提示：选择企业 › 订单后，点击构件编号增加装车数量，点 − 减少',
        style: TextStyle(fontSize: 12, color: kPrimaryColor),
      ),
    );
  }

  Widget _selectCard({
    required String title,
    required String subtitle,
    required IconData leading,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _glassDecoration(),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: kPrimaryColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(leading, size: 20, color: kPrimaryColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C1C1E),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 20, color: kTextTertiary),
          ],
        ),
      ),
    );
  }

  Widget _orderCard(BuildContext context, Map<String, dynamic> order) {
    return GestureDetector(
      onTap: () {
        widget.onSelected(order);
        Navigator.pop(context);
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _glassDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    order['order_no']?.toString() ?? '#${order['id']}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C1C1E),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Text(
                  '选择 ›',
                  style: TextStyle(fontSize: 13, color: kPrimaryColor),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _infoRow('项目', order['project_name']?.toString() ?? '-'),
            _infoRow('产品', order['product_name']?.toString() ?? '-'),
            _infoRow('客户', order['customer_name']?.toString() ?? '-'),
            _infoRow('合同', order['contract_no']?.toString() ?? '-'),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: kTextSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, color: Color(0xFF1C1C1E)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _glassDecoration() {
    return BoxDecoration(
      color: Colors.white.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.8),
        width: 0.5,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.08),
          blurRadius: 32,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.04),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}

extension _OrEmpty on List<dynamic>? {
  List<dynamic> get orEmpty => this ?? <dynamic>[];
}
