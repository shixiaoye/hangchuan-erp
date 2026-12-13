import 'package:flutter/material.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/production_api.dart';
import '../../../common/components/app_toast.dart';

/// BOM 详情（只读台账）
/// 提交审核 / 审核通过 / 驳回 / 发起采购申请已移至 PC 端，生产端只查看 BOM 内容与审核结果
class BomDetailPage extends StatefulWidget {
  final int id;

  const BomDetailPage({super.key, required this.id});

  @override
  State<BomDetailPage> createState() => _BomDetailPageState();
}

class _BomDetailPageState extends State<BomDetailPage> {
  Map<String, dynamic>? _bom;
  bool _loading = false;

  static const _statusNames = {
    '0': '草稿',
    '1': '待审核',
    '2': '已通过',
    '3': '已驳回',
  };

  String get _status => '${_bom?['status'] ?? ''}';

  String get _statusName => _statusNames[_status] ?? '未知';

  Color get _statusColor {
    switch (_status) {
      case '1':
        return kWarningColor;
      case '2':
        return kSuccessColor;
      case '3':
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

  Future<void> _loadDetail() async {
    setState(() => _loading = true);
    try {
      final res = await ProductionApi.getBom(widget.id);
      if (mounted && res.isSuccess && res.data != null) {
        setState(() => _bom = res.data);
      } else if (mounted && res.code == 401) {
        _toast('登录已过期，请重新登录');
      }
    } catch (e) {
      debugPrint('BOM详情-加载失败: $e');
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
            const NavBar(title: 'BOM详情'),
            Expanded(
              child: _loading && _bom == null
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : _bom == null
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
                                if (_bom!['remark'] != null &&
                                    _bom!['remark'].toString().isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  _buildRemarkCard(),
                                ],
                                if (_bom!['reviewerName'] != null &&
                                    _bom!['reviewerName'].toString().isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  _buildReviewCard(),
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
    final bom = _bom!;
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
                  bom['bomNo']?.toString() ?? 'BOM-${bom['id']}',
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
        ],
      ),
    );
  }

  // ========== 信息卡片 ==========
  Widget _buildInfoCard() {
    final bom = _bom!;
    final items = [
      ('生产订单', bom['productionOrderNo']?.toString() ?? '-'),
      ('工程名称', bom['projectName']?.toString() ?? '-'),
      ('来源文件', bom['sourceFiles']?.toString() ?? '-'),
      ('技术员', bom['technicianName']?.toString() ?? '-'),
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
          _infoGrid(items),
        ],
      ),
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
          const Text('💬 备注', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
          const SizedBox(height: 12),
          Text(
            _bom!['remark'].toString(),
            style: const TextStyle(fontSize: 14, color: kTextPrimary, height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewCard() {
    final bom = _bom!;
    final items = [
      ('审核人', bom['reviewerName']?.toString() ?? '-'),
      ('审核时间', _fmt(bom['reviewTime'])),
      if (bom['reviewRemark'] != null && bom['reviewRemark'].toString().isNotEmpty)
        ('审核意见', bom['reviewRemark'].toString()),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('✅ 审核信息', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
          const SizedBox(height: 12),
          _infoGrid(items),
        ],
      ),
    );
  }

  Widget _infoGrid(List<(String, String)> items) {
    return GridView.count(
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
      ],
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('📦', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          const Text('BOM不存在或已删除', style: TextStyle(fontSize: 14, color: kTextSecondary)),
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

  String _fmt(dynamic time) {
    if (time == null) return '-';
    final s = time.toString();
    if (s.length >= 19) return s.substring(0, 19).replaceAll('T', ' ');
    return s;
  }
}
