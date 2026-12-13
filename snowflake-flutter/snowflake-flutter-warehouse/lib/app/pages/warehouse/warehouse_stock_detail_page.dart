import 'package:flutter/material.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../api/warehouse_api.dart';

/// 仓库库存详情页 — 由仓库管理页的仓库卡片点击进入
///
/// 原为仓库管理页手搓的居中浮层（高 80% 屏，库存物料行数由数据决定需要滚动），
/// 改为独立页面以获得：系统返回键/侧滑返回、整屏滚动空间。
/// 仓库基础信息沿用列表项传入的数据，库存明细单独请求。
class WarehouseStockDetailPage extends StatefulWidget {
  const WarehouseStockDetailPage({super.key, required this.warehouse});

  final Map<String, dynamic> warehouse;

  @override
  State<WarehouseStockDetailPage> createState() =>
      _WarehouseStockDetailPageState();
}

class _WarehouseStockDetailPageState extends State<WarehouseStockDetailPage> {
  List<dynamic> _stockList = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadStock();
  }

  Future<void> _loadStock() async {
    setState(() => _loading = true);
    final res = await WarehouseApi.inventoryByWarehouse(
      widget.warehouse['id'] as int? ?? 0,
    );
    if (!mounted) return;
    setState(() {
      _stockList = res.isSuccess && res.data != null ? res.data! : [];
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final whName = widget.warehouse['whName']?.toString() ?? '';
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false, // 沉浸式：NavBar 自带状态栏高度
        child: Column(
          children: [
            NavBar(title: whName.isNotEmpty ? whName : '仓库详情'),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadStock,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [_buildStockCard()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStockCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('📦', style: TextStyle(fontSize: 15)),
              const SizedBox(width: 6),
              const Text(
                '库存物料',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: kTextPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '${_stockList.length}种',
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_stockList.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('📭', style: TextStyle(fontSize: 48)),
                    SizedBox(height: 8),
                    Text(
                      '该仓库暂无库存',
                      style: TextStyle(color: kTextSecondary, fontSize: 14),
                    ),
                  ],
                ),
              ),
            )
          else
            ..._stockList.map(
              (s) => _buildStockItem(s as Map<String, dynamic>),
            ),
        ],
      ),
    );
  }

  Widget _buildStockItem(Map<String, dynamic> item) {
    final availableQty = item['availableQuantity'];
    final lockedQty = item['lockedQuantity'] ?? 0;
    final isLowStock = availableQty != null && availableQty <= 10;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9F9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          // 左侧：主信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['materialName'] ?? '-',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary,
                  ),
                ),
                if (item['materialNo'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      item['materialNo'],
                      style: const TextStyle(fontSize: 12, color: kInfoColor),
                    ),
                  ),
                if (item['spec'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '规格: ${item['spec']}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: kTextSecondary,
                      ),
                    ),
                  ),
                if (item['length'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: kInfoColor.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'L: ${item['length']}mm',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF636366),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // 右侧：数量信息
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // 库存总量（对齐 uniapp/小程序：带「库存」标签 + 蓝色数值）
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '库存',
                    style: TextStyle(fontSize: 11, color: kTextSecondary),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${item['quantity'] ?? 0}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: kInfoColor,
                    ),
                  ),
                  if (item['unit'] != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 2),
                      child: Text(
                        item['unit'],
                        style: const TextStyle(
                          fontSize: 11,
                          color: kTextSecondary,
                        ),
                      ),
                    ),
                ],
              ),
              // 可用库存
              if (availableQty != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        '可用',
                        style: TextStyle(fontSize: 11, color: kTextSecondary),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$availableQty',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isLowStock ? kWarningColor : kSuccessColor,
                        ),
                      ),
                    ],
                  ),
                ),
              // 锁定库存
              if (lockedQty > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        '锁定',
                        style: TextStyle(fontSize: 11, color: kTextSecondary),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$lockedQty',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: kErrorColor,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
