import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/production_api.dart';

/// 构件管理（工作台入口）— 展示进行中订单，选择后进入构件列表
class ComponentEntryPage extends StatefulWidget {
  const ComponentEntryPage({super.key});

  @override
  State<ComponentEntryPage> createState() => _ComponentEntryPageState();
}

class _ComponentEntryPageState extends State<ComponentEntryPage> {
  final List<Map<String, dynamic>> _orders = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() => _loading = true);
    try {
      final res = await ProductionApi.inProgressOrders();
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _orders.clear();
          _orders.addAll(
            res.data!.map((e) => e as Map<String, dynamic>),
          );
        });
      }
    } catch (e) {
      debugPrint('构件管理-加载订单失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            const NavBar(title: '构件管理'),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadOrders,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                  itemCount: _orders.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      if (_loading) return _buildLoading();
                      if (_orders.isEmpty) return _buildEmpty();
                      return const SizedBox.shrink();
                    }
                    return _buildOrderCard(_orders[index - 1]);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order) {
    return GestureDetector(
      onTap: () => context.push('/orders/${order['id']}/components'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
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
                    order['orderNo']?.toString() ?? '#${order['id']}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kTextPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: kPurpleColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    '生产中',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kPurpleColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              order['productName']?.toString() ?? '-',
              style: const TextStyle(fontSize: 13, color: kTextSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '进度 ${order['completionRate'] ?? 0}%',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kInfoColor),
                ),
                const Text('查看构件 ›', style: TextStyle(fontSize: 13, color: kInfoColor)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: const [
          Text('🏭', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text('暂无进行中的生产订单', style: TextStyle(fontSize: 14, color: kTextSecondary)),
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
