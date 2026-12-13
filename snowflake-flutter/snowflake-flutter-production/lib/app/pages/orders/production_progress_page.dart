import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/production_api.dart';
import '../../../common/components/app_toast.dart';

/// 生产进度 — 纯查看页
/// 进度由生产入库自动计算（构件总重口径），此处仅展示进行中的订单及其实时进度；
/// 单击订单跳转订单详情页查看完整信息与操作。
class ProductionProgressPage extends StatefulWidget {
  const ProductionProgressPage({super.key});

  @override
  State<ProductionProgressPage> createState() => _ProductionProgressPageState();
}

class _ProductionProgressPageState extends State<ProductionProgressPage> {
  final List<Map<String, dynamic>> _inProgressOrders = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadInProgressOrders();
  }

  Future<void> _loadInProgressOrders() async {
    setState(() => _loading = true);
    try {
      final res = await ProductionApi.inProgressOrders();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _inProgressOrders.clear();
          _inProgressOrders.addAll(
            res.data!.map((e) => e as Map<String, dynamic>),
          );
        });
      } else if (mounted && res.code == 401) {
        _toast('登录已过期，请重新登录');
      }
    } catch (e) {
      debugPrint('生产进度-加载进行中订单失败: $e');
      if (mounted) _toast('加载失败');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
            const NavBar(title: '生产进度'),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadInProgressOrders,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                  child: Column(
                    children: [
                      _buildOrderListCard(),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 60),
                          child: Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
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
    );
  }

  Widget _buildOrderListCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '🏭 进行中的订单',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: kTextPrimary,
            ),
          ),
          const SizedBox(height: 8),
          if (!_loading && _inProgressOrders.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  '暂无进行中的生产订单',
                  style: TextStyle(fontSize: 14, color: kTextSecondary),
                ),
              ),
            )
          else
            for (var i = 0; i < _inProgressOrders.length; i++) ...[
              if (i > 0) const Divider(height: 0.5, color: Color(0x0A000000)),
              _buildOrderItem(_inProgressOrders[i]),
            ],
        ],
      ),
    );
  }

  /// 进行中的订单项：单击跳转订单详情页查看进度/入库/构件与完成操作
  Widget _buildOrderItem(Map<String, dynamic> item) {
    return InkWell(
      onTap: () => context.push('/orders/${item['id']}'),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['orderNo']?.toString() ?? '#${item['id']}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: kTextPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item['productName']?.toString() ?? '-',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 完成进度（由生产入库按构件总重自动计算）
            Text(
              '${item['completionRate'] ?? 0}%',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: kInfoColor,
              ),
            ),
            const SizedBox(width: 4),
            const Text(
              '›',
              style: TextStyle(fontSize: 20, color: kTextTertiary),
            ),
          ],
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
