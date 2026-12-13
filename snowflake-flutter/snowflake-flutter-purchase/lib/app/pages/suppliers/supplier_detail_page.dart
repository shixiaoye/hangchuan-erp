import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/app_toast.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/purchase_api.dart';

/// 供应商详情 — 复刻小程序 supplier/detail.vue
class SupplierDetailPage extends StatefulWidget {
  final int id;

  const SupplierDetailPage({super.key, required this.id});

  @override
  State<SupplierDetailPage> createState() => _SupplierDetailPageState();
}

class _SupplierDetailPageState extends State<SupplierDetailPage> {
  bool _loading = true;
  Map<String, dynamic>? _supplier;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final res = await PurchaseApi.supplierDetail(widget.id);
      if (mounted && res.isSuccess && res.data != null) {
        setState(() => _supplier = res.data);
      } else if (mounted) {
        // 已有数据时刷新失败只提示，不整页报错
        if (_supplier == null) {
          _showError(res.msg ?? '加载失败');
        } else {
          _toast(res.msg ?? '刷新失败');
        }
      }
    } catch (e) {
      if (mounted) {
        if (_supplier == null) {
          _showError('网络请求失败');
        } else {
          _toast('网络请求失败');
        }
      }
      debugPrint('供应商详情-加载失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showError(String msg) {
    AppToast.show(context, msg, type: AppToastType.error);
  }

  /// 拨打联系电话（与小程序行为一致，单击自动拨打）
  Future<void> _callPhone(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      AppToast.show(context, '当前设备不支持拨打电话');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: NavBar(
        title: '供应商详情',
        actions: [
          // 编辑入口
          GestureDetector(
            onTap: () async {
              final edited = await context.push<bool>('/suppliers/${widget.id}/edit');
              if (edited == true && mounted) _loadData();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: kPrimaryColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.edit_outlined, size: 15, color: kPrimaryColor),
                  SizedBox(width: 2),
                  Text('编辑', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: kPrimaryColor)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _supplier == null
              ? _buildError()
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildHeaderCard(),
                        const SizedBox(height: 16),
                        _buildContactCard(),
                        const SizedBox(height: 16),
                        _buildOtherCard(),
                        const SizedBox(height: 16),
                        _buildAccountCard(),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('🚚', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          const Text('供应商加载失败', style: TextStyle(fontSize: 14, color: kTextSecondary)),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _loadData, child: const Text('重试')),
        ],
      ),
    );
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  // ========== 头部：大头像 + 名称 + 状态 ==========
  Widget _buildHeaderCard() {
    final s = _supplier!;
    final isActive = '${s['status']}' == '1';
    final name = s['supplierName']?.toString() ?? '-';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        children: [
          // 大头像
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isActive
                    ? const [Color(0xFF007AFF), Color(0xFF00C7BE)]
                    : const [Color(0xFFC7C7CC), Color(0xFF8E8E93)],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Center(
              child: Text(
                name.isNotEmpty ? name.substring(0, 1) : '?',
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            name,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            decoration: BoxDecoration(
              color: (isActive ? kSuccessColor : kTextTertiary).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              isActive ? '合作中' : '已停用',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isActive ? kSuccessColor : kTextTertiary,
              ),
            ),
          ),
          if ((s['supplierCode']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '编号：${s['supplierCode']}',
              style: const TextStyle(fontSize: 12, color: kTextSecondary),
            ),
          ],
        ],
      ),
    );
  }

  // ========== 联系信息 ==========
  Widget _buildContactCard() {
    final s = _supplier!;
    final phone = s['contactPhone']?.toString() ?? '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '联系信息',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(height: 12),
          _buildInfoRow('联系人', s['contactPerson']?.toString() ?? '-'),
          _buildInfoRow('联系电话', phone.isEmpty ? '-' : phone),
          if ((s['contactMobile']?.toString() ?? '').isNotEmpty)
            _buildInfoRow('手机号', s['contactMobile'].toString()),
          if ((s['contactEmail']?.toString() ?? '').isNotEmpty)
            _buildInfoRow('邮箱', s['contactEmail'].toString()),
          // 省市县（三段非空拼接展示）
          if ([s['province'], s['city'], s['district']].any((e) => (e?.toString() ?? '').isNotEmpty))
            _buildInfoRow(
              '省市县',
              [s['province'], s['city'], s['district']]
                  .where((e) => (e?.toString() ?? '').isNotEmpty)
                  .map((e) => e.toString())
                  .join(' '),
            ),
          _buildInfoRow('地址', s['contactAddress']?.toString() ?? '-'),
          if ((s['mainProducts']?.toString() ?? '').isNotEmpty)
            _buildInfoRow('主营产品', s['mainProducts'].toString()),
        ],
      ),
    );
  }

  // ========== 登录账号与密码（供应商门户登录） ==========
  Widget _buildAccountCard() {
    final s = _supplier!;
    final account = s['account']?.toString() ?? '';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '登录账号',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(height: 12),
          _buildInfoRow('账号', account.isEmpty ? '未设置' : account),
          _buildInfoRow(
            '密码',
            account.isEmpty ? '未设置' : '已设置（点击下方按钮重置）',
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _openResetPwd,
            child: Container(
              width: double.infinity,
              height: 40,
              decoration: BoxDecoration(
                color: kInfoColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_reset, size: 16, color: kInfoColor),
                  SizedBox(width: 6),
                  Text('重置登录密码', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: kInfoColor)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ========== 重置登录密码（账号 + 新密码 + 确认密码 3 个输入项 → 独立页面） ==========
  Future<void> _openResetPwd() async {
    final s = _supplier ?? const <String, dynamic>{};
    final changed = await context.push<bool>(
      '/suppliers/${widget.id}/reset-pwd',
      extra: {
        'account': s['account']?.toString() ?? '',
        'supplierName': s['supplierName']?.toString() ?? '',
      },
    );
    if (changed != true || !mounted) return;
    _toast('密码重置成功');
    _loadData();
  }

  // ========== 其他信息 ==========
  Widget _buildOtherCard() {
    final s = _supplier!;
    final score = (s['creditScore'] as num?)?.toInt() ?? 0;
    final creditLevel = s['creditLevel']?.toString() ?? '';
    final remark = s['remark']?.toString() ?? '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '其他信息',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
          ),
          const SizedBox(height: 12),
          // 信用评分（对齐小程序 cooperationScore ⭐）
          if (score > 0) ...[
            _buildInfoRow('信用评分', '${'⭐' * score.clamp(1, 5)}  $score 分'),
            if (creditLevel.isNotEmpty) _buildInfoRow('信用等级', _creditLevelName(creditLevel)),
          ] else if (creditLevel.isNotEmpty) ...[
            _buildInfoRow('信用等级', _creditLevelName(creditLevel)),
          ],
          if ((s['paymentTerms']?.toString() ?? '').isNotEmpty)
            _buildInfoRow('付款条件', s['paymentTerms'].toString()),
          if ((s['deliveryCycle']?.toString() ?? '').isNotEmpty)
            _buildInfoRow('供货周期', '${s['deliveryCycle'].toString()} 天'),
          if (remark.isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0x0F007AFF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '备注：$remark',
                style: const TextStyle(fontSize: 13, color: Color(0xFF1C1C1E)),
              ),
            ),
          ],
          // 拨打电话按钮（单击自动拨打）
          if ((s['contactPhone']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton.icon(
                onPressed: () => _callPhone(s['contactPhone'].toString()),
                icon: const Icon(Icons.phone_outlined, size: 18),
                label: const Text('拨打联系电话', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kSuccessColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(label, style: const TextStyle(fontSize: 13, color: kTextSecondary)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, color: Color(0xFF1C1C1E)),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _glassDecoration() {
    return BoxDecoration(
      color: Colors.white.withOpacity(0.6),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
      boxShadow: [
        BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
      ],
    );
  }
}

/// 信用等级编码 → 中文名（对齐字典 sys_credit_level）
String _creditLevelName(String code) {
  const names = {'1': '优秀', '2': '良好', '3': '一般', '4': '较差', '5': '差'};
  return names[code] ?? code;
}
