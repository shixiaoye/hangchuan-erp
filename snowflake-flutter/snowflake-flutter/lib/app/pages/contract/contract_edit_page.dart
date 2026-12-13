import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';

import '../../../common/api/upload_api.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/utils/chinese_context_menu.dart';
import '../../api/contract_api.dart';
import '../../api/customer_api.dart';
import '../../api/user_api.dart';
import '../../api/follow_up_api.dart';
import '../../models/contract.dart';
import '../../models/customer.dart';
import '../../../common/components/app_toast.dart';

class ContractEditPage extends StatefulWidget {
  final int? contractId; // null 表示新建
  final int? intentId; // 来自意向单的补录合同
  final int? followId; // 跟进记录ID
  final int? customerId; // 预选客户（来自客户详情快捷入口）

  const ContractEditPage({super.key, this.contractId, this.intentId, this.followId, this.customerId});

  @override
  State<ContractEditPage> createState() => _ContractEditPageState();
}

class _ContractEditPageState extends State<ContractEditPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _contactController = TextEditingController();
  final _phoneController = TextEditingController();
  final _amountController = TextEditingController();
  final _remarkController = TextEditingController();

  bool _loading = false;
  bool _isNew = true;
  bool _loadingContract = false;
  /// 最近一次保存失败的后端原因
  String? _lastSaveError;

  // 公司
  List<Customer> _companies = [];
  Customer? _selectedCompany;

  // 跟进记录
  List<Map<String, dynamic>> _followUps = [];
  Map<String, dynamic>? _selectedFollowUp;
  List<Map<String, dynamic>> _followers = [];
  Map<String, dynamic>? _selectedFollower;

  // 合同字段
  String? _signDate;
  String _status = '待审核';
  String _amountChinese = '';
  List<ContractFile> _files = [];
  // 新建合同时先选的文件（上传到 OSS 暂存，保存合同后自动绑定）
  final List<ContractFile> _pendingFiles = [];
  bool _uploadingFile = false;

  // 选择器显隐
  bool _showCompanyPicker = false;
  bool _showFollowUpPicker = false;
  bool _showFollowerPicker = false;

  static const _statusOptions = [
    {'value': '待审核', 'color': 0xFFFF9500, 'bg': 0x20FF9500},
    {'value': '失败签约', 'color': 0xFFFF3B30, 'bg': 0x20FF3B30},
  ];

  String get _pageTitle => _isNew ? '新建合同' : '编辑合同';

  @override
  void initState() {
    super.initState();
    _isNew = widget.contractId == null;
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    await _loadCompanies();
    // 携带跟进ID进入新建页（跟进详情/意向单补录）→ 加载跟进详情预填并关联
    if (widget.followId != null && mounted) {
      await _prefillFromFollowUp(widget.followId!);
    }
    if (!_isNew && mounted) {
      await _loadContract();
    }
  }

  /// 从跟进记录预填合同表单（意向单补录合同）
  Future<void> _prefillFromFollowUp(int followUpId) async {
    final res = await FollowUpApi.detail(followUpId);
    if (res.isSuccess && res.data != null && mounted) {
      final d = res.data!;
      // 预填客户公司
      final companyId = d['customerId'] as int?;
      if (companyId != null) {
        _selectedCompany = _companies.cast<Customer?>().firstWhere(
          (c) => c?.id == companyId,
          orElse: () => null,
        );
        if (_selectedCompany != null) {
          _loadFollowUps(companyId);
        }
      }
      // 预填跟进记录
      final followId = d['id'] as int?;
      final title = d['content'] as String?;
      if (followId != null && title != null && title.isNotEmpty) {
        _selectedFollowUp = {'id': followId, 'content': title};
      }
      // 预填跟进人（跟进记录创建人 user_id + handler）
      final followUid = (d['userId'] as num?)?.toInt();
      final followName = d['handler'] as String?;
      if (followUid != null &&
          followUid > 0 &&
          followName != null &&
          followName.isNotEmpty) {
        _selectedFollower = {'userId': followUid, 'nickName': followName};
      }
      // 预填联系人
      final contact = d['contact'] as String?;
      if (contact != null && contact.isNotEmpty) {
        _contactController.text = contact;
      }
      // 预填电话
      final mobile = d['contactMobile'] as String?;
      if (mobile != null && mobile.isNotEmpty) {
        _phoneController.text = mobile;
      }
      // 预填金额
      final amount = (d['contactAmount'] as num?)?.toDouble();
      if (amount != null && amount > 0) {
        _amountController.text = amount.toStringAsFixed(2);
        _amountChinese = _convertToChinese(amount);
      }
      // 预填合同名称
      if (_nameController.text.isEmpty) {
        _nameController.text = d['content'] as String? ?? '';
      }
      setState(() {});
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _contactController.dispose();
    _phoneController.dispose();
    _amountController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  Future<void> _loadCompanies() async {
    final res = await CustomerApi.all();
    if (res.isSuccess && res.data != null && mounted) {
      setState(() {
        _companies = res.data!
            .map((e) => Customer.fromJson(e as Map<String, dynamic>))
            .toList();
        // 预选客户（来自客户详情快捷入口）
        if (widget.customerId != null) {
          _selectedCompany = _companies
              .where((c) => c.id == widget.customerId)
              .firstOrNull;
          if (_selectedCompany != null) {
            _loadFollowUps(widget.customerId!);
          }
        }
      });
    }
  }

  Future<void> _loadContract() async {
    setState(() => _loadingContract = true);
    final res = await ContractApi.detail(widget.contractId!);
    if (res.isSuccess && res.data != null && mounted) {
      final d = res.data!;
      _nameController.text = d['contractName'] as String? ?? '';
      _contactController.text = d['contactName'] as String? ?? '';
      _phoneController.text = d['contactMobile'] as String? ?? '';
      final amt = (d['amount'] as num?)?.toDouble();
      if (amt != null && amt > 0) {
        _amountController.text = amt.toStringAsFixed(2);
        _amountChinese = _convertToChinese(amt);
      }
      _signDate = d['contractDate'] as String?;
      if (_signDate != null && _signDate!.length > 10) {
        _signDate = _signDate!.substring(0, 10);
      }
      final statusVal = d['status'] as int? ?? 0;
      // 0=待审核 1=已生效 2=已驳回 3=失败签约；已生效/已驳回状态只读展示
      _status = statusVal == 0
          ? '待审核'
          : statusVal == 1
              ? '已生效'
              : statusVal == 2
                  ? '已驳回'
                  : '失败签约';

      _remarkController.text = d['remark'] as String? ?? '';

      // 公司
      final companyId = d['customerId'] as int?;
      if (companyId != null) {
        _selectedCompany = _companies.cast<Customer?>().firstWhere(
              (c) => c?.id == companyId,
              orElse: () => null,
            );
        if (_selectedCompany != null) {
          _loadFollowUps(companyId);
        }
      }

      // 跟进记录
      final followId = d['followId'] as int?;
      final followTitle = d['followTitle'] as String?;
      if (followId != null && followTitle != null && followTitle.isNotEmpty) {
        _selectedFollowUp = {'id': followId, 'content': followTitle};
      }

      // 跟进人
      final followUserId = d['followUserId'] as int?;
      final followUserName = d['followUserName'] as String?;
      if (followUserId != null && followUserName != null) {
        _selectedFollower = {'userId': followUserId, 'nickName': followUserName};
      }

      // 文件
      final filesRaw = d['files'] as List<dynamic>?;
      if (filesRaw != null) {
        _files = filesRaw
            .map((e) => ContractFile.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      // 加载跟进人和用户列表
      _loadFollowers();
    }
    if (mounted) setState(() => _loadingContract = false);
  }

  Future<void> _loadFollowUps(int companyId) async {
    final res =
        await FollowUpApi.list(customerId: companyId, pageSize: 1000);
    if (res.isSuccess && res.data != null && mounted) {
      final rows = res.data!['rows'] as List<dynamic>? ?? [];
      setState(() {
        _followUps = rows
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    }
  }

  Future<void> _loadFollowers() async {
    // 跟进人只能选能登录业务端的人（含管理员）
    final res = await UserApi.listUsers(app: 'business');
    if (res.isSuccess && res.data != null && mounted) {
      setState(() {
        _followers = res.data!
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    }
  }


  // String _formatDate(String? time) {
  //   if (time == null || time.isEmpty) return '';
  //   try {
  //     final dt = DateTime.parse(time);
  //     return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  //   } catch (_) {
  //     return time.length >= 10 ? time.substring(0, 10) : time;
  //   }
  // }

  String _convertToChinese(double money) {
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

  void _onAmountChanged(String value) {
    final val = double.tryParse(value);
    if (val != null && val > 0) {
      _amountChinese = _convertToChinese(val);
    } else {
      _amountChinese = '';
    }
    setState(() {});
  }

    // 格式化时间
  String _formatDateTime(String? time) {
    if (time == null || time.isEmpty) return '';
    try {
      final dt = DateTime.parse(time).toLocal();
      final y = dt.year;
      final m = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      final s = dt.second.toString().padLeft(2, '0');
      return '$y-$m-$d $h:$min:$s';
    } catch (_) {
      return time;
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _signDate != null ? DateTime.tryParse(_signDate!) ?? now : now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('zh'),
    );
    if (picked != null) {
      setState(() {
        _signDate =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCompany == null) {
      _showToast('请选择所属公司');
      return;
    }
    if (_contactController.text.trim().isEmpty) {
      _showToast('请输入联系人');
      return;
    }
    if (_phoneController.text.trim().isEmpty) {
      _showToast('请输入联系电话');
      return;
    }
    if (_amountController.text.trim().isEmpty) {
      _showToast('请输入合同金额');
      return;
    }
    if (_signDate == null || _signDate!.isEmpty) {
      _showToast('请选择签约日期');
      return;
    }

    setState(() => _loading = true);

    final amountVal = double.tryParse(_amountController.text.trim()) ?? 0;
    // 已生效/已驳回状态不允许修改，提交时不携带 status 字段
    final statusMap = {'待审核': 0, '失败签约': 3};
    final statusVal = statusMap[_status];

    final data = <String, dynamic>{
      'contractName': _nameController.text.trim(),
      'contactName': _contactController.text.trim(),
      'contactMobile': _phoneController.text.trim(),
      'amount': amountVal,
      'contractDate': _signDate != null ? '${_signDate}T00:00:00+08:00' : '',
      if (statusVal != null) 'status': statusVal,
      'customerId': _selectedCompany!.id,
      'remark': _remarkController.text.trim(),
      'followUserId': _selectedFollower?['userId'] ?? 0,
      'followTitle': _selectedFollowUp?['content'] ?? '',
      'followId': _selectedFollowUp?['id'] ?? 0,
      if (widget.intentId != null) 'intentId': widget.intentId,
    };

    bool success;
    if (!_isNew) {
      success = await _updateContract(data);
    } else {
      success = await _createContract(data);
    }

    if (mounted) {
      setState(() => _loading = false);
      if (success) {
        _showToast(_isNew ? '合同已创建' : '修改已保存');
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) context.pop(true);
        });
      } else {
        _showToast(_lastSaveError ?? '保存失败，请重试');
      }
    }
  }

  Future<bool> _updateContract(Map<String, dynamic> data) async {
    final res = await ContractApi.update(widget.contractId!, data);
    _lastSaveError = res.isSuccess ? null : (res.msg ?? '保存失败');
    return res.isSuccess;
  }

  Future<bool> _createContract(Map<String, dynamic> data) async {
    final res = await ContractApi.create(data);
    if (!res.isSuccess) {
      _lastSaveError = res.msg ?? '创建失败';
      return false;
    }
    _lastSaveError = null;
    // 创建成功后绑定新建时暂存的文件
    if (_pendingFiles.isNotEmpty) {
      final contractId = res.data?['id'] as int?;
      if (contractId != null) {
        var failed = 0;
        for (final f in _pendingFiles) {
          final bindRes = await ContractApi.uploadFile(contractId, {
            'fileName': f.fileName,
            'filePath': f.filePath,
          });
          if (!bindRes.isSuccess) failed++;
        }
        if (mounted) {
          setState(() => _pendingFiles.clear());
        }
        if (failed > 0 && mounted) {
          _showToast('$failed 个文件绑定失败，请到合同详情补传');
        }
      }
    }
    return true;
  }

  void _showToast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg, duration: const Duration(seconds: 2));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(title: _pageTitle),
      ),
      body: _loadingContract
          ? const Center(child: CircularProgressIndicator())
          : _buildBody(),
    );
  }

  Widget _buildBody() {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(top: 10, left: 16, right: 16, bottom: 120),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  _buildBasicInfoCard(),
                  const SizedBox(height: 16),
                  _buildStatusCard(),
                  const SizedBox(height: 16),
                  _buildRemarkCard(),
                  if (_status == '待审核') ...[
                    const SizedBox(height: 16),
                    _buildFileCard(),
                  ],
                ],
              ),
            ),
          ),

          // 选择器叠加层
          if (_showCompanyPicker) _buildPickerOverlay(),
          if (_showCompanyPicker) _buildCompanyPicker(),
          if (_showFollowUpPicker) _buildPickerOverlay(),
          if (_showFollowUpPicker) _buildFollowUpPicker(),
          if (_showFollowerPicker) _buildPickerOverlay(),
          if (_showFollowerPicker) _buildFollowerPicker(),

          // 提交按钮
          Positioned(
            left: 16,
            right: 16,
            bottom: MediaQuery.of(context).padding.bottom + 16,
            child: _buildSubmitButton(),
          ),
        ],
      ),
    );
  }

  // ==================== 基本信息卡片 ====================

  Widget _buildBasicInfoCard() {
    return _buildGlassCard(
      padding: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题
          Row(
            children: [
              const Text('\u{1F4C4}', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              const Text(
                '基本信息',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1C1C1E)),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 合同名称
          _buildFormLabel('合同名称 *'),
          const SizedBox(height: 8),
          _buildInputField(
            controller: _nameController,
            hintText: '请输入合同名称',
            maxLength: 255,
            enabled: _isNew,
          ),
          const SizedBox(height: 16),

          // 所属公司
          _buildFormLabelWithIcon('\u{1F3E2}', '所属公司'),
          const SizedBox(height: 8),
          _buildPickerField(
            text: _selectedCompany?.customerName,
            placeholder: '请选择所属公司',
            onTap: () => setState(() => _showCompanyPicker = true),
          ),
          const SizedBox(height: 16),

          // 联系人
          _buildFormLabelWithIcon('\u{1F464}', '联系人 *'),
          const SizedBox(height: 8),
          _buildInputField(
            controller: _contactController,
            hintText: '请输入联系人',
            maxLength: 50,
          ),
          const SizedBox(height: 16),

          // 联系电话
          _buildFormLabelWithIcon('\u{1F4F1}', '联系电话 *'),
          const SizedBox(height: 8),
          _buildInputField(
            controller: _phoneController,
            hintText: '请输入联系电话',
            keyboardType: TextInputType.phone,
            maxLength: 16,
          ),
          const SizedBox(height: 16),

          // 合同金额
          _buildFormLabelWithIcon('\u{1F4B0}', '合同金额 *'),
          const SizedBox(height: 8),
          _buildInputField(
            controller: _amountController,
            hintText: '请输入合同金额',
            prefixText: '¥ ',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _onAmountChanged,
          ),
          if (_amountChinese.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: const Color(0xFF007AFF).withValues(alpha: 0.08),
                ),
                child: Text(
                  '大写：$_amountChinese',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF5E5E5E)),
                ),
              ),
            ),
          const SizedBox(height: 16),

          // 签约日期
          _buildFormLabelWithIcon('\u{1F4C5}', '签约日期 *'),
          const SizedBox(height: 8),
          _buildPickerField(
            text: _signDate,
            placeholder: '请选择签约日期',
            onTap: _pickDate,
          ),
          const SizedBox(height: 16),

          // 绑定跟进记录（选择公司后显示）
          if (_selectedCompany != null) ...[
            _buildFormLabelWithIcon('\u{1F517}', '绑定跟进记录'),
            const SizedBox(height: 8),
            _buildPickerField(
              text: _selectedFollowUp?['content'] as String?,
              placeholder: '请选择跟进记录',
              onTap: () => setState(() => _showFollowUpPicker = true),
            ),
            const SizedBox(height: 16),
          ],

          // 跟进人（选择跟进记录后显示）
          if (_selectedFollowUp != null) ...[
            _buildFormLabelWithIcon('\u{1F464}', '跟进人'),
            const SizedBox(height: 8),
            _buildPickerField(
              text: _selectedFollower?['nickName'] as String?,
              placeholder: '请选择跟进人',
              onTap: () => setState(() => _showFollowerPicker = true),
            ),
          ],
        ],
      ),
    );
  }

  // ==================== 合同状态卡片 ====================

  Widget _buildStatusCard() {
    // 已生效/已驳回为审核终态，业务员不可自行修改，只读展示
    final editable = _statusOptions.any((o) => o['value'] == _status);
    return _buildGlassCard(
      padding: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '合同状态 *',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF5E5E5E)),
          ),
          const SizedBox(height: 12),
          if (!editable)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F7),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0x0F000000),
                  width: 1,
                ),
              ),
              child: Text(
                '$_status（审核状态，不可修改）',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF8E8E93),
                ),
              ),
            )
          else
            Row(
            children: _statusOptions.map((opt) {
              final value = opt['value'] as String;
              final active = _status == value;
              final color = Color(opt['color'] as int);
              final bgColor = Color(opt['bg'] as int);
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: GestureDetector(
                    onTap: () => setState(() => _status = value),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: active ? bgColor : Colors.white.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: active
                              ? color
                              : const Color(0x0F000000),
                          width: active ? 1.5 : 1,
                        ),
                      ),
                      child: Text(
                        value,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: active ? color : const Color(0xFF3C3C43),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ==================== 备注卡片 ====================

  Widget _buildRemarkCard() {
    return _buildGlassCard(
      padding: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '备注信息',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF5E5E5E)),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.8),
                width: 0.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: _remarkController,
              maxLines: 4,
              maxLength: 255,
              contextMenuBuilder: chineseContextMenuBuilder,
              decoration: InputDecoration(
                filled: false,
                hintText: '请输入备注信息...',
                border: InputBorder.none,
                isCollapsed: true,
                contentPadding: EdgeInsets.zero,
                hintStyle: const TextStyle(fontSize: 14, color: Color(0xFFC7C7CC)),
              ),
              style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF1C1C1E),
                  height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 合同文件卡片 ====================

  Widget _buildFileCard() {
    return _buildGlassCard(
      padding: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('\u{1F4CE}', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              const Text(
                '合同文件',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1C1C1E)),
              ),
              const SizedBox(width: 4),
              const Text(
                '（提交审核时可上传）',
                style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_files.isNotEmpty || _pendingFiles.isNotEmpty)
            ...[..._files, ..._pendingFiles].map((f) => _buildFileItem(f))
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F7).withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Column(
                children: [
                  Text('\u{1F4C1}', style: TextStyle(fontSize: 48)),
                  SizedBox(height: 12),
                  Text(
                    '暂无上传文件',
                    style: TextStyle(fontSize: 15, color: Color(0xFF8E8E93)),
                  ),
                  SizedBox(height: 8),
                  Text(
                    '支持选择图片、PDF、Word 等文件上传',
                    style: TextStyle(fontSize: 12, color: Color(0xFFC7C7CC)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          _buildUploadButton(),
        ],
      ),
    );
  }

  Widget _buildUploadButton() {
    return GestureDetector(
      onTap: _uploadingFile ? null : _pickAndUploadFile,
      child: Container(
        width: double.infinity,
        height: 48,
        decoration: BoxDecoration(
          color: const Color(0xFF007AFF),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Center(
          child: _uploadingFile
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: Colors.white))
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('\u{1F4C2}', style: TextStyle(fontSize: 18)),
                    SizedBox(width: 8),
                    Text(
                      '选择文件上传',
                      style: TextStyle(
                        fontSize: 15,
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

  Widget _buildFileItem(ContractFile file) {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(child: Text('\u{1F4C4}', style: TextStyle(fontSize: 24))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        file.fileName,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF1C1C1E)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (file.id == 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF9500).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '待保存',
                          style: TextStyle(
                              fontSize: 10, color: Color(0xFFFF9500)),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 文件上传方法 ====================

  Future<void> _pickAndUploadFile() async {
    // 支持选择任意文件（图片/PDF/Word/Excel 等），iOS/Android 双端兼容
    final FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.single;
    final path = picked.path;
    if (path == null) {
      _showToast('无法读取所选文件');
      return;
    }
    setState(() => _uploadingFile = true);
    try {
      // 1. 上传到 OSS
      final cdnUrl =
          await UploadApi.uploadFile(File(path), fileName: picked.name);
      if (cdnUrl == null) {
        _showToast('文件上传失败，请重试');
        return;
      }
      if (widget.contractId == null) {
        // 新建合同：先暂存，随合同保存时一并绑定
        if (mounted) {
          setState(() {
            _pendingFiles.add(ContractFile(
              id: 0,
              fileName: picked.name,
              filePath: cdnUrl,
              contractId: 0,
            ));
          });
          _showToast('文件已选择，保存合同后自动上传');
        }
        return;
      }
      // 2. 已有合同：直接绑定
      final data = {
        'fileName': picked.name,
        'filePath': cdnUrl,
      };
      final res = await ContractApi.uploadFile(widget.contractId!, data);
      if (res.isSuccess && mounted) {
        // 3. 重新加载文件列表
        await _loadContractFiles();
        _showToast('文件上传成功');
      } else {
        _showToast('文件上传失败');
      }
    } catch (e) {
      _showToast('上传出错: $e');
    } finally {
      if (mounted) setState(() => _uploadingFile = false);
    }
  }

  Future<void> _loadContractFiles() async {
    if (widget.contractId == null) return;
    final res = await ContractApi.detail(widget.contractId!);
    if (res.isSuccess && res.data != null && mounted) {
      final filesRaw = res.data!['files'] as List<dynamic>?;
      if (filesRaw != null) {
        setState(() {
          _files = filesRaw
              .map((e) => ContractFile.fromJson(e as Map<String, dynamic>))
              .toList();
        });
      }
    }
  }

  // ==================== 提交按钮 ====================

  Widget _buildSubmitButton() {
    return GestureDetector(
      onTap: _loading ? null : _handleSubmit,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF007AFF).withValues(alpha: 0.35),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: const Color(0xFF007AFF).withValues(alpha: 0.2),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: _loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: Colors.white))
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('\u{2714}\u{FE0F}',
                        style: TextStyle(fontSize: 18, color: Colors.white)),
                    const SizedBox(width: 8),
                    Text(
                      _isNew ? '创建合同' : '保存修改',
                      style: const TextStyle(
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

  // ==================== 选择器 ====================

  Widget _buildPickerOverlay() {
    return GestureDetector(
      onTap: () {
        setState(() {
          _showCompanyPicker = false;
          _showFollowUpPicker = false;
          _showFollowerPicker = false;
        });
      },
      child: Container(
        color: Colors.black.withValues(alpha: 0.35),
      ),
    );
  }

  Widget _buildCompanyPicker() {
    // 顶部对齐 + 底部留白：避开固定在底部的“创建合同/保存修改”按钮，防止误触
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        width: MediaQuery.of(context).size.width * 0.85,
        constraints: const BoxConstraints(maxWidth: 400),
        margin: const EdgeInsets.fromLTRB(0, 80, 0, 140),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 48,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 头部
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
              child: Row(
                children: [
                  const Text('\u{1F3E2}', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '所属公司',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1C1C1E)),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _showCompanyPicker = false),
                    child: const Text('\u{00D7}',
                        style:
                            TextStyle(fontSize: 24, color: Color(0xFF8E8E93))),
                  ),
                ],
              ),
            ),
            // 当前选择
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Color(0x14000000), width: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('当前选择',
                      style: TextStyle(
                          fontSize: 14, color: Color(0xFF8E8E93))),
                  const SizedBox(height: 6),
                  Text(
                    _selectedCompany?.customerName ?? '未选择',
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF1C1C1E)),
                  ),
                ],
              ),
            ),
            // 列表
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
                itemCount: _companies.length,
                itemBuilder: (context, index) {
                  final c = _companies[index];
                  final selected = _selectedCompany?.id == c.id;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedCompany = c;
                        _selectedFollowUp = null;
                        _selectedFollower = null;
                        _contactController.text = c.contact ?? '';
                        _phoneController.text = c.phone ?? '';
                        _loadFollowUps(c.id);
                      });
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFFE8F4FF)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFF007AFF)
                              : const Color(0xFFF2F2F7),
                          width: 2,
                        ),
                      ),
                      child: Row(
                        children: [
                          // 头像
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFF007AFF)
                                  : const Color(0xFF6B46C1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Center(
                              child: Text(
                                (c.customerName ?? '?')[0],
                                style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.customerName ?? '',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                    color: selected
                                        ? const Color(0xFF007AFF)
                                        : const Color(0xFF1C1C1E),
                                  ),
                                ),
                                if ((c.contact ?? '').isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '\u{1F464} ${c.contact ?? ''} | \u{1F4F1} ${c.phone ?? ''}',
                                      style: const TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFF8E8E93)),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (selected)
                            const Text('\u{2713}',
                                style: TextStyle(
                                    fontSize: 20, color: Color(0xFF007AFF))),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            // 底部按钮
            Container(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: Color(0x14000000), width: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _showCompanyPicker = false),
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFF2F2F7)),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Text('取消',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF8E8E93))),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _showCompanyPicker = false),
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFF007AFF),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF007AFF)
                                  .withValues(alpha: 0.3),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Text('确定',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.white)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFollowUpPicker() {
    // 顶部对齐 + 底部留白：避开固定在底部的“创建合同/保存修改”按钮，防止误触
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        width: MediaQuery.of(context).size.width * 0.85,
        constraints: const BoxConstraints(maxWidth: 400),
        margin: const EdgeInsets.fromLTRB(0, 80, 0, 140),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 48,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
              child: Row(
                children: [
                  const Text('\u{1F517}', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '绑定跟进记录',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1C1C1E)),
                    ),
                  ),
                  GestureDetector(
                    onTap: () =>
                        setState(() => _showFollowUpPicker = false),
                    child: const Text('\u{00D7}',
                        style: TextStyle(
                            fontSize: 24, color: Color(0xFF8E8E93))),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Color(0x14000000), width: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('当前选择',
                      style: TextStyle(
                          fontSize: 14, color: Color(0xFF8E8E93))),
                  const SizedBox(height: 6),
                  Text(
                    _selectedFollowUp?['content'] as String? ?? '未选择',
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF1C1C1E)),
                  ),
                ],
              ),
            ),
            Flexible(
              child: _followUps.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(40),
                      child: Text('暂无跟进记录',
                          style: TextStyle(color: Color(0xFF8E8E93))),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      itemCount: _followUps.length,
                      itemBuilder: (context, index) {
                        final item = _followUps[index];
                        final selected =
                            _selectedFollowUp?['id'] == item['id'];
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedFollowUp = item;
                              // 直接带出跟进人（跟进记录创建人 user_id + handler）
                              final uid = (item['userId'] as num?)?.toInt();
                              final name = item['handler'] as String?;
                              _selectedFollower =
                                  (uid != null && uid > 0 && name != null && name.isNotEmpty)
                                      ? {'userId': uid, 'nickName': name}
                                      : null;
                            });
                            // 加载该跟进记录的指派用户列表（供手动切换跟进人）
                            final followId = item['id'] as int?;
                            if (followId != null) {
                              _loadFollowersForFollowUp(followId);
                            }
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFFE8F4FF)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(
                                color: selected
                                    ? const Color(0xFF007AFF)
                                    : const Color(0xFFF2F2F7),
                                width: 2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? const Color(0xFF007AFF)
                                        : const Color(0xFF6B46C1),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Center(
                                    child: Text('\u{1F4DD}',
                                        style: TextStyle(fontSize: 18)),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item['content'] as String? ?? '',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                          color: selected
                                              ? const Color(0xFF007AFF)
                                              : const Color(0xFF1C1C1E),
                                        ),
                                      ),
                                      if (item['createTime'] != null)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 4),
                                          child: Text(
                                            _formatDateTime(item['createTime'] as String?),
                                            style: const TextStyle(
                                                fontSize: 13, color: Color(0xFF8E8E93)),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  const Text('\u{2713}',
                                      style: TextStyle(
                                          fontSize: 20,
                                          color: Color(0xFF007AFF))),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: Color(0x14000000), width: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _showFollowUpPicker = false),
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFF2F2F7)),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Text('取消',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF8E8E93))),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _showFollowUpPicker = false),
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFF007AFF),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF007AFF)
                                  .withValues(alpha: 0.3),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Text('确定',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.white)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _loadFollowersForFollowUp(int followId) async {
    final res = await FollowUpApi.getUsers(followId);
    if (res.isSuccess && res.data != null && mounted) {
      // getUsers 返回 userId 列表，需要从全量用户列表中匹配
      final userIds = res.data!
          .whereType<num>()
          .map((e) => e.toInt())
          .toSet();
      setState(() {
        _followers = _followers.where((f) {
          final uid = f['userId'];
          return uid is num && userIds.contains(uid.toInt());
        }).toList();
      });
    }
  }

  Widget _buildFollowerPicker() {
    // 顶部对齐 + 底部留白：避开固定在底部的“创建合同/保存修改”按钮，防止误触
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        width: MediaQuery.of(context).size.width * 0.85,
        constraints: const BoxConstraints(maxWidth: 400),
        margin: const EdgeInsets.fromLTRB(0, 80, 0, 140),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 48,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
              child: Row(
                children: [
                  const Text('\u{1F464}', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '跟进人',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1C1C1E)),
                    ),
                  ),
                  GestureDetector(
                    onTap: () =>
                        setState(() => _showFollowerPicker = false),
                    child: const Text('\u{00D7}',
                        style: TextStyle(
                            fontSize: 24, color: Color(0xFF8E8E93))),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Color(0x14000000), width: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('当前选择',
                      style: TextStyle(
                          fontSize: 14, color: Color(0xFF8E8E93))),
                  const SizedBox(height: 6),
                  Text(
                    _selectedFollower?['nickName'] as String? ?? '未选择',
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF1C1C1E)),
                  ),
                ],
              ),
            ),
            Flexible(
              child: _followers.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(40),
                      child: Text('暂无跟进人',
                          style: TextStyle(color: Color(0xFF8E8E93))),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      itemCount: _followers.length,
                      itemBuilder: (context, index) {
                        final item = _followers[index];
                        final selected =
                            _selectedFollower?['userId'] == item['userId'];
                        final name = item['nickName'] as String? ?? '';
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedFollower = item;
                            });
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFFE8F4FF)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(
                                color: selected
                                    ? const Color(0xFF007AFF)
                                    : const Color(0xFFF2F2F7),
                                width: 2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? const Color(0xFF007AFF)
                                        : const Color(0xFF6B46C1),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Center(
                                    child: Text(
                                      name.isNotEmpty ? name[0] : '?',
                                      style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    name,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                      color: selected
                                          ? const Color(0xFF007AFF)
                                          : const Color(0xFF1C1C1E),
                                    ),
                                  ),
                                ),
                                if (selected)
                                  const Text('\u{2713}',
                                      style: TextStyle(
                                          fontSize: 20,
                                          color: Color(0xFF007AFF))),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: Color(0x14000000), width: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _showFollowerPicker = false),
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFF2F2F7)),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Text('取消',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF8E8E93))),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _showFollowerPicker = false),
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFF007AFF),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF007AFF)
                                  .withValues(alpha: 0.3),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Text('确定',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.white)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== 通用组件 ====================

  Widget _buildGlassCard({
    required Widget child,
    double padding = 16,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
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

  Widget _buildFormLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Color(0xFF5E5E5E)),
    );
  }

  Widget _buildFormLabelWithIcon(String icon, String text) {
    return Row(
      children: [
        Text(icon, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 6),
        _buildFormLabel(text),
      ],
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    String hintText = '',
    String? prefixText,
    bool enabled = true,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    int? maxLength,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      height: 44,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.8),
          width: 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: keyboardType,
        maxLength: maxLength,
        // 字段定高 44，展示计数器会顶破布局，超限拦截交由 maxLength 本身
        buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
        contextMenuBuilder: chineseContextMenuBuilder,
        onChanged: onChanged,
        decoration: InputDecoration(
          filled: false,
          prefixText: prefixText,
          hintText: hintText,
          border: InputBorder.none,
          isCollapsed: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          hintStyle:
              const TextStyle(fontSize: 15, color: Color(0xFFC7C7CC)),
        ),
        style: const TextStyle(fontSize: 15, color: Color(0xFF1C1C1E)),
      ),
    );
  }

  Widget _buildPickerField({
    required String? text,
    required String placeholder,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.8),
            width: 0.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text ?? placeholder,
                style: TextStyle(
                  fontSize: 15,
                  color: text != null
                      ? const Color(0xFF1C1C1E)
                      : const Color(0xFFC7C7CC),
                ),
              ),
            ),
            const Text('\u{2193}',
                style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
          ],
        ),
      ),
    );
  }
}
