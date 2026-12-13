import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:file_picker/file_picker.dart';
import '../../../common/api/upload_api.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/empty_state.dart';
import '../../providers/contract_provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/contract.dart';
import '../../api/contract_api.dart';
import '../../../common/components/app_toast.dart';

class ContractDetailPage extends StatefulWidget {
  final int contractId;

  const ContractDetailPage({super.key, required this.contractId});

  @override
  State<ContractDetailPage> createState() => _ContractDetailPageState();
}

class _ContractDetailPageState extends State<ContractDetailPage> {
  // 收款流水
  List<dynamic> _payments = [];
  bool _paymentsLoading = false;

  // 附件上传
  bool _uploadingFile = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ContractProvider>().loadDetail(widget.contractId);
    });
    _loadPayments();
  }

  /// 加载收款流水
  Future<void> _loadPayments() async {
    setState(() => _paymentsLoading = true);
    final resp = await ContractApi.payments(widget.contractId);
    if (!mounted) return;
    setState(() {
      _payments = resp.data ?? [];
      _paymentsLoading = false;
    });
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg, duration: const Duration(seconds: 2));
  }

  /// 选文件 → 上传 OSS → 绑定到当前合同 → 刷新详情
  Future<void> _pickAndUploadFile() async {
    final FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.single;
    final path = picked.path;
    if (path == null) {
      _toast('无法读取所选文件');
      return;
    }

    setState(() => _uploadingFile = true);
    try {
      final cdnUrl =
          await UploadApi.uploadFile(File(path), fileName: picked.name);
      if (cdnUrl == null) {
        _toast('文件上传失败，请重试');
        return;
      }
      final res = await ContractApi.uploadFile(widget.contractId, {
        'fileName': picked.name,
        'filePath': cdnUrl,
      });
      if (!mounted) return;
      if (res.isSuccess) {
        _toast('文件上传成功');
        await context
            .read<ContractProvider>()
            .loadDetail(widget.contractId);
      } else {
        _toast(res.msg ?? '文件绑定失败');
      }
    } catch (e) {
      _toast('上传出错：$e');
    } finally {
      if (mounted) setState(() => _uploadingFile = false);
    }
  }

  // ===== 状态徽章 =====

  Color _statusColor(int status) {
    switch (status) {
      case 0:
        return const Color(0xFFFF9500);
      case 1:
        return const Color(0xFF34C759);
      case 2:
        return const Color(0xFFFF3B30);
      case 3:
        return const Color(0xFF8E8E93);
      default:
        return const Color(0xFF8E8E93);
    }
  }

  Color _statusBg(int status) {
    switch (status) {
      case 0:
        return const Color(0xFFFF9500).withValues(alpha: 0.12);
      case 1:
        return const Color(0xFF34C759).withValues(alpha: 0.12);
      case 2:
        return const Color(0xFFFF3B30).withValues(alpha: 0.12);
      case 3:
        return const Color(0xFF8E8E93).withValues(alpha: 0.12);
      default:
        return const Color(0xFF8E8E93).withValues(alpha: 0.12);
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

  // ===== 删除合同 =====

  /// 删除合同（已生效为终态不可删除，需二次确认）
  Future<void> _confirmDeleteContract() async {
    final contract = context.read<ContractProvider>().currentContract;
    if (contract == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除合同'),
        content: Text('确认删除「${contract.contractName ?? '该合同'}」？删除后列表中不再显示。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除',
                style: TextStyle(color: Color(0xFFFF3B30))),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final res = await ContractApi.delete(widget.contractId);
    if (!mounted) return;
    AppToast.show(context, res.isSuccess ? '合同已删除' : (res.msg ?? '删除失败，请重试'));
    if (res.isSuccess && context.canPop()) context.pop();
  }

  // ===== Build =====

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(
          title: '合同详情',
          actions: [
            Consumer<ContractProvider>(
              builder: (context, provider, _) {
                final contract = provider.currentContract;
                // 已生效为终态，不提供删除
                if (contract == null || contract.status == 1) {
                  return const SizedBox.shrink();
                }
                return PopupMenuButton<String>(
                  icon: const Icon(Icons.more_horiz, color: Color(0xFF007AFF)),
                  onSelected: (value) {
                    if (value == 'delete') _confirmDeleteContract();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline,
                              size: 18, color: Color(0xFFFF3B30)),
                          SizedBox(width: 8),
                          Text('删除合同',
                              style: TextStyle(color: Color(0xFFFF3B30))),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
      body: Consumer<ContractProvider>(
        builder: (context, provider, _) {
          final contract = provider.currentContract;
          if (provider.loading && contract == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (contract == null) {
            final error = provider.detailError;
            return EmptyState(
              message: error ?? '合同不存在',
              icon: error != null
                  ? Icons.cloud_off_outlined
                  : Icons.inbox_outlined,
              onRetry: error != null
                  ? () => context
                      .read<ContractProvider>()
                      .loadDetail(widget.contractId)
                  : null,
            );
          }
          return _buildBody(contract);
        },
      ),
      // 底部操作：待审核且有权限 → 审核；其它可编辑状态 → 编辑
      bottomNavigationBar: Consumer2<ContractProvider, AuthProvider>(
        builder: (context, provider, auth, _) {
          final contract = provider.currentContract;
          if (contract == null) return const SizedBox.shrink();
          if (contract.status == 0 && auth.isReviewer) {
            return _buildReviewBar();
          }
          // 已生效为终态，不可再编辑
          if (contract.status == 1) return const SizedBox.shrink();
          return _buildBottomEditBar(contract);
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
                // 收款进度：已收 / 未收（有金额才展示）
                if ((contract.amount ?? 0) > 0) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF34C759).withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildPayProgressItem('已收',
                              contract.paidAmount, const Color(0xFF34C759)),
                        ),
                        Container(
                            width: 1,
                            height: 28,
                            color: const Color(0xFFE5E5EA)),
                        Expanded(
                          child: _buildPayProgressItem('未收',
                              contract.unpaidAmount, const Color(0xFFFF9500)),
                        ),
                      ],
                    ),
                  ),
                ],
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

          // ===== 收款记录卡片 =====
          _buildPaymentCard(contract),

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
                    const Text('\u{1F4C4}', style: TextStyle(fontSize: 20)),
                    const SizedBox(width: 8),
                    Text(
                      '合同文件 (${contract.files.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1C1C1E),
                      ),
                    ),
                    const Spacer(),
                    // 详情页直接补附件（以前只能绕去编辑页上传）
                    GestureDetector(
                      onTap: _uploadingFile ? null : _pickAndUploadFile,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0x1A007AFF),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: _uploadingFile
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Color(0xFF007AFF)),
                              )
                            : const Text(
                                '上传',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF007AFF),
                                ),
                              ),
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

  // ===== 收款记录 =====

  String _payMethodLabel(String? m) {
    switch (m) {
      case '1':
        return '对公转账';
      case '2':
        return '现金';
      case '3':
        return '承兑汇票';
      case '4':
        return '其他';
      default:
        return (m ?? '').isEmpty ? '未注明' : m!;
    }
  }

  Widget _buildPayProgressItem(String label, double value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
        const SizedBox(height: 2),
        Text('¥${value.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: color,
            )),
      ],
    );
  }

  /// 收款记录卡片（已生效合同可登记收款）
  Widget _buildPaymentCard(Contract contract) {
    return _buildGlassCard(
      padding: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('\u{1F4B5}', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '收款记录 (${_payments.length})',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1C1C1E),
                  ),
                ),
              ),
              // 仅已生效合同可登记收款
              if (contract.status == 1 && (contract.amount ?? 0) > 0)
                GestureDetector(
                  onTap: _showAddPaymentSheet,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF34C759),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Text(
                      '+ 登记收款',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_paymentsLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_payments.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  '暂无收款记录',
                  style: TextStyle(fontSize: 14, color: Color(0xFF8E8E93)),
                ),
              ),
            )
          else
            ..._payments.asMap().entries.map((entry) {
              final p = entry.value as Map<String, dynamic>;
              return Padding(
                padding: EdgeInsets.only(
                    bottom: entry.key != _payments.length - 1 ? 12 : 0),
                child: _buildPaymentItem(p, contract),
              );
            }),
        ],
      ),
    );
  }

  /// 单条收款记录行
  Widget _buildPaymentItem(Map<String, dynamic> p, Contract contract) {
    final dateStr = (p['payDate'] as String?) ?? '';
    final date = dateStr.length >= 10 ? dateStr.substring(0, 10) : dateStr;
    final amount = (p['amount'] as num?)?.toDouble() ?? 0;
    final remark = (p['remark'] as String?) ?? '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF34C759).withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '¥${amount.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1C1C1E),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$date · ${_payMethodLabel(p['payMethod'] as String?)}${remark.isNotEmpty ? ' · $remark' : ''}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF8E8E93),
                  ),
                ),
              ],
            ),
          ),
          // 删除（仅已生效合同可维护）
          if (contract.status == 1)
            GestureDetector(
              onTap: () => _confirmDeletePayment(p),
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: Icon(Icons.delete_outline,
                    size: 20, color: Color(0xFFFF3B30)),
              ),
            ),
        ],
      ),
    );
  }

  /// 删除收款确认
  void _confirmDeletePayment(Map<String, dynamic> p) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除收款记录'),
        content: Text(
            '确定删除 ¥${(p['amount'] as num?)?.toDouble() ?? 0} 这笔收款吗？删除后合同已收金额将同步重算。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final resp =
                  await ContractApi.deletePayment(p['id'] as int? ?? 0);
              if (!mounted) return;
              if (resp.isSuccess) {
                AppToast.show(context, '收款记录已删除', type: AppToastType.success);
                _loadPayments();
                context.read<ContractProvider>().loadDetail(widget.contractId);
              } else {
                AppToast.show(context, '删除失败: ${resp.msg ?? '未知错误'}', type: AppToastType.error);
              }
            },
            child: const Text('删除', style: TextStyle(color: Color(0xFFFF3B30))),
          ),
        ],
      ),
    );
  }

  /// 登记收款（底部弹层，字段与按钮样式对齐全局表单弹层）
  void _showAddPaymentSheet() {
    final amountCtrl = TextEditingController();
    DateTime payDate = DateTime.now();
    String payMethod = '1';
    final remarkCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;
    String amountChinese = '';

    const methodOptions = [
      {'value': '1', 'name': '对公转账'},
      {'value': '2', 'name': '现金'},
      {'value': '3', 'name': '承兑汇票'},
      {'value': '4', 'name': '其他'},
    ];

    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> pickDate() async {
            final picked = await showDatePicker(
              context: ctx,
              initialDate: payDate,
              firstDate: DateTime(2020),
              lastDate: DateTime.now().add(const Duration(days: 1)),
            );
            if (picked != null && ctx.mounted) {
              setSheetState(() => payDate = picked);
            }
          }

          Future<void> submit() async {
            if (!(formKey.currentState?.validate() ?? false)) return;
            setSheetState(() => saving = true);
            final dateStr =
                '${payDate.year}-${payDate.month.toString().padLeft(2, '0')}-${payDate.day.toString().padLeft(2, '0')}';
            final resp = await ContractApi.createPayment(widget.contractId, {
              'amount': double.parse(amountCtrl.text.trim()),
              'payDate': dateStr,
              'payMethod': payMethod,
              'remark': remarkCtrl.text.trim(),
            });
            if (!ctx.mounted) return;
            if (resp.isSuccess) {
              Navigator.pop(ctx, true);
              if (!mounted) return;
              AppToast.show(context, '收款登记成功',
                  type: AppToastType.success);
              _loadPayments();
              context.read<ContractProvider>().loadDetail(widget.contractId);
            } else {
              setSheetState(() => saving = false);
              AppToast.show(ctx, resp.msg ?? '登记失败，请重试',
                  type: AppToastType.error);
            }
          }

          Widget label(String text) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(text,
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFF8E8E93))),
              );

          OutlineInputBorder softBorder() => OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              );

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text('登记收款',
                              style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600)),
                        ),
                        IconButton(
                          onPressed:
                              saving ? null : () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    label('收款金额（元）'),
                    TextFormField(
                      controller: amountCtrl,
                      enabled: !saving,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      // 输入即换算大写金额，与合同编辑页保持一致
                      onChanged: (v) {
                        final n = double.tryParse(v.trim());
                        final cn =
                            (n != null && n > 0) ? _convertToChinese(n) : '';
                        if (cn != amountChinese) {
                          setSheetState(() => amountChinese = cn);
                        }
                      },
                      style: const TextStyle(
                          fontSize: 15, color: Color(0xFF3C3C43)),
                      decoration: InputDecoration(
                        hintText: '请输入本次收款金额',
                        hintStyle: const TextStyle(
                            fontSize: 15, color: Color(0xFFC7C7CC)),
                        prefixText: '¥ ',
                        filled: true,
                        fillColor: const Color(0xFFF2F2F7),
                        border: softBorder(),
                        enabledBorder: softBorder(),
                        focusedBorder: softBorder(),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 14),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return '请输入金额';
                        final n = double.tryParse(v.trim());
                        if (n == null || n <= 0) return '金额必须大于 0';
                        return null;
                      },
                    ),
                    if (amountChinese.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: const Color(0xFF007AFF)
                                .withValues(alpha: 0.08),
                          ),
                          child: Text(
                            '大写：$amountChinese',
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF5E5E5E)),
                          ),
                        ),
                      ),
                    const SizedBox(height: 14),
                    label('收款日期'),
                    GestureDetector(
                      onTap: saving ? null : pickDate,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF2F2F7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${payDate.year}-${payDate.month.toString().padLeft(2, '0')}-${payDate.day.toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                    fontSize: 15, color: Color(0xFF3C3C43)),
                              ),
                            ),
                            const Icon(Icons.calendar_today_outlined,
                                size: 18, color: Color(0xFF8E8E93)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    label('收款方式'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: methodOptions.map((opt) {
                        final value = opt['value'] as String;
                        final selected = payMethod == value;
                        return GestureDetector(
                          onTap: saving
                              ? null
                              : () => setSheetState(() => payMethod = value),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFF007AFF)
                                      .withValues(alpha: 0.12)
                                  : const Color(0xFFF2F2F7),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: selected
                                    ? const Color(0xFF007AFF)
                                        .withValues(alpha: 0.4)
                                    : Colors.transparent,
                              ),
                            ),
                            child: Text(
                              opt['name'] as String,
                              style: TextStyle(
                                fontSize: 14,
                                color: selected
                                    ? const Color(0xFF007AFF)
                                    : const Color(0xFF3C3C43),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    label('备注（选填）'),
                    TextFormField(
                      controller: remarkCtrl,
                      enabled: !saving,
                      maxLength: 100,
                      style: const TextStyle(
                          fontSize: 15, color: Color(0xFF3C3C43)),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '如：首付款、进度款',
                        hintStyle: const TextStyle(
                            fontSize: 15, color: Color(0xFFC7C7CC)),
                        filled: true,
                        fillColor: const Color(0xFFF2F2F7),
                        border: softBorder(),
                        enabledBorder: softBorder(),
                        focusedBorder: softBorder(),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 14),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: saving ? null : submit,
                        child: saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('确认登记'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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

  // ===== 底部审核按钮（仅待审核 + 有审核权限） =====

  Widget _buildReviewBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        color: Color(0xB8F2F2F7),
        border: Border(
          top: BorderSide(color: Color(0x0F000000), width: 0.5),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: _rejectContract,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFF3B30),
                  side: const BorderSide(color: Color(0xFFFF3B30)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('驳回',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: _approveContract,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF34C759),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('审核通过',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _approveContract() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('审核通过'),
        content: const Text('通过后合同立即生效且不可再修改，是否确认？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认通过')),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final res = await ContractApi.review(widget.contractId, 'approve');
    if (!mounted) return;
    AppToast.show(context, res.isSuccess ? '合同已审核通过' : (res.msg ?? '审核失败，请重试'));
    if (res.isSuccess) {
      await context.read<ContractProvider>().loadDetail(widget.contractId);
    }
  }

  Future<void> _rejectContract() async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('驳回合同'),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: '请填写驳回原因（必填）',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认驳回',
                  style: TextStyle(color: Color(0xFFFF3B30)))),
        ],
      ),
    );
    final remark = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true || !mounted) return;
    if (remark.isEmpty) {
      AppToast.show(context, '请填写驳回原因', type: AppToastType.error);
      return;
    }

    final res =
        await ContractApi.review(widget.contractId, 'reject', remark: remark);
    if (!mounted) return;
    AppToast.show(context, res.isSuccess ? '合同已驳回' : (res.msg ?? '驳回失败，请重试'));
    if (res.isSuccess) {
      await context.read<ContractProvider>().loadDetail(widget.contractId);
    }
  }

  // ===== 底部编辑按钮 =====

  Widget _buildBottomEditBar(Contract contract) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        color: Color(0xB8F2F2F7),
        border: Border(
          top: BorderSide(
            color: Color(0x0F000000),
            width: 0.5,
          ),
        ),
      ),
      child: GestureDetector(
        onTap: () async {
          await context.push('/contract/edit/${widget.contractId}');
          if (mounted) {
            context.read<ContractProvider>().loadDetail(widget.contractId);
          }
        },
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF007AFF).withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('\u{270F}\u{FE0F}', style: TextStyle(fontSize: 18)),
              SizedBox(width: 8),
              Text(
                '编辑合同',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
