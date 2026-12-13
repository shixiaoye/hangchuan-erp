import 'package:flutter/material.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/production_api.dart';
import '../../../common/components/app_toast.dart';

/// 构件详情（只读台账 + 返工登记）
/// 生产端不再手动推进阶段：构件状态由系统自动置位（构件入库入满支数→已入库，出库→已出库）
class ComponentDetailPage extends StatefulWidget {
  final int id;

  const ComponentDetailPage({super.key, required this.id});

  @override
  State<ComponentDetailPage> createState() => _ComponentDetailPageState();
}

class _ComponentDetailPageState extends State<ComponentDetailPage> {
  Map<String, dynamic>? _detail;
  final List<Map<String, dynamic>> _history = [];
  bool _loading = false;
  bool _submitting = false;

  final TextEditingController _reworkRemarkCtrl = TextEditingController();

  static const _statusNames = {
    'PENDING': '待生产',
    'CUTTING': '切割中',
    'ASSEMBLING': '拼装',
    'WELDING': '焊接',
    'PAINTING': '涂装',
    'WAREHOUSED': '已入库',
    'SHIPPED': '已出库',
    'REWORK': '返工',
  };

  static const _reworkable = ['CUTTING', 'ASSEMBLING', 'WELDING', 'PAINTING', 'WAREHOUSED'];

  String get _curStatus => _detail?['constructionStatus']?.toString() ?? '';

  String get _statusName => _statusNames[_curStatus] ?? (_curStatus.isEmpty ? '未知' : _curStatus);

  bool get _canRework => _reworkable.contains(_curStatus);

  Color get _statusColor {
    switch (_curStatus) {
      case 'CUTTING':
        return kWarningColor;
      case 'ASSEMBLING':
        return kInfoColor;
      case 'WELDING':
        return kPurpleColor;
      case 'PAINTING':
        return const Color(0xFFFF2D55);
      case 'WAREHOUSED':
        return kSuccessColor;
      case 'SHIPPED':
        return kInfoColor;
      case 'REWORK':
        return kErrorColor;
      default:
        return kTextTertiary;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  @override
  void dispose() {
    _reworkRemarkCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() => _loading = true);
    try {
      final res = await ProductionApi.componentDetail(widget.id);
      if (mounted && res.isSuccess && res.data != null) {
        final data = res.data!;
        setState(() {
          _detail = (data['detail'] as Map<String, dynamic>?) ?? data;
          _history.clear();
          _history.addAll(
            (data['history'] as List<dynamic>? ?? [])
                .map((e) => e as Map<String, dynamic>),
          );
        });
      } else if (mounted && res.code == 401) {
        _toast('登录已过期，请重新登录');
      }
    } catch (e) {
      debugPrint('构件详情-加载失败: $e');
      if (mounted) _toast('加载失败');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ========== 操作 ==========

  Future<void> _handleRework() async {
    if (_submitting) return;
    final remark = _reworkRemarkCtrl.text.trim();
    if (remark.isEmpty) {
      _toast('请填写返工原因');
      return;
    }
    setState(() => _submitting = true);
    try {
      final res = await ProductionApi.reworkComponent(widget.id, remark: remark);
      if (mounted) {
        if (res.isSuccess) {
          _toast('返工登记成功');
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

  void _showReworkModal() {
    _reworkRemarkCtrl.clear();
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('返工登记', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        content: TextField(
          controller: _reworkRemarkCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: '请填写返工原因（必填）',
            hintStyle: TextStyle(fontSize: 14, color: kTextTertiary),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消', style: TextStyle(color: kTextSecondary)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _handleRework();
            },
            child: Text(
              _submitting ? '提交中...' : '确认返工',
              style: const TextStyle(color: kErrorColor),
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
            const NavBar(title: '构件详情'),
            Expanded(
              child: _loading && _detail == null
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : _detail == null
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
                                _buildInfoCard(),
                                if (_history.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  _buildHistoryCard(),
                                ],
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

  // ========== 状态卡片 ==========
  Widget _buildStatusCard() {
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
                  _detail!['productName']?.toString() ?? '构件-${_detail!['id']}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kTextPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: _statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _statusName,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _statusColor),
                ),
              ),
            ],
          ),
          if (_canRework) ...[
            const SizedBox(height: 16),
            _outlineDangerButton('返工登记', _showReworkModal),
          ],
        ],
      ),
    );
  }

  Widget _outlineDangerButton(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: _submitting ? null : onTap,
      child: Container(
        height: 40,
        decoration: BoxDecoration(
          color: kErrorColor.withOpacity(0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kErrorColor, width: 1),
        ),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kErrorColor),
          ),
        ),
      ),
    );
  }

  // ========== 基本信息 ==========
  Widget _buildInfoCard() {
    final d = _detail!;
    final items = [
      ('构件编号', d['materialCode']?.toString() ?? d['qrCode']?.toString() ?? '-'),
      ('规格型号', d['specification']?.toString() ?? '-'),
      ('数量', d['quantity']?.toString() ?? '1'),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('📋 基本信息', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 16,
            childAspectRatio: 2.2,
            children: [
              for (final (label, value) in items)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(label, style: const TextStyle(fontSize: 12, color: kTextSecondary)),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: kTextPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              // 返工次数
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('返工次数', style: TextStyle(fontSize: 12, color: kTextSecondary)),
                  const SizedBox(height: 2),
                  Text(
                    '${(d['reworkCount'] as num?)?.toInt() ?? 0}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: kErrorColor),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ========== 流转历史 ==========
  Widget _buildHistoryCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('📜 流转历史', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
          const SizedBox(height: 12),
          for (var i = 0; i < _history.length; i++) _buildHistoryItem(_history[i], i),
        ],
      ),
    );
  }

  Widget _buildHistoryItem(Map<String, dynamic> item, int index) {
    final isFirst = index == 0;
    final from = item['fromStatus']?.toString() ?? '';
    final to = item['toStatus']?.toString() ?? '';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 时间线
          SizedBox(
            width: 20,
            child: Column(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isFirst ? kPurpleColor : kTextTertiary,
                    border: Border.all(color: kBackgroundColor, width: 2),
                    boxShadow: isFirst
                        ? [BoxShadow(color: kPurpleColor.withOpacity(0.2), blurRadius: 0, spreadRadius: 2)]
                        : null,
                  ),
                ),
                if (index < _history.length - 1)
                  Expanded(
                    child: Container(width: 2, color: kDividerColor),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // 内容
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${_statusNames[from] ?? (from.isEmpty ? '开始' : from)} → ${_statusNames[to] ?? to}',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: kTextPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _fmtTime(item['operateTime']),
                        style: const TextStyle(fontSize: 11, color: kTextSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '操作人: ${item['operatorName']?.toString() ?? '-'}',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary),
                  ),
                  if (item['remark'] != null && item['remark'].toString().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item['remark'].toString(),
                      style: const TextStyle(fontSize: 12, color: kPurpleColor),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('🔩', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          const Text('构件不存在或已删除', style: TextStyle(fontSize: 14, color: kTextSecondary)),
          const SizedBox(height: 16),
          TextButton(onPressed: _loadDetail, child: const Text('重新加载', style: TextStyle(color: kInfoColor))),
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
        BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
      ],
    );
  }

  String _fmtTime(dynamic time) {
    if (time == null) return '-';
    final s = time.toString();
    if (s.length >= 16) return s.substring(5, 16).replaceAll('T', ' ');
    return s;
  }
}
