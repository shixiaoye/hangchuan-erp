import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/production_api.dart';
import '../../../common/components/app_toast.dart';

/// 生产订单详情 — 生产人员日常只两步：领料申请 + 构件入库
///
/// 「开始生产 / 完成生产」已移除：BOM 审核通过即进入可生产状态，首张入库单自动置「生产中」，
/// 构件支数入满后系统自动置「已完成」，无需人工推进状态。
class OrderDetailPage extends StatefulWidget {
  final int id;

  const OrderDetailPage({super.key, required this.id});

  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage> {
  Map<String, dynamic>? _order;
  Map<String, dynamic>? _bomStats; // 订单 BOM 构件汇总（总件数/理论总重）
  bool _loading = false;
  bool _submitting = false;

  // 取消弹窗
  final TextEditingController _cancelRemarkCtrl = TextEditingController();

  static const _statusNames = {
    '0': '待生产',
    '1': '待审核',
    '2': '待生产',
    '3': '已审核',
    '4': '生产中',
    '5': '已完成',
    '9': '已取消',
  };

  String get _status => '${_order?['status'] ?? ''}';

  String get _statusName => _statusNames[_status] ?? '未知';

  Color get _statusColor {
    switch (_status) {
      case '4':
        return kPurpleColor;
      case '5':
        return kSuccessColor;
      case '9':
        return kTextTertiary;
      case '1':
      case '2':
      case '3':
        return kInfoColor;
      default:
        return kWarningColor;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  @override
  void dispose() {
    _cancelRemarkCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ProductionApi.getOrder(widget.id),
        ProductionApi.orderBomStats(widget.id),
      ]);
      final res = results[0];
      final bomRes = results[1];
      if (mounted && res.isSuccess && res.data != null) {
        setState(() {
          _order = res.data;
          if (bomRes.isSuccess && bomRes.data != null) {
            _bomStats = bomRes.data;
          }
        });
      } else if (mounted && res.code == 401) {
        _toast('登录已过期，请重新登录');
      }
    } catch (e) {
      debugPrint('订单详情-加载失败: $e');
      if (mounted) _toast('加载失败');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ========== 状态操作 ==========

  /// 开始/完成生产已从本端移除（状态由入库联动自动流转），仅保留取消订单
  Future<void> _handleCancel() async {
    if (_submitting) return;
    final remark = _cancelRemarkCtrl.text.trim();
    if (remark.isEmpty) {
      _toast('请填写取消原因');
      return;
    }
    setState(() => _submitting = true);
    try {
      final res = await ProductionApi.cancelOrder(widget.id, remark: remark);
      if (mounted) {
        if (res.isSuccess) {
          _toast('已取消');
          _loadDetail();
        } else {
          _toast(res.msg ?? '操作失败');
        }
      }
    } catch (e) {
      if (mounted) _toast('操作失败');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg, duration: const Duration(seconds: 2));
  }

  // ========== 跳转 ==========

  void _goToComponents() {
    context.push('/orders/${widget.id}/components');
  }

  /// 领料申请（按吨）：生产人员在仓库按吨过磅领料
  void _goToRequisition() {
    context.push('/orders/${widget.id}/requisition');
  }

  void _goToOutbounds() {
    _toast('功能开发中');
  }

  /// 构件入库：按合同对应的构件清单勾支数，理论吨由服务端派生（生产人员不填吨）
  void _goToInbound() {
    context.push('/orders/${widget.id}/inbound');
  }

  // ========== UI ==========

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      // 注意：不包 SafeArea —— NavBar 自带状态栏避让；
      // 底部操作栏需紧贴屏幕底（自吸收 home indicator 安全区）
      body: Column(
        children: [
          const NavBar(title: '生产订单详情'),
          Expanded(
            child: _loading && _order == null
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _order == null
                ? _buildEmpty()
                : RefreshIndicator(
                    onRefresh: _loadDetail,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                      child: Column(
                        children: [
                          _buildStatusCard(),
                          const SizedBox(height: 12),
                          _buildQuickEntries(),
                          const SizedBox(height: 12),
                          _buildInfoCard('📋 基本信息', _buildBasicInfo()),
                          const SizedBox(height: 12),
                          _buildInfoCard('⏰ 时间信息', _buildTimeInfo()),
                          if (_order!['remark'] != null &&
                              _order!['remark'].toString().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _buildRemarkCard(),
                          ],
                          if (_status == '5') ...[
                            const SizedBox(height: 12),
                            _buildEntryCard('📦 关联出库单', _goToOutbounds),
                          ],
                        ],
                      ),
                    ),
                  ),
          ),
          // 底部操作栏：只留取消订单（开始/完成生产已由入库联动自动流转）
          if (_order != null && ['0', '2', '3', '4'].contains(_status))
            _buildActionBar(),
        ],
      ),
    );
  }

  // ========== 状态卡片 ==========
  Widget _buildStatusCard() {
    final order = _order!;
    return Container(
      padding: const EdgeInsets.all(20),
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
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: kTextPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _statusName,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _statusColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ========== 底部操作栏（仅取消订单） ==========
  Widget _buildActionBar() {
    // 操作栏需紧贴屏幕底部：底部 padding 额外叠加 home indicator 安全区高度
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        MediaQuery.of(context).padding.bottom + 10,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 12,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: _buildSecondaryButton('取消订单', kErrorColor, _showCancel),
    );
  }

  /// 次级操作按钮（描边胶囊，弱化色底）
  Widget _buildSecondaryButton(String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: _submitting ? null : onTap,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: color.withOpacity(0.06),
          borderRadius: BorderRadius.circular(23),
          border: Border.all(color: color.withOpacity(0.35), width: 1),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ),
    );
  }

  void _showCancel() {
    _cancelRemarkCtrl.clear();
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '取消订单',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: TextField(
          controller: _cancelRemarkCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: '请输入取消原因',
            hintStyle: TextStyle(fontSize: 14, color: kTextTertiary),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('再想想', style: TextStyle(color: kTextSecondary)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _handleCancel();
            },
            child: Text(
              _submitting ? '提交中...' : '确认取消',
              style: const TextStyle(color: kErrorColor),
            ),
          ),
        ],
      ),
    );
  }

  // ========== 信息卡片 ==========
  Widget _buildInfoCard(String title, Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: kTextPrimary,
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _buildBasicInfo() {
    final order = _order!;
    final componentQty = (_bomStats?['componentQty'] as num?)?.toDouble() ?? 0;
    final componentTon =
        (_bomStats?['componentWeightTon'] as num?)?.toDouble() ?? 0;
    final completedQty = (order['completedQuantity'] as num?)?.toDouble() ?? 0;
    // 生产数量：有 BOM 构件数据时按构件总件数展示
    String qtyText;
    if (componentQty > 0) {
      qtyText = componentQty == componentQty.roundToDouble()
          ? '${componentQty.toInt()} 件'
          : '${componentQty.toStringAsFixed(2)} 件';
    } else {
      qtyText = order['productQuantity']?.toString() ?? '-';
    }
    // 入库重量：已入库吨数 / 构件理论总重（吨）
    String weightText = '-';
    if (componentTon > 0) {
      final done = completedQty == completedQty.roundToDouble()
          ? completedQty.toInt().toString()
          : completedQty.toStringAsFixed(2);
      final total = componentTon == componentTon.roundToDouble()
          ? componentTon.toInt().toString()
          : componentTon.toStringAsFixed(2);
      weightText = '$done / $total 吨';
    }
    final items = [
      ('产品名称', order['productName']?.toString() ?? '-'),
      ('生产数量', qtyText),
      ('合同编号', order['contractNo']?.toString() ?? '-'),
      ('生产负责人', order['productionManagerName']?.toString() ?? '-'),
      ('入库重量', weightText),
      ('完成进度', '${order['completionRate'] ?? '0'}%'),
    ];
    return _infoGrid(items);
  }

  Widget _buildTimeInfo() {
    final order = _order!;
    final items = [
      ('创建时间', _fmt(order['createTime'])),
      ('开始生产', _fmt(order['actualStartDate'])),
      ('完成时间', _fmt(order['actualEndDate'])),
      ('要求完成日期', _fmt(order['deliveryDate'])),
    ];
    return _infoGrid(items);
  }

  /// 字段区：每行两组（label + value）紧凑排布，行高由内容决定，无格子留白
  Widget _infoGrid(List<(String, String)> items) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      final left = items[i];
      final right = i + 1 < items.length ? items[i + 1] : null;
      rows.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _infoField(left.$1, left.$2)),
              if (right != null) ...[const SizedBox(width: 12), Expanded(child: _infoField(right.$1, right.$2))],
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _infoField(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: kTextSecondary)),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: kTextPrimary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildRemarkCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '💬 备注',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: kTextPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _order!['remark'].toString(),
            style: const TextStyle(
              fontSize: 14,
              color: kTextPrimary,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  // ========== 快捷入口（领料/入库/构件，置于基本信息上方） ==========
  Widget _buildQuickEntries() {
    final entries = <({String icon, String label, VoidCallback onTap})>[];
    if (['3', '4'].contains(_status)) {
      entries.add((icon: '🧾', label: '领料申请', onTap: _goToRequisition));
      entries.add((icon: '📦', label: '构件入库', onTap: _goToInbound));
    }
    // 已审核(3) 也要能看构件：生产端不再手点「开始生产」，订单长期停在 3 是常态
    if (['3', '4', '5'].contains(_status)) {
      entries.add((icon: '🔩', label: '构件列表', onTap: _goToComponents));
    }
    if (entries.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: _buildEntryTile(
              entries[i].icon,
              entries[i].label,
              entries[i].onTap,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEntryTile(String icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        decoration: _glassDecoration(),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(icon, style: const TextStyle(fontSize: 20)),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: kTextPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEntryCard(String title, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: _glassDecoration(),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: kTextPrimary,
              ),
            ),
            const Text(
              '›',
              style: TextStyle(fontSize: 22, color: kTextTertiary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('📋', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          const Text(
            '订单不存在或已删除',
            style: TextStyle(fontSize: 14, color: kTextSecondary),
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: _loadDetail,
            child: const Text('重新加载', style: TextStyle(color: kInfoColor)),
          ),
        ],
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

  /// 时间统一显示为「年-月-日 时:分」（yyyy-MM-dd HH:mm）
  String _fmt(dynamic time) {
    if (time == null) return '-';
    final s = time.toString();
    if (s.length >= 16) return s.substring(0, 16).replaceAll('T', ' ');
    return s;
  }
}
