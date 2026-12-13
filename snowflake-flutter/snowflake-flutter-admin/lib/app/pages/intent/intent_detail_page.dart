import 'package:flutter/material.dart' hide Intent;
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/theme/app_text_styles.dart';
import '../../../common/components/nav_bar.dart';
import '../../providers/intent_provider.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  Future<void> _loadData() async {
    final provider = context.read<IntentProvider>();
    await provider.loadIntents();
    if (mounted) {
      setState(() {
        _intent =
            provider.intents.where((e) => e.id == widget.intentId).firstOrNull;
      });
    }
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
      body: _intent == null
          ? const Center(child: CircularProgressIndicator())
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
                            // 成交概率
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: kPrimaryColor.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${_intent!.probability}%',
                                style: const TextStyle(
                                  color: kPrimaryColor,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildRow('客户名称', _intent!.customerName ?? '-'),
                        _buildRow('意向阶段', _intent!.stage ?? '-'),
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

                  // 成交概率进度条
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
                        const Text('成交概率', style: AppTextStyles.cardTitle),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: _intent!.probability / 100,
                            backgroundColor: const Color(0xFFF2F2F7),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                                kPrimaryColor),
                            minHeight: 10,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            '${_intent!.probability}%',
                            style: const TextStyle(
                              color: kPrimaryColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildStageIndicator(_intent!.stage ?? ''),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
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

  Widget _buildStageIndicator(String stage) {
    final stages = ['初步接触', '需求分析', '方案报价', '商务谈判', '成交'];
    final currentIndex = stages.indexOf(stage);
    if (currentIndex < 0) return const SizedBox.shrink();

    return Row(
      children: List.generate(stages.length, (index) {
        final isActive = index <= currentIndex;
        return Expanded(
          child: Column(
            children: [
              Container(
                height: 4,
                color: isActive ? kPrimaryColor : const Color(0xFFE5E5EA),
              ),
              const SizedBox(height: 4),
              Text(
                stages[index],
                style: TextStyle(
                  fontSize: 10,
                  color: isActive ? kPrimaryColor : kTextTertiary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      }),
    );
  }
}
