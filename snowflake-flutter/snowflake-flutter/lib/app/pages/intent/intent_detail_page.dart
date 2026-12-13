import 'package:flutter/material.dart' hide Intent;
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/theme/app_text_styles.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/empty_state.dart';
import '../../api/intent_api.dart';
import '../../models/intent.dart';
import '../../../common/utils/date_utils.dart';

class IntentDetailPage extends StatefulWidget {
  final int intentId;

  const IntentDetailPage({super.key, required this.intentId});

  @override
  State<IntentDetailPage> createState() => _IntentDetailPageState();
}

class _IntentDetailPageState extends State<IntentDetailPage> {
  Intent? _intent;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    // 使用单条详情接口，避免依赖列表分页/筛选导致查不到时页面卡死
    final res = await IntentApi.detail(widget.intentId);
    if (!mounted) return;

    setState(() {
      _loading = false;
      if (res.isSuccess && res.data != null) {
        _intent = Intent.fromJson(res.data!);
      } else {
        _intent = null;
        _error = res.msg ?? '意向单加载失败';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(
          title: '意向详情',
          actions: [
            IconButton(
              icon: const Icon(Icons.edit_outlined, color: kPrimaryColor, size: 22),
              onPressed: () async {
                final updated = await context.push<bool>('/intent/edit/${widget.intentId}');
                if (updated == true && mounted) {
                  _loadData();
                }
              },
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _intent == null
              ? EmptyState(
                  message: _error ?? '意向单不存在',
                  icon: Icons.cloud_off_outlined,
                  onRetry: _loadData,
                )
              : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // 意向信息
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                  _intent!.productName ?? '意向产品',
                                  style: AppTextStyles.cardTitle),
                            ),
                            // 状态
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: kPrimaryColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                _intent!.statusName,
                                style: const TextStyle(
                                  color: kPrimaryColor,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildRow('客户名称', _intent!.customerName ?? '-'),
                        _buildRow('意向状态', _intent!.statusName),
                        _buildRow('处理人', _intent!.handler ?? '-'),
                        _buildRow('创建时间', formatDateTime(_intent!.createTime)),
                      ],
                    ),
                  ),

                  if (_intent!.remark != null &&
                      _intent!.remark!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('备注', style: AppTextStyles.cardTitle),
                          const SizedBox(height: 8),
                          Text(_intent!.remark!,
                              style: AppTextStyles.bodyText),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  // 时间节点
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('时间节点', style: AppTextStyles.cardTitle),
                        const SizedBox(height: 12),
                        _buildRow('预计成交', _formatDay(_intent!.expectedDate)),
                        _buildRow('截止日期', _formatDay(_intent!.deadline)),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),
                  _buildContractAction(),
                ],
              ),
            ),
    );
  }

  /// 待补合同 → 补录合同；已转合同 → 查看合同（与列表页动作保持一致）
  Widget _buildContractAction() {
    final intent = _intent!;
    if (intent.status == '0') {
      return SizedBox(
        width: double.infinity,
        height: 48,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFFF9500),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () async {
            final followId = intent.followId ?? 0;
            final url = '/contract/create?intentId=${intent.id}'
                '${followId > 0 ? '&followId=$followId' : ''}';
            await context.push(url);
            // 返回后重新拉取，补录成功则状态变为已转合同
            if (mounted) _loadData();
          },
          icon: const Icon(Icons.description_outlined, size: 18),
          label: const Text('补录合同'),
        ),
      );
    }
    final contractId = intent.contractId ?? 0;
    if (intent.status == '1' && contractId > 0) {
      return SizedBox(
        width: double.infinity,
        height: 48,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: kPrimaryColor,
            side: BorderSide(color: kPrimaryColor.withValues(alpha: 0.4)),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () async {
            await context.push('/contract/$contractId');
            if (mounted) _loadData();
          },
          icon: const Icon(Icons.article_outlined, size: 18),
          label: const Text('查看合同'),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(label, style: AppTextStyles.bodySecondary),
          ),
          Expanded(
            child: Text(value, style: AppTextStyles.bodyText),
          ),
        ],
      ),
    );
  }

  String _formatDay(String? date) {
    if (date == null || date.isEmpty) return '-';
    return date.length >= 10 ? date.substring(0, 10) : date;
  }
}
