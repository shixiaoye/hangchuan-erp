import 'package:flutter/material.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/nav_bar.dart';
import '../../api/warehouse_api.dart';

/// 物料详情页 — 由物料管理页卡片点击进入
///
/// 原为列表页手搓的居中弹窗（maxHeight 480，各仓库存行数由数据决定需要滚动），
/// 改为独立页面以获得：系统返回键/侧滑返回、整屏滚动空间。
/// 接口没有单条物料查询，基础字段沿用列表项传入的数据，只额外拉各仓库存。
class MaterialDetailPage extends StatefulWidget {
  const MaterialDetailPage({super.key, required this.material});

  final Map<String, dynamic> material;

  @override
  State<MaterialDetailPage> createState() => _MaterialDetailPageState();
}

class _MaterialDetailPageState extends State<MaterialDetailPage> {
  bool _stockLoading = true;
  List<dynamic> _stockList = [];
  double _totalStock = 0;

  @override
  void initState() {
    super.initState();
    _loadStockInfo();
  }

  Future<void> _loadStockInfo() async {
    final materialId = int.tryParse(widget.material['id']?.toString() ?? '');
    if (materialId == null) {
      setState(() => _stockLoading = false);
      return;
    }
    final res = await WarehouseApi.inventoryByMaterial(materialId);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      double total = 0;
      for (final s in res.data!) {
        total += (s['quantity'] as num?)?.toDouble() ?? 0;
      }
      setState(() {
        _stockList = res.data!;
        _totalStock = total;
        _stockLoading = false;
      });
    } else {
      setState(() => _stockLoading = false);
    }
  }

  String _fmtNum(dynamic v) {
    if (v == null) return '0';
    if (v is num) {
      return v % 1 == 0 ? v.toInt().toString() : v.toString();
    }
    return v.toString();
  }

  String _fmtLength(dynamic v) {
    if (v == null || v.toString().isEmpty) return '';
    final s = v.toString().trim();
    return RegExp(r'^\d+(\.\d+)?$').hasMatch(s) ? '$s mm' : s;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false, // 沉浸式：NavBar 自带状态栏高度
        child: Column(
          children: [
            const NavBar(title: '物料详情'),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadStockInfo,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [_buildInfoCard(), _buildStockCard()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 玻璃卡片容器（与列表页卡片同款视觉）
  Widget _card(List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
        children: children,
      ),
    );
  }

  Widget _buildInfoCard() {
    return _card([
      const _CardTitle('📋 基本信息'),
      _buildDetailGrid(widget.material),
    ]);
  }

  Widget _buildStockCard() {
    return _card([
      Row(
        children: [
          const Expanded(child: _CardTitle('📦 库存信息')),
          if (!_stockLoading && _stockList.isNotEmpty)
            Text.rich(
              TextSpan(
                text: '总库存: ',
                style: const TextStyle(fontSize: 13, color: kTextSecondary),
                children: [
                  TextSpan(
                    text: _fmtNum(_totalStock),
                    style: const TextStyle(
                      fontSize: 13,
                      color: kInfoColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      if (_stockLoading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text(
              '⏳ 加载中...',
              style: TextStyle(fontSize: 14, color: kTextSecondary),
            ),
          ),
        )
      else if (_stockList.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Column(
              children: [
                Text('📭', style: TextStyle(fontSize: 24)),
                SizedBox(height: 8),
                Text(
                  '暂无库存记录',
                  style: TextStyle(fontSize: 14, color: kTextSecondary),
                ),
              ],
            ),
          ),
        )
      else
        ..._stockList.map(_buildStockRow),
    ]);
  }

  Widget _buildDetailGrid(Map<String, dynamic> m) {
    final items = [
      ('物料编码', m['materialCode']?.toString() ?? '-'),
      ('物料名称', m['materialName']?.toString() ?? '-'),
      ('规格型号', m['specification']?.toString() ?? '-'),
      ('物料分类', m['categoryName']?.toString() ?? '-'),
      ('计量单位', m['unit']?.toString() ?? '-'),
      ('材料', m['materialType']?.toString() ?? '-'),
      (
        '长度',
        m['length'] != null && m['length'].toString().isNotEmpty
            ? _fmtLength(m['length'])
            : '-',
      ),
      ('参考价格', '-'),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 2.4,
      children: items.map((e) {
        final label = e.$1;
        final value = e.$2;
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF9F9F9),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: kTextSecondary),
              ),
              const SizedBox(height: 6),
              Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: kTextPrimary,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildStockRow(dynamic s) {
    final isLow = ((s['quantity'] as num?)?.toDouble() ?? 0) <= 10;
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9F9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              s['warehouseName']?.toString() ?? '未知仓库',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: kTextPrimary,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _fmtNum(s['quantity']),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isLow ? kErrorColor : kInfoColor,
                ),
              ),
              if (s['unit'] != null && s['unit'].toString().isNotEmpty)
                Text(
                  s['unit'].toString(),
                  style: const TextStyle(fontSize: 11, color: kTextSecondary),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 卡片小标题（带 emoji 前缀）
class _CardTitle extends StatelessWidget {
  const _CardTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: kTextPrimary,
        ),
      ),
    );
  }
}
