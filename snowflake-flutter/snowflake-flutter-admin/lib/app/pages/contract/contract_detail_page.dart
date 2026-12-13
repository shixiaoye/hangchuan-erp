import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/empty_state.dart';
import '../../providers/contract_provider.dart';
import '../../models/contract.dart';

class ContractDetailPage extends StatefulWidget {
  final int contractId;

  const ContractDetailPage({super.key, required this.contractId});

  @override
  State<ContractDetailPage> createState() => _ContractDetailPageState();
}

class _ContractDetailPageState extends State<ContractDetailPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ContractProvider>().loadDetail(widget.contractId);
    });
  }

  // ===== 状态徽章 =====

  Color _statusColor(int status) {
    switch (status) {
      case 0: return const Color(0xFFFF9500);
      case 1: return const Color(0xFF34C759);
      case 2: return const Color(0xFFFF3B30);
      case 3: return const Color(0xFF8E8E93);
      default: return const Color(0xFF8E8E93);
    }
  }

  Color _statusBg(int status) {
    switch (status) {
      case 0: return const Color(0xFFFF9500).withValues(alpha: 0.12);
      case 1: return const Color(0xFF34C759).withValues(alpha: 0.12);
      case 2: return const Color(0xFFFF3B30).withValues(alpha: 0.12);
      case 3: return const Color(0xFF8E8E93).withValues(alpha: 0.12);
      default: return const Color(0xFF8E8E93).withValues(alpha: 0.12);
    }
  }

  // ===== 工具方法 =====

  Future<void> _makePhoneCall(String phone) async {
    if (phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  String _formatDate(String? time) {
    if (time == null || time.isEmpty) return '--';
    try {
      final dt = DateTime.parse(time).toLocal();
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return time.length >= 10 ? time.substring(0, 10) : time;
    }
  }

  String _formatAmount(double? amount) {
    if (amount == null) return '金额待定';
    return '¥${amount.toStringAsFixed(2)}';
  }

  /// 金额转中文大写
  String _convertToChinese(double? money) {
    if (money == null || money.isNaN) return '';
    if (money == 0) return '零元整';

    const cnNums = ['零', '壹', '贰', '叁', '肆', '伍', '陆', '柒', '捌', '玖'];
    const cnIntRadice = ['', '拾', '佰', '仟'];
    const cnIntUnits = ['', '万', '亿', '兆'];
    const cnDecUnits = ['角', '分'];
    const cnInteger = '整';
    const cnIntLast = '元';

    final parts = money.toStringAsFixed(2).split('.');
    int integerNum = int.parse(parts[0]);
    final decimalPart = parts[1];

    String result = '';

    if (integerNum > 0) {
      int zeroCount = 0;
      int unitIndex = 0;
      while (integerNum > 0 && unitIndex < cnIntUnits.length) {
        int unitVal = integerNum % 10000;
        if (unitVal != 0) {
          String unitStr = '';
          for (int j = 0; j < cnIntRadice.length && unitVal > 0; j++) {
            int digit = unitVal % 10;
            if (digit == 0) {
              zeroCount++;
            } else {
              if (zeroCount > 0) unitStr = cnNums[0] + unitStr;
              unitStr = cnNums[digit] + cnIntRadice[j] + unitStr;
              zeroCount = 0;
            }
            unitVal ~/= 10;
          }
          result = unitStr + cnIntUnits[unitIndex] + result;
        }
        integerNum ~/= 10000;
        unitIndex++;
      }
      result += cnIntLast;
    } else {
      result = cnNums[0] + cnIntLast;
    }

    if (decimalPart.isNotEmpty) {
      for (int i = 0; i < decimalPart.length && i < 2; i++) {
        int digit = int.parse(decimalPart[i]);
        if (digit != 0) result += cnNums[digit] + cnDecUnits[i];
      }
    }

    if (!result.contains('角') && !result.contains('分')) {
      result += cnInteger;
    }

    return result;
  }

  void _previewFile(ContractFile file) async {
    final uri = Uri.parse(file.filePath);
    final ext = file.fileName.split('.').last.toLowerCase();
    const imageExts = ['jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp'];
    if (imageExts.contains(ext)) {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return;
    }
    // 其他文件类型：用系统浏览器打开
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  // ===== Build =====

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(title: '合同详情'),
      ),
      body: Consumer<ContractProvider>(
        builder: (context, provider, _) {
          final contract = provider.currentContract;
          if (provider.loading && contract == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (contract == null) {
            return const EmptyState(message: '合同不存在');
          }
          return _buildBody(contract);
        },
      ),
    );
  }

  Widget _buildBody(Contract contract) {
    final amountChinese = _convertToChinese(contract.amount);

    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 10, left: 16, right: 16, bottom: 100),
      child: Column(
        children: [
          // ===== 基本信息卡片 =====
          _buildGlassCard(
            padding: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 头部：合同名 + 公司名 + 状态
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            contract.contractName ?? '未命名合同',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1C1C1E),
                              height: 1.4,
                            ),
                          ),
                          if ((contract.companyName ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  const Text('\u{1F3E2}',
                                      style: TextStyle(fontSize: 16)),
                                  const SizedBox(width: 6),
                                  Text(
                                    contract.companyName!,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: Color(0xFF8E8E93),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: _statusBg(contract.status),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        contract.statusLabel,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: _statusColor(contract.status),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // 信息列表
                _buildInfoItem(
                  '\u{1F464}',
                  const Color(0xFF007AFF).withValues(alpha: 0.1),
                  '联系人',
                  contract.contactName ?? '--',
                ),
                const SizedBox(height: 12),
                _buildInfoItem(
                  '\u{1F4F1}',
                  const Color(0xFF34C759).withValues(alpha: 0.1),
                  '联系电话',
                  contract.contactMobile ?? '--',
                  onTap: contract.contactMobile != null &&
                          contract.contactMobile!.isNotEmpty
                      ? () => _makePhoneCall(contract.contactMobile!)
                      : null,
                ),
                const SizedBox(height: 12),
                _buildAmountItem(contract.amount, amountChinese),
                const SizedBox(height: 12),
                _buildInfoItem(
                  '\u{1F4C5}',
                  const Color(0xFF5856D6).withValues(alpha: 0.1),
                  '签约日期',
                  contract.contractDate != null
                      ? _formatDate(contract.contractDate)
                      : '--',
                ),
                const SizedBox(height: 12),
                _buildInfoItem(
                  '\u{1F4C8}',
                  const Color(0xFF5AC8FA).withValues(alpha: 0.1),
                  '跟进员工',
                  contract.followUserName ?? '--',
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ===== 合同文件卡片 =====
          _buildGlassCard(
            padding: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 标题
                Row(
                  children: [
                    const Text('\u{1F4C4}',
                        style: TextStyle(fontSize: 20)),
                    const SizedBox(width: 8),
                    Text(
                      '合同文件 (${contract.files.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1C1C1E),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (contract.files.isNotEmpty)
                  ...contract.files.map(
                    (file) => Padding(
                      padding: EdgeInsets.only(
                          bottom: file != contract.files.last ? 8 : 0),
                      child: _buildFileItem(file),
                    ),
                  )
                else
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        '暂无合同文件',
                        style: TextStyle(
                          fontSize: 14,
                          color: Color(0xFF8E8E93),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // ===== 备注卡片 =====
          if ((contract.remark ?? '').isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildGlassCard(
              padding: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '备注信息',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C1C1E),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    contract.remark!,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF5E5E5E),
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ===== 玻璃卡片容器 =====

  Widget _buildGlassCard({
    required Widget child,
    double padding = 16,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.8),
          width: 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 32,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }

  // ===== 信息行 =====

  Widget _buildInfoItem(
    String icon,
    Color bgColor,
    String label,
    String value, {
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        children: [
          // 图标方框
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Center(
              child: Text(icon, style: const TextStyle(fontSize: 20)),
            ),
          ),
          const SizedBox(width: 12),
          // 标签和值
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF8E8E93),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: onTap != null
                        ? const Color(0xFF007AFF)
                        : const Color(0xFF1C1C1E),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===== 金额行（含中文大写） =====

  Widget _buildAmountItem(double? amount, String amountChinese) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0xFFFF9500).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Center(
            child: Text('\u{1F4B0}', style: TextStyle(fontSize: 20)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '合同金额',
                style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
              ),
              const SizedBox(height: 2),
              Text(
                _formatAmount(amount),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFFF9500),
                ),
              ),
              if (amountChinese.isNotEmpty) ...[
                const SizedBox(height: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFFF5E6), Color(0xFFFFF9F0)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Text(
                    amountChinese,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFFFF9500),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ===== 文件项 =====

  Widget _buildFileItem(ContractFile file) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F7).withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          // 文件图标
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              gradient: LinearGradient(
                colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: const Center(
              child: Text('\u{1F4C4}',
                  style: TextStyle(fontSize: 20, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 12),
          // 文件名
          Expanded(
            child: Text(
              file.fileName,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: Color(0xFF1C1C1E),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // 操作按钮
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildActionButton(
                '\u{1F441}\u{FE0F}',
                const Color(0xFF007AFF).withValues(alpha: 0.1),
                () => _previewFile(file),
              ),
              const SizedBox(width: 8),
              _buildActionButton(
                '\u{2B07}\u{FE0F}',
                const Color(0xFF34C759).withValues(alpha: 0.1),
                () => _previewFile(file),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(String icon, Color bgColor, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(icon, style: const TextStyle(fontSize: 16)),
          ],
        ),
      ),
    );
  }

}
