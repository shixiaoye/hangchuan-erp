import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../common/components/nav_bar.dart';
import '../../../common/utils/chinese_context_menu.dart';
import '../../api/customer_api.dart';
import '../../api/follow_up_api.dart';
import '../../api/intent_api.dart';
import '../../models/customer.dart';
import '../../../common/components/app_toast.dart';

/// 意向单编辑页（新建 + 编辑复用）
///
/// [intentId] 为空表示新建；编辑模式下仅展示后端可更新字段
/// （产品名称、状态、备注）。
///
/// 意向阶段不采集规格/数量/单位：t_sales_intent 仅有 product_quantity，
/// 历史上被跟进金额占用，语义混乱且无任何下游消费，合同金额一律取自跟进记录。
class IntentEditPage extends StatefulWidget {
  final int? intentId;
  final int? customerId; // 预选客户（来自客户详情快捷入口）

  const IntentEditPage({super.key, this.intentId, this.customerId});

  @override
  State<IntentEditPage> createState() => _IntentEditPageState();
}

class _IntentEditPageState extends State<IntentEditPage> {
  final _formKey = GlobalKey<FormState>();
  final _productController = TextEditingController();
  final _remarkController = TextEditingController();

  bool _loading = false;
  bool _saving = false;
  late final bool _isNew;

  // 客户选择
  List<Customer> _customers = [];
  Customer? _selectedCustomer;

  // 关联跟进
  List<Map<String, dynamic>> _followUps = [];
  Map<String, dynamic>? _selectedFollowUp;
  bool _followUpsLoading = false;
  bool _followUpsLoaded = false;

  // 日期
  String? _expectedDate;
  String? _deadline;

  // 状态（编辑模式）
  String _status = '0';

  static const _statusOptions = [
    {'value': '0', 'name': '待补合同'},
    {'value': '1', 'name': '已转合同'},
    {'value': '9', 'name': '已失效'},
  ];

  String get _pageTitle => _isNew ? '新建意向单' : '编辑意向单';

  @override
  void initState() {
    super.initState();
    _isNew = widget.intentId == null;
    _loadInitial();
  }

