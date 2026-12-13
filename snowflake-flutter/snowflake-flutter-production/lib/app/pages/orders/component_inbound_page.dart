import 'package:flutter/material.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/storage.dart';
import '../../api/production_api.dart';
import '../../../common/components/app_toast.dart';

/// 构件入库（按合同对应的构件清单勾支数）— 生产端唯一入库入口
///
/// 生产人员只勾「本次入库支数」，理论吨由服务端按 Σ(构件单重 × 支数) 派生，前端不填吨；
/// 支持分批：同一构件可分次入，某构件入满后系统自动置「已入库」，全部入满订单自动「已完成」。
/// 提交后生成入库单（待仓库审核确认），本次支数立即计入「已占用」以防重复超入。
class ComponentInboundPage extends StatefulWidget {
  final int orderId;

  const ComponentInboundPage({super.key, required this.orderId});

  @override
  State<ComponentInboundPage> createState() => _ComponentInboundPageState();
}

/// 构件行（只保留入库页需要的字段，支数口径）
class _InboundRow {
  _InboundRow({
    required this.id,
    required this.code,
    required this.name,
    required this.spec,
    required this.unit,
    required this.unitWeight,
    required this.reqQty,
    required this.inboundQty,
    required this.remaining,
  });

  final int id;
  final String code;
  final String name;
  final String spec;
  final String unit;
  final double unitWeight; // 构件单重（kg/支），理论吨的唯一来源
  final double reqQty; // 需求支数
  final double inboundQty; // 已确认入库支数
  final double remaining; // 可入剩余支数（已扣除在途未审核单）
  // 用 double 而非 int：required_quantity 是 decimal(10,2)，取整会让「全部剩余入库」凑不进小数支数，
  // 或反过来 round 向上导致整批被判超入而全部失败
  double selected = 0; // 本次勾选支数

  /// 无单重则无法折算吨（服务端同样会拒绝），提示数据侧补 BOM 单重
  bool get weightless => unitWeight <= 0;

  double get ton => unitWeight * selected / 1000;
}

class _ComponentInboundPageState extends State<ComponentInboundPage> {
  /// 上次入库使用的仓库，生产人员通常固定一个成品库，省一次点击
  static const _whCacheKey = 'productionInboundWarehouseId';

  Map<String, dynamic>? _orderInfo;
  final List<_InboundRow> _rows = [];
  List<Map<String, dynamic>> _warehouses = [];

  /// 生效 BOM 的构件需求总支数 / 已确认总支数（进度分母，含已入满不在列表里的行）
  double _totalReqQty = 0;
  double _totalInboundQty = 0;

