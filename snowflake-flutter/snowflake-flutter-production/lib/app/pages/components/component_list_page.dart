import 'package:flutter/material.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/production_api.dart';

/// 构件列表（订单关联，只读台账）：展示本订单全部构件，不按状态筛选、不展示状态；
/// 构件状态由系统自动置位：构件入库按支数入满后置「已入库」、出库后置「已出库」；
/// 生产端不再手动推进待生产/切割/拼装等中间步骤（入库入口见订单详情「📦 构件入库」）
class ComponentListPage extends StatefulWidget {
  final int orderId;

  const ComponentListPage({super.key, required this.orderId});

  @override
  State<ComponentListPage> createState() => _ComponentListPageState();
}

class _ComponentListPageState extends State<ComponentListPage> {
  Map<String, dynamic>? _orderInfo;
  final List<Map<String, dynamic>> _components = [];
  bool _loading = false;

  static const _orderStatusNames = {
    '0': '待生产',
    '1': '待审核',
    '2': '待生产',
    '3': '已审核',
    '4': '生产中',
    '5': '已完成',
    '9': '已取消',
  };

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    await Future.wait([_loadOrderInfo(), _loadComponents()]);
  }

  Future<void> _loadOrderInfo() async {
    try {
      final res = await ProductionApi.getOrder(widget.orderId);
      if (mounted && res.isSuccess && res.data != null) {
        setState(() => _orderInfo = res.data);
      }
    } catch (e) {
      debugPrint('构件列表-加载订单失败: $e');
    }
  }

  Future<void> _loadComponents() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final res = await ProductionApi.orderComponents(widget.orderId);
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _components.clear();
          _components.addAll(
            res.data!.map((e) => e as Map<String, dynamic>),
          );
        });
      }
    } catch (e) {
      debugPrint('构件列表-加载失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onRefresh() async {
    await _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            NavBar(
              title: '构件列表',
            ),
            if (_orderInfo != null) _buildOrderBar(),
            const SizedBox(height: 8),
            // 列表
            Expanded(
              child: RefreshIndicator(
                onRefresh: _onRefresh,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                  itemCount: _components.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      if (_loading) return _buildLoading();
                      if (_components.isEmpty) return _buildEmpty();
                      return const SizedBox.shrink();
                    }
                    return _buildCompCard(_components[index - 1]);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ========== 订单信息条 ==========
  Widget _buildOrderBar() {
    final order = _orderInfo!;
    final status = '${order['status']}';
    final color = status == '4' ? kPurpleColor : kSuccessColor;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: _glassDecoration(),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              '订单: ${order['orderNo']?.toString() ?? ''}',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: kTextPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
              _orderStatusNames[status] ?? '未知',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color),
            ),
          ),
        ],
      ),
    );
  }

  // ========== 构件卡片（纯展示，不可点击） ==========
  Widget _buildCompCard(Map<String, dynamic> item) {
    final materialCode = item['materialCode']?.toString() ?? '';
    final productName = item['productName']?.toString() ?? '';
    final name = materialCode.isNotEmpty ? materialCode : (productName.isNotEmpty ? productName : '构件-${item['id']}');
    final qty = (item['requiredQuantity'] as num?)?.toDouble() ?? 0;
    final qtyText = qty == qty.roundToDouble()
        ? qty.toInt().toString()
        : qty.toStringAsFixed(2);
    final unit = item['unit']?.toString() ?? '件';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kTextPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$qtyText $unit',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kPurpleColor),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '规格: ${item['specification']?.toString() ?? '-'}',
            style: const TextStyle(fontSize: 12, color: kTextSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: const [
          Text('🔩', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text('暂无构件数据', style: TextStyle(fontSize: 14, color: kTextSecondary)),
        ],
      ),
    );
  }

  Widget _buildLoading() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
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