  @override
  void dispose() {
    _productController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    // 加载客户列表（下拉选择）
    try {
      final res = await CustomerApi.all();
      if (res.isSuccess && res.data != null && mounted) {
        setState(() {
          _customers = res.data!
              .map((e) => Customer.fromJson(e as Map<String, dynamic>))
              .toList();
          if (widget.customerId != null) {
            _selectedCustomer = _customers
                .where((c) => c.id == widget.customerId)
                .firstOrNull;
          }
        });
      }
    } catch (_) {}

    // 编辑模式：加载意向详情回显（期间显示 loading，失败也要复位，否则表单永远出不来）
    if (!_isNew) {
      setState(() => _loading = true);
      try {
        await _loadIntent();
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadIntent() async {
    final res = await IntentApi.detail(widget.intentId!);
    if (!mounted) return;
    if (!res.isSuccess || res.data == null) {
      _showToast(res.msg ?? '意向单加载失败');
      return;
    }

    final d = res.data!;
    final customerId = d['customerId'] as int?;
    setState(() {
      if (_customers.isNotEmpty && customerId != null) {
        _selectedCustomer =
            _customers.where((c) => c.id == customerId).firstOrNull;
      }
      _productController.text = (d['productName'] as String?) ?? '';
      _expectedDate = _formatDate(d['expectedDate']);
      _deadline = _formatDate(d['deadline']);
      _remarkController.text = (d['remark'] as String?) ?? '';
      _status = (d['status'] as String?) ?? '0';
    });
  }

  String? _formatDate(dynamic date) {
    if (date == null) return null;
    final s = date.toString();
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  // ========== 客户选择弹层 ==========

  Future<void> _pickCustomer() async {
    final selected = await showModalBottomSheet<Customer>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _buildCustomerPicker(ctx),
    );
    if (selected != null && mounted) {
      setState(() {
        _selectedCustomer = selected;
        // 切换客户后，已关联的跟进记录可能不匹配，清空重选
        _selectedFollowUp = null;
        _followUpsLoaded = false;
      });
    }
  }

  Widget _buildCustomerPicker(BuildContext ctx) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(ctx).size.height * 0.6,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(
            child: Text('选择客户', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
          ),
          const SizedBox(height: 12),
          if (_customers.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('暂无客户，请先新建客户', style: TextStyle(fontSize: 13, color: Color(0xFF8E8E93)))),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _customers.length,
                itemBuilder: (context, index) {
                  final c = _customers[index];
                  final isSelected = _selectedCustomer?.id == c.id;
                  return ListTile(
                    tileColor: Colors.transparent,
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFF5856D6).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Text(
                          (c.customerName ?? '客').characters.first,
                          style: const TextStyle(fontSize: 14, color: Color(0xFF5856D6), fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    title: Text(c.customerName ?? '', style: const TextStyle(fontSize: 14, color: Color(0xFF1C1C1E))),
                    subtitle: c.contact != null && c.contact!.isNotEmpty
                        ? Text('${c.contact} ${c.phone ?? ''}', style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93)))
                        : null,
                    trailing: isSelected ? const Icon(Icons.check_circle, color: Color(0xFF34C759), size: 20) : null,
                    onTap: () => Navigator.pop(ctx, c),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  // ========== 关联跟进选择 ==========

  Future<void> _pickFollowUp() async {
    if (_followUpsLoading) return;
    // 首次打开或客户变化后加载跟进列表
    if (!_followUpsLoaded) {
      setState(() => _followUpsLoading = true);
      try {
        final res = await FollowUpApi.list(
          customerId: _selectedCustomer?.id,
          pageSize: 100,
        );
        if (res.isSuccess && res.data != null && mounted) {
          setState(() {
            _followUps = (res.data!['rows'] as List<dynamic>? ?? [])
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
            _followUpsLoaded = true;
          });
        } else if (mounted) {
          _followUps = [];
          _followUpsLoaded = true;
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _followUps = [];
            _followUpsLoaded = true;
          });
        }
      } finally {
        if (mounted) setState(() => _followUpsLoading = false);
      }
    }
    if (!mounted) return;
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _buildFollowUpPicker(ctx),
    );
    if (selected != null && mounted) {
      setState(() {
        _selectedFollowUp = selected;
        // 始终跟随所选跟进：覆盖产品名称（与跟进转意向单一致）
        final content = (selected['content'] as String?) ?? '';
        if (content.isNotEmpty) {
          _productController.text = content;
        }
      });
    }
  }

  Widget _buildFollowUpPicker(BuildContext ctx) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(ctx).size.height * 0.6,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(
            child: Text('关联跟进记录',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E))),
          ),
          const SizedBox(height: 12),
          if (_followUpsLoading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_followUps.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  _selectedCustomer == null
                      ? '未选择客户，显示全部跟进记录。暂无可关联记录'
                      : '该客户暂无跟进记录',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF8E8E93)),
                ),
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _followUps.length,
                itemBuilder: (context, index) {
                  final f = _followUps[index];
                  final isSelected = _selectedFollowUp?['id'] == f['id'];
                  final content =
                      (f['content'] as String?) ?? '（无内容）';
                  final amount = (f['contactAmount'] as num?)?.toDouble();
                  final createTime = (f['createTime'] as String?) ?? '';
                  final date = createTime.length >= 10
                      ? createTime.substring(0, 10)
                      : createTime;
                  return ListTile(
                    tileColor: Colors.transparent,
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Center(
                        child: Text('📝', style: TextStyle(fontSize: 14)),
                      ),
                    ),
                    title: Text(
                      content,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, color: Color(0xFF1C1C1E)),
                    ),
                    subtitle: Text(
                      '${f['customerName'] as String? ?? ''} · ¥${amount?.toStringAsFixed(2) ?? '0'} · $date',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
                    ),
                    trailing: isSelected
                        ? const Icon(Icons.check_circle, color: Color(0xFF34C759), size: 20)
                        : null,
                    onTap: () => Navigator.pop(ctx, f),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }


  // ========== 日期选择 ==========

  Future<void> _pickDate(bool isExpected) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year, now.month, now.day),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
      locale: const Locale('zh'),
    );
    if (picked != null && mounted) {
      setState(() {
        final s = '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
        if (isExpected) {
          _expectedDate = s;
        } else {
          _deadline = s;
        }
      });
    }
  }

  // ========== 提交 ==========

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);

    if (_isNew) {
      // 新建：提交全量字段
      final payload = <String, dynamic>{
        'customerId': _selectedCustomer!.id,
        'customerName': _selectedCustomer!.customerName,
        if (_selectedFollowUp != null)
          'followId': _selectedFollowUp!['id'],
        'productName': _productController.text.trim(),
        if (_expectedDate != null)
          'expectedDate': '${_expectedDate}T00:00:00+08:00',
        if (_deadline != null) 'deadline': '${_deadline}T00:00:00+08:00',
        'remark': _remarkController.text.trim(),
        'status': _status,
      };
      final res = await IntentApi.create(payload);
      if (res.isSuccess && mounted) {
        context.pop(true);
      } else if (mounted) {
        _showToast(res.msg ?? '创建失败');
      }
    } else {
      // 编辑：提交可编辑字段（后端逐字段判空，未传字段保持原值）
      final payload = <String, dynamic>{
        'productName': _productController.text.trim(),
        if (_expectedDate != null)
          'expectedDate': '${_expectedDate}T00:00:00+08:00',
        if (_deadline != null) 'deadline': '${_deadline}T00:00:00+08:00',
        'status': _status,
        'remark': _remarkController.text.trim(),
      };
      final res = await IntentApi.update(widget.intentId!, payload);
      if (res.isSuccess && mounted) {
        context.pop(true);
      } else if (mounted) {
        _showToast(res.msg ?? '保存失败');
      }
    }

    if (mounted) setState(() => _saving = false);
  }

  void _showToast(String msg) {
    AppToast.show(context, msg);
  }

  // ========== UI ==========

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(title: _pageTitle),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildCustomerField(),
                  if (_isNew) ...[const SizedBox(height: 12), _buildFollowUpField()],
                  const SizedBox(height: 12),
                  _buildTextField('产品名称 *', _productController, hint: '如：钢梁 H400×200', maxLength: 128, validator: _required),
                  const SizedBox(height: 12),
                  _buildDateField('预计交付', _expectedDate, isExpected: true),
                  const SizedBox(height: 12),
                  _buildDateField('合同截止', _deadline, isExpected: false),
                  const SizedBox(height: 12),
                  _buildTextField('备注', _remarkController, hint: '补充说明（可选）', maxLines: 3, maxLength: 500),
                  const SizedBox(height: 12),
                  if (!_isNew) _buildStatusField(),
                  const SizedBox(height: 24),
                  _buildSubmitButton(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  String? _required(String? v) {
    if (v == null || v.trim().isEmpty) return '必填';
    return null;
  }

  Widget _buildCustomerField() {
    return GestureDetector(
      onTap: _isNew ? _pickCustomer : null,
      child: Container(
        padding: const EdgeInsets.all(16),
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
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFF5856D6).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Center(child: Text('🏢', style: TextStyle(fontSize: 16))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('客户 *', style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
                  const SizedBox(height: 4),
                  Text(
                    _selectedCustomer?.customerName ?? (_isNew ? '点击选择客户' : '加载中…'),
                    style: TextStyle(
                      fontSize: 15,
                      color: _selectedCustomer == null ? const Color(0xFFC7C7CC) : const Color(0xFF1C1C1E),
                    ),
                  ),
                ],
              ),
            ),
            if (_isNew)
              const Icon(Icons.chevron_right, color: Color(0xFFC7C7CC), size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildFollowUpField() {
    final f = _selectedFollowUp;
    return GestureDetector(
      onTap: _pickFollowUp,
      child: Container(
        padding: const EdgeInsets.all(16),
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
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFF007AFF).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Center(child: Text('📝', style: TextStyle(fontSize: 16))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('关联跟进（可选）',
                      style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
                  const SizedBox(height: 4),
                  if (f == null)
                    const Text('点击选择跟进记录，自动带入产品名称',
                        style: TextStyle(fontSize: 14, color: Color(0xFFC7C7CC)))
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (f['content'] as String?) ?? '（无内容）',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, color: Color(0xFF1C1C1E)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '¥${((f['contactAmount'] as num?)?.toDouble())?.toStringAsFixed(2) ?? '0'}'
                          ' · ${(f['customerName'] as String?) ?? ''}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (f != null)
              GestureDetector(
                onTap: () => setState(() {
                  _selectedFollowUp = null;
                  _followUpsLoaded = false;
                  // 取消关联：同步清空自动带入的产品名称
                  _productController.clear();
                }),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.cancel, color: Color(0xFFC7C7CC), size: 18),
                ),
              )
            else
              const Icon(Icons.chevron_right, color: Color(0xFFC7C7CC), size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller, {
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
    int? maxLength,
    String? Function(String?)? validator,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
          const SizedBox(height: 4),
          TextFormField(
            controller: controller,
            maxLines: maxLines,
            keyboardType: keyboardType,
            maxLength: maxLength,
            // 标签在上、输入在下的紧凑排版，计数器会挤压行高，仅保留超长拦截
            buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
            validator: validator,
            // 文本选择工具条强制中文
            contextMenuBuilder: chineseContextMenuBuilder,
            style: const TextStyle(fontSize: 15, color: Color(0xFF1C1C1E)),
            decoration: InputDecoration(
              filled: false,
              hintText: hint,
              hintStyle: const TextStyle(fontSize: 14, color: Color(0xFFC7C7CC)),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateField(String label, String? value, {required bool isExpected}) {
    return GestureDetector(
      onTap: () => _pickDate(isExpected),
      child: Container(
        padding: const EdgeInsets.all(16),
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
            const Text('📅', style: TextStyle(fontSize: 15)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 13, color: Color(0xFF8E8E93)),
              ),
            ),
            Text(
              value ?? '选择日期',
              style: TextStyle(
                fontSize: 14,
                color: value == null ? const Color(0xFFC7C7CC) : const Color(0xFF1C1C1E),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: Color(0xFFC7C7CC), size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusField() {
    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('状态', style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
          const SizedBox(height: 10),
          Row(
            children: _statusOptions.map((opt) {
              final isActive = opt['value'] == _status;
              return GestureDetector(
                onTap: () => setState(() => _status = opt['value'] as String),
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: isActive
                        ? const Color(0xFFFF9500).withValues(alpha: 0.12)
                        : const Color(0xFFF2F2F7),
                    border: Border.all(
                      color: isActive ? const Color(0xFFFF9500) : const Color(0xFFE5E5EA),
                    ),
                  ),
                  child: Text(
                    opt['name'] as String,
                    style: TextStyle(
                      fontSize: 13,
                      color: isActive ? const Color(0xFFFF9500) : const Color(0xFF8E8E93),
                      fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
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

  Widget _buildSubmitButton() {
    return GestureDetector(
      onTap: _submit,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xFFFF9500), Color(0xFFFFB34A)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFFF9500).withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(
                  _isNew ? '提交意向单' : '保存修改',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white),
                ),
        ),
      ),
    );
  }
}