  int _selectedWhId = 0;
  bool _loading = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _initAll();
  }

  Future<void> _initAll() async {
    await Future.wait([_loadOrder(), _loadWarehouses()]);
    await _loadComponents();
  }

  Future<void> _loadOrder() async {
    try {
      final res = await ProductionApi.getOrder(widget.orderId);
      if (mounted && res.isSuccess && res.data != null) {
        setState(() => _orderInfo = res.data);
      }
    } catch (e) {
      debugPrint('构件入库-加载订单失败: $e');
    }
  }

  Future<void> _loadWarehouses() async {
    try {
      final res = await ProductionApi.listWarehouses();
      if (!(mounted && res.isSuccess && res.data != null)) return;
      final list = res.data!.map((e) => e as Map<String, dynamic>).toList();
      final last = int.tryParse(Storage.getString(_whCacheKey) ?? '') ?? 0;
      // 记忆上次仓库，命中则用它，否则回退第一个
      final remembered = list.any((wh) => (wh['id'] as num?)?.toInt() == last);
      setState(() {
        _warehouses = list;
        _selectedWhId = remembered
            ? last
            : (list.isNotEmpty ? (list.first['id'] as num?)?.toInt() ?? 0 : 0);
      });
    } catch (e) {
      debugPrint('构件入库-加载仓库失败: $e');
    }
  }

  /// 构件清单：取生效 BOM 全部构件行（含已入满的，用于算进度），列表里只展示还有剩余的
  Future<void> _loadComponents() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final res = await ProductionApi.orderComponents(
        widget.orderId,
        statusFilter: 'ALL',
      );
      if (mounted && res.isSuccess && res.data != null) {
        final rows = res.data!.map((item) => item as Map<String, dynamic>).toList();
        double totalReq = 0;
        double totalIn = 0;
        final next = <_InboundRow>[];
        for (final e in rows) {
          final req = (e['requiredQuantity'] as num?)?.toDouble() ?? 0;
          final inbound = (e['inboundQuantity'] as num?)?.toDouble() ?? 0;
          final remaining = (e['remainingQuantity'] as num?)?.toDouble() ?? 0;
          totalReq += req;
          totalIn += inbound;
          if (remaining <= 0) continue; // 已入满，无需再展示
          next.add(_InboundRow(
            id: (e['id'] as num?)?.toInt() ?? 0,
            code: e['materialCode']?.toString() ?? '',
            name: e['productName']?.toString() ?? '',
            spec: e['specification']?.toString() ?? '',
            unit: e['unit']?.toString().isNotEmpty == true ? e['unit'].toString() : '支',
            unitWeight: (e['unitWeight'] as num?)?.toDouble() ?? 0,
            reqQty: req,
            inboundQty: inbound,
            remaining: remaining,
          ));
        }
        setState(() {
          _totalReqQty = totalReq;
          _totalInboundQty = totalIn;
          _rows
            ..clear()
            ..addAll(next);
        });
      } else if (mounted && res.code == 401) {
        _toast('登录已过期，请重新登录');
      }
    } catch (e) {
      debugPrint('构件入库-加载构件失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ========== 计算 ==========

  double get _selectedQty => _rows.fold(0.0, (sum, r) => sum + r.selected);

  double get _selectedTon => _rows.fold(0.0, (sum, r) => sum + r.ton);

  /// 进度 = （已确认 + 本次勾选）÷ 需求总支数，本次未提交部分只是预览，不写库
  double get _previewRate {
    if (_totalReqQty <= 0) return 0;
    final rate = (_totalInboundQty + _selectedQty) * 100 / _totalReqQty;
    return rate > 100 ? 100 : rate;
  }

  String _fmtQty(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  String _fmtRate(double v) =>
      v == v.roundToDouble() ? '${v.toInt()}%' : '${v.toStringAsFixed(1)}%';

  String _fmtTon(double v) => v.toStringAsFixed(3);

  // ========== 操作 ==========

  void _change(_InboundRow row, int delta) {
    final next = row.selected + delta;
    if (next < 0 || next > row.remaining) return;
    setState(() => row.selected = next);
  }

  /// 一键把每行剩余可入支数全部勾上（收尾批次最常用）：直接取剩余原值，不做取整
  void _selectAllRemaining() {
    setState(() {
      for (final row in _rows) {
        row.selected = row.remaining;
      }
    });
  }

  void _clearSelection() {
    setState(() {
      for (final row in _rows) {
        row.selected = 0;
      }
    });
  }

  Future<void> _submit() async {
    if (_submitting || _selectedWhId <= 0) return;
    final items = <Map<String, dynamic>>[
      for (final row in _rows)
        if (row.selected > 0)
          {'bomDetailId': row.id, 'quantity': row.selected},
    ];
    if (items.isEmpty) {
      _toast('请先勾选要入库的构件支数');
      return;
    }
    if (_selectedTon <= 0) {
      _toast('勾选构件的单重为空，无法折算吨，请先在 PC 端补全 BOM 构件单重');
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await ProductionApi.createProductionInbound(
        orderId: widget.orderId,
        warehouseId: _selectedWhId,
        items: items,
      );
      final data = res.data;
      final qty = _selectedQty;
      final ton = _selectedTon;
      // 仓库记忆先落盘，再用 context 弹窗（await 后统一靠下面的 mounted 守卫）
      await Storage.setString(_whCacheKey, '$_selectedWhId');
      if (!mounted) return;
      if (res.isSuccess && data != null) {
        await _showResultDialog(data, qty, ton);
        if (mounted) Navigator.pop(context);
      } else {
        _toast(res.msg ?? '提交入库失败');
      }
    } catch (e) {
      debugPrint('构件入库-提交失败: $e');
      if (mounted) _toast('提交失败，请重试');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showResultDialog(
    Map<String, dynamic> data,
    double qty,
    double ton,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Text('✅ ', style: TextStyle(fontSize: 18)),
            const Text(
              '入库单已提交',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _resultRow('入库单号', data['inboundNo']?.toString() ?? '-'),
            _resultRow('本次构件', '${data['count'] ?? 0} 种 / ${_fmtQty(qty)} 支'),
            _resultRow('理论吨数', '${_fmtTon(ton)} 吨'),
            _resultRow('后续', '仓库审核确认后自动更新库存与进度', kInfoColor),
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
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: kTextSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color ?? kTextPrimary,
              ),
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
            const NavBar(title: '构件入库'),
            if (_orderInfo != null) _buildOrderBar(),
            _buildSummaryCard(),
            _buildWarehouseArea(),
            Expanded(child: _buildComponentList()),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderBar() {
    final order = _orderInfo!;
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
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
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
        ],
      ),
    );
  }

  /// 常驻汇总：勾了多少支、折多少吨、订单进度到哪，全部实时预览（吨不可编辑）
  Widget _buildSummaryCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: _glassDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              _summaryItem('本次勾选', '${_fmtQty(_selectedQty)} 支', kPurpleColor),
              _summaryItem('理论吨数', '${_fmtTon(_selectedTon)} 吨', kInfoColor),
              _summaryItem('入库进度', _fmtRate(_previewRate), kSuccessColor),
            ],
          ),
          const Divider(height: 18, color: Color(0x0F000000)),
          Row(
            children: [
              Expanded(
                child: Text(
                  '剩余待入 ${_fmtQty(_rows.fold(0.0, (s, r) => s + r.remaining))} 支',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary),
                ),
              ),
              _linkButton('全部剩余入库', _selectAllRemaining),
              const SizedBox(width: 14),
              _linkButton('清空', _clearSelection, color: kTextTertiary),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryItem(String label, String value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: kTextSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }

  Widget _linkButton(String label, VoidCallback onTap, {Color? color}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _rows.isEmpty ? null : onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: _rows.isEmpty ? kTextTertiary : (color ?? kPurpleColor),
        ),
      ),
    );
  }

  Widget _buildWarehouseArea() {
    if (_warehouses.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '入库仓库（自动记住上次）',
            style: TextStyle(fontSize: 13, color: kTextSecondary),
          ),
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
    final name =
        wh['whName']?.toString() ?? wh['warehouseName']?.toString() ?? '仓库$id';
    final isActive = id == _selectedWhId;
    return GestureDetector(
      onTap: () {
        if (isActive || id <= 0) return;
        setState(() => _selectedWhId = id);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? kPurpleColor : kBackgroundColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isActive ? kPurpleColor : const Color(0x14000000),
            width: 0.5,
          ),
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

  Widget _buildComponentList() {
    if (_loading && _rows.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_rows.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Column(
          children: const [
            Text('🎉', style: TextStyle(fontSize: 48)),
            SizedBox(height: 12),
            Text(
              '构件已全部入库\n（无构件数据时请先在 PC 端导入 BOM）',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: kTextSecondary, height: 1.6),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadComponents,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        itemCount: _rows.length,
        itemBuilder: (context, index) => _buildComponentCard(_rows[index]),
      ),
    );
  }

  Widget _buildComponentCard(_InboundRow row) {
    final title = row.code.isNotEmpty
        ? row.code
        : (row.name.isNotEmpty ? row.name : '构件-${row.id}');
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
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              if (row.weightless) _badge('缺单重', kWarningColor),
              _badge('剩 ${_fmtQty(row.remaining)} ${row.unit}', kPurpleColor),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${row.name}${row.spec.isNotEmpty ? ' ｜ ${row.spec}' : ''}',
            style: const TextStyle(fontSize: 11, color: kTextSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            '需求 ${_fmtQty(row.reqQty)} ${row.unit} ｜ 已入 ${_fmtQty(row.inboundQty)} ${row.unit}'
            '${row.weightless ? '' : ' ｜ 单重 ${_fmtQty(row.unitWeight)} kg'}',
            style: const TextStyle(fontSize: 12, color: kTextSecondary),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text('本次入库', style: TextStyle(fontSize: 13, color: kTextPrimary)),
              const Spacer(),
              _stepButton('−', enabled: row.selected > 0, onTap: () => _change(row, -1)),
              SizedBox(
                width: 64,
                child: Text(
                  _fmtQty(row.selected),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: row.selected > 0 ? kPurpleColor : kTextTertiary,
                  ),
                ),
              ),
              _stepButton(
                '+',
                enabled: row.selected < row.remaining,
                onTap: () => _change(row, 1),
              ),
              const SizedBox(width: 6),
              Text(row.unit, style: const TextStyle(fontSize: 13, color: kTextSecondary)),
            ],
          ),
        ],
      ),
    );
  }

  /// 加减按钮：车间戴手套操作，触点放大到 40×40
  Widget _stepButton(String text, {required bool enabled, required VoidCallback onTap}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: enabled ? kPurpleColor.withOpacity(0.1) : const Color(0x0A000000),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: enabled ? kPurpleColor.withOpacity(0.35) : const Color(0x14000000),
            width: 1,
          ),
        ),
        child: Center(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: enabled ? kPurpleColor : kTextTertiary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: color),
      ),
    );
  }

  Widget _buildBottomBar() {
    if (_rows.isEmpty) return const SizedBox.shrink();
    final selected = _selectedQty;
    final hasSelection = selected > 0;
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
            onPressed: (_submitting || !hasSelection) ? null : _submit,
            child: Text(
              _submitting
                  ? '提交中...'
                  : (hasSelection
                      ? '提交入库（${_fmtQty(selected)} 支 · ${_fmtTon(_selectedTon)} 吨）'
                      : '请勾选入库支数'),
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
    );
  }
}
