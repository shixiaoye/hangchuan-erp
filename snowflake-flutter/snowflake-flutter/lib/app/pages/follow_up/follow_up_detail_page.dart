import 'dart:math';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/media_attachment_draft.dart';
import '../../../common/components/media_attachment_editor.dart';
import '../../../common/utils/chinese_context_menu.dart';
import '../../api/follow_up_api.dart';
import '../../api/intent_api.dart';
import '../../api/user_api.dart';
import '../../models/follow_up.dart';
import '../../../common/components/app_toast.dart';

class FollowUpDetailPage extends StatefulWidget {
  final int followUpId;

  const FollowUpDetailPage({super.key, required this.followUpId});

  @override
  State<FollowUpDetailPage> createState() => _FollowUpDetailPageState();
}

class _FollowUpDetailPageState extends State<FollowUpDetailPage> {
  FollowUpDetail? _detail;
  List<AmountHistory> _amountHistory = [];
  List<FollowUser> _users = [];
  List<int> _selectedMemberIds = [];
  bool _loading = true;
  bool _intentLoading = false;
  /// 详情加载失败原因（区分「记录不存在」与网络/服务异常）
  String? _loadError;

  // 报价修改弹窗
  final _newAmountController = TextEditingController();
  final _reasonController = TextEditingController();
  String _newAmountChinese = '';
  String _currentAmountChinese = '';

  // 指派弹窗
  bool _assignLoading = false;

  // 语音播放
  int? _playingVoiceId;
  double _playingProgress = 0;
  final _audioPlayer = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playingVoiceId = null;
          _playingProgress = 0;
        });
      }
    });
    _audioPlayer.onPositionChanged.listen((pos) async {
      if (mounted && _playingVoiceId != null) {
        final dur = await _audioPlayer.getDuration();
        if (dur != null && dur.inMilliseconds > 0) {
          setState(() {
            _playingProgress = (pos.inMilliseconds / dur.inMilliseconds * 100).clamp(0, 100).toDouble();
          });
        }
      }
    });
    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (state == PlayerState.completed && mounted) {
        setState(() {
          _playingVoiceId = null;
          _playingProgress = 0;
        });
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
  }

  @override
  void dispose() {
    _newAmountController.dispose();
    _reasonController.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    await Future.wait([
      _loadDetail(),
      _loadUsers(),
      _loadAssignedUsers(),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadDetail() async {
    final res = await FollowUpApi.detail(widget.followUpId);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      setState(() {
        _detail = FollowUpDetail.fromJson(res.data!);
        _loadError = null;
      });
    } else {
      // 接口失败时清理旧数据，避免继续展示过期详情
      setState(() {
        _detail = null;
        _loadError = res.msg ?? '加载失败，请稍后重试';
      });
    }
    if (!mounted) return;
    // 同时加载报价历史
    final historyRes =
        await FollowUpApi.getAmountHistory(widget.followUpId);
    if (historyRes.isSuccess && historyRes.data != null && mounted) {
      setState(() {
        _amountHistory = historyRes.data!
            .map((e) => AmountHistory.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    }
  }

  Future<void> _loadUsers() async {
    // 转移/指派候选人只取能登录业务端的人（含管理员）
    final res = await UserApi.listUsers(app: 'business');
    if (res.isSuccess && res.data != null && mounted) {
      setState(() {
        _users = res.data!
            .map((e) => FollowUser.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    }
  }

  Future<void> _loadAssignedUsers() async {
    final res = await FollowUpApi.getUsers(widget.followUpId);
    if (res.isSuccess && res.data != null && mounted) {
      setState(() {
        _selectedMemberIds =
            res.data!.map((e) => e as int).toList();
      });
    }
  }

  /// 转移负责人（后端 PUT /follow-ups/:id/transfer 已就绪，此前 APP 无入口）
  Future<void> _showTransferSheet() async {
    final detail = _detail;
    if (detail == null) return;
    if (_users.isEmpty) await _loadUsers();
    if (!mounted) return;

    final candidates =
        _users.where((u) => u.userId != detail.userId).toList();
    if (candidates.isEmpty) {
      _showToast('没有可转移给的业务员');
      return;
    }

    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('转移给…',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('转移后该跟进记录归入新负责人名下，他也会自动加入指派列表',
                    style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: candidates.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, indent: 44),
                itemBuilder: (context, index) {
                  final u = candidates[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFF5856D6),
                      child: Text(
                        u.nickName.isNotEmpty ? u.nickName.characters.first : '?',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 14),
                      ),
                    ),
                    title: Text(u.nickName.isEmpty ? '未命名用户' : u.nickName),
                    subtitle: u.postName == null || u.postName!.isEmpty
                        ? null
                        : Text(u.postName!),
                    onTap: () => Navigator.of(ctx).pop(u.userId),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;

    final target = candidates.firstWhere((u) => u.userId == picked);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认转移负责人'),
        content: Text('将这条跟进记录转移给「${target.nickName}」？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认转移')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final res = await FollowUpApi.transferOwner(widget.followUpId, picked);
    if (!mounted) return;
    if (res.isSuccess) {
      _showToast('已转移负责人');
      await _loadAll();
    } else {
      _showToast(res.msg ?? '转移失败，请重试');
    }
  }

  /// 详情加载失败态（带重试入口）
  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              _loadError ?? '跟进记录不存在',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, color: Color(0xFF8E8E93)),
            ),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: _loadAll, child: const Text('重试')),
          ],
        ),
      ),
    );
  }

  // ========== 更多操作（编辑/删除） ==========

  Future<void> _showMoreSheet() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: Color(0xFF007AFF)),
              title: const Text('编辑跟进'),
              onTap: () => Navigator.of(ctx).pop('edit'),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            ListTile(
              leading:
                  const Icon(Icons.delete_outline, color: Color(0xFFFF3B30)),
              title: const Text('删除跟进',
                  style: TextStyle(color: Color(0xFFFF3B30))),
              onTap: () => Navigator.of(ctx).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'edit') {
      await _showEditSheet();
    } else if (action == 'delete') {
      await _confirmDelete();
    }
  }

  String _formatIsoTime(DateTime dt) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}T'
        '${two(dt.hour)}:${two(dt.minute)}:00+08:00';
  }

  /// 编辑跟进主记录（标题/联系人/电话/报价/状态/下次跟进时间）
  Future<void> _showEditSheet() async {
    final detail = _detail;
    if (detail == null) return;

    final titleCtrl = TextEditingController(text: detail.content ?? '');
    final contactCtrl = TextEditingController(text: detail.contact ?? '');
    final mobileCtrl = TextEditingController(text: detail.contactMobile ?? '');
    final amountValue = detail.contactAmount ?? 0;
    final amountCtrl = TextEditingController(
        text: amountValue == 0
            ? ''
            : amountValue
                .toStringAsFixed(2)
                .replaceFirst(RegExp(r'\.?0+$'), ''));
    int status = detail.followStatus ?? 1;
    DateTime? nextTime = DateTime.tryParse(detail.upFollowTime ?? '');
    bool saving = false;

    const statusOptions = [
      {'value': 1, 'name': '初步接触'},
      {'value': 2, 'name': '待跟进'},
      {'value': 3, 'name': '跟进中'},
      {'value': 4, 'name': '意向客户'},
      {'value': 5, 'name': '失败'},
      {'value': 6, 'name': '完成跟进'},
    ];

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> pickNextTime() async {
            final now = DateTime.now();
            final date = await showDatePicker(
              context: ctx,
              initialDate: nextTime ?? now,
              firstDate: DateTime(now.year - 2),
              lastDate: DateTime(now.year + 5),
            );
            if (date == null || !mounted) return;
            final time = await showTimePicker(
              context: ctx,
              initialTime: nextTime != null
                  ? TimeOfDay.fromDateTime(nextTime!)
                  : TimeOfDay.now(),
            );
            if (time == null) return;
            setSheetState(() {
              nextTime = DateTime(
                  date.year, date.month, date.day, time.hour, time.minute);
            });
          }

          Future<void> submit() async {
            final title = titleCtrl.text.trim();
            if (title.isEmpty) {
              _showToast('请填写跟进标题');
              return;
            }
            final amountText = amountCtrl.text.trim();
            final amount = amountText.isEmpty ? 0.0 : double.tryParse(amountText);
            if (amount == null || amount < 0) {
              _showToast('请输入正确的报价金额');
              return;
            }
            setSheetState(() => saving = true);
            final res = await FollowUpApi.update(widget.followUpId, {
              'content': title,
              'contact': contactCtrl.text.trim(),
              'contactMobile': mobileCtrl.text.trim(),
              'contactAmount': amount,
              'followStatus': status,
              if (nextTime != null) 'upFollowTime': _formatIsoTime(nextTime!),
            });
            if (!mounted) return;
            if (res.isSuccess) {
              Navigator.of(ctx).pop(true);
            } else {
              setSheetState(() => saving = false);
              _showToast(res.msg ?? '保存失败，请重试');
            }
          }

          Widget field(String label, TextEditingController ctrl,
              {String? hint,
              int maxLength = 30,
              TextInputType? keyboardType}) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFF8E8E93))),
                const SizedBox(height: 6),
                TextField(
                  controller: ctrl,
                  enabled: !saving,
                  maxLength: maxLength,
                  keyboardType: keyboardType,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: hint,
                    filled: true,
                    fillColor: const Color(0xFFF2F2F7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            );
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('编辑跟进',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w600)),
                      ),
                      IconButton(
                        onPressed:
                            saving ? null : () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  field('跟进标题', titleCtrl, hint: '不超过20个字', maxLength: 20),
                  field('联系人', contactCtrl, maxLength: 30),
                  field('联系电话', mobileCtrl,
                      maxLength: 18,
                      keyboardType: TextInputType.phone),
                  field('报价（元）', amountCtrl,
                      maxLength: 12,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true)),
                  const Text('跟进状态',
                      style: TextStyle(
                          fontSize: 13, color: Color(0xFF8E8E93))),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: statusOptions.map((opt) {
                      final value = opt['value'] as int;
                      final selected = status == value;
                      return GestureDetector(
                        onTap: saving
                            ? null
                            : () => setSheetState(() => status = value),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: selected
                                ? const Color(0xFF007AFF).withValues(alpha: 0.12)
                                : const Color(0xFFF2F2F7),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? const Color(0xFF007AFF).withValues(alpha: 0.4)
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
                  const SizedBox(height: 16),
                  const Text('下次跟进时间',
                      style: TextStyle(
                          fontSize: 13, color: Color(0xFF8E8E93))),
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: saving ? null : pickNextTime,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F2F7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              nextTime == null
                                  ? '未设置'
                                  : _formatTime(nextTime!.toIso8601String()),
                              style: TextStyle(
                                fontSize: 15,
                                color: nextTime == null
                                    ? const Color(0xFFC7C7CC)
                                    : const Color(0xFF3C3C43),
                              ),
                            ),
                          ),
                          const Icon(Icons.calendar_today_outlined,
                              size: 18, color: Color(0xFF8E8E93)),
                        ],
                      ),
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
                          : const Text('保存'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    titleCtrl.dispose();
    contactCtrl.dispose();
    mobileCtrl.dispose();
    amountCtrl.dispose();
    if (ok == true && mounted) {
      _showToast('跟进已更新');
      await _loadDetail();
    }
  }

  /// 删除跟进（软删除，需二次确认）
  Future<void> _confirmDelete() async {
    final detail = _detail;
    if (detail == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除跟进'),
        content: Text(
            '确认删除「${(detail.content ?? '').isEmpty ? '该跟进' : detail.content}」？删除后列表中不再显示。'),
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

    final res = await FollowUpApi.delete(widget.followUpId);
    if (!mounted) return;
    if (!res.isSuccess) {
      _showToast(res.msg ?? '删除失败，请重试');
      return;
    }
    _showToast('跟进已删除');
    // 返回上一页，列表页会在返回后自动刷新
    if (context.canPop()) {
      context.pop();
    }
  }

  // ========== 工具方法 ==========

  String _formatTime(String? time) {
    if (time == null || time.isEmpty) return '-';
    try {
      final dt = DateTime.parse(time).toLocal();
      final y = dt.year.toString();
      final M = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return '$y-$M-$d $h:$m';
    } catch (_) {
      return time.length >= 19 ? time.substring(0, 19) : time;
    }
  }

  String _formatDate(String? time) {
    if (time == null || time.isEmpty) return '';
    try {
      final dt = DateTime.parse(time).toLocal();
      final M = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return '$M-$d $h:$m';
    } catch (_) {
      return time.length >= 16 ? time.substring(5, 16) : time;
    }
  }

  /// 数字转中文大写金额（与小程序一致）
  String _convertToChinese(dynamic money) {
    if (money == null || money.toString().isEmpty) return '';
    final num = double.tryParse(money.toString());
    if (num == null || num == 0) return '零元整';

    const cnNums = ['零', '壹', '贰', '叁', '肆', '伍', '陆', '柒', '捌', '玖'];
    const cnIntRadice = ['', '拾', '佰', '仟'];
    const cnIntUnits = ['', '万', '亿', '兆'];
    const cnDecUnits = ['角', '分'];
    const cnInteger = '整';
    const cnIntLast = '元';
    const maxNum = 9999999999999999.99;

    if (num >= maxNum) return '金额过大';

    String chineseStr = '';
    final parts = num.toString().split('.');
    final integerNum = int.parse(parts[0]);
    final decimalNum = parts.length > 1 ? parts[1].substring(0, min(2, parts[1].length)) : '';

    // 处理整数部分
    if (integerNum > 0) {
      int zeroCount = 0;
      final intLen = integerNum.toString().length;
      for (int i = 0; i < intLen; i++) {
        final n = int.parse(integerNum.toString()[i]);
        final p = intLen - i - 1;
        final q = p ~/ 4;
        final m = p % 4;
        if (n == 0) {
          zeroCount++;
        } else {
          if (zeroCount > 0) {
            chineseStr += cnNums[0];
          }
          zeroCount = 0;
          chineseStr += cnNums[n] + cnIntRadice[m];
        }
        if (m == 0 && zeroCount < 4) {
          chineseStr += cnIntUnits[q];
        }
      }
      chineseStr += cnIntLast;
    }

    // 处理小数部分
    if (decimalNum.isNotEmpty) {
      for (int i = 0; i < decimalNum.length; i++) {
        final n = int.parse(decimalNum[i]);
        if (n != 0) {
          chineseStr += cnNums[n] + cnDecUnits[i];
        }
      }
    }

    if (chineseStr.isEmpty) {
      chineseStr += cnNums[0] + cnIntLast + cnInteger;
    } else if (decimalNum.isEmpty) {
      chineseStr += cnInteger;
    }

    return chineseStr;
  }

  // ========== 创建意向单 ==========

  Future<void> _createIntent() async {
    if (_intentLoading) return;
    final detail = _detail;
    if (detail == null) return;
    if ((detail.customerId == null || detail.customerId == 0) &&
        detail.companyName.isEmpty) {
      _showToast('客户信息不完整');
      return;
    }
    final amount = detail.contactAmount ?? 0;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('生成意向单'),
        content: Text(
            '客户：${detail.companyName}\n初步报价：¥$amount\n\n确认后将创建意向单，后续可挂下游生产/采购，合同补录后自动回填。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认生成')),
        ],
      ),
    );
    if (confirm != true) return;
    if (_intentLoading) return;

    setState(() => _intentLoading = true);
    final payload = {
      'customerId': detail.customerId,
      'customerName': detail.companyName,
      'followId': widget.followUpId,
      'productName': detail.content ?? detail.companyName,
      'status': '0',
    };
    final res = await IntentApi.create(payload);
    setState(() => _intentLoading = false);
    if (res.isSuccess && mounted) {
      final r = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('意向单已生成'),
          content: const Text(
              '可稍后在"我的-我的意向单"中补录合同。是否立即前往？'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('稍后')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('去看看')),
          ],
        ),
      );
      if (r == true && mounted) {
        context.push('/intent-list');
      } else if (mounted) {
        _showToast('意向单已保存');
      }
    } else if (mounted) {
      _showToast(res.msg ?? '生成失败，请稍后重试');
    }
  }

  void _showToast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg, duration: const Duration(seconds: 2));
  }

  // ========== Build ==========

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(
          title: '跟进详情',
          actions: [
            if (_detail != null)
              GestureDetector(
                onTap: _showMoreSheet,
                behavior: HitTestBehavior.opaque,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.more_horiz,
                      size: 22, color: Color(0xFF007AFF)),
                ),
              ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _detail == null
              ? _buildErrorState()
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                  child: Column(
                    children: [
                      _buildInfoCard(),
                      _buildNextFollowUpCard(),
                      // 完成跟进后不可再添加跟进记录
                      if (_detail!.followStatus != 6) _buildAddRecordButton(),
                      // 完成跟进、失败后不可再创建合同/意向单；合同已生效后也不再显示
                      if (_detail!.followStatus != null &&
                          _detail!.followStatus != 5 &&
                          _detail!.followStatus != 6 &&
                          _detail!.followStatus != 7 &&
                          _detail!.contractStatus != 1)
                        _buildContractActions(),
                      _buildTimeline(),
                    ],
                  ),
                ),
    );
  }

  // ========== 基本信息卡片 ==========

  Widget _buildInfoCard() {
    final detail = _detail!;
    final statusColor = Color(detail.statusColorHex);
    final statusBg = statusColor.withValues(alpha: 0.15);
    final amount = detail.contactAmount ?? 0;
    final amountChinese = _convertToChinese(amount);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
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
        border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题 + 状态
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  detail.content ?? '跟进记录',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1C1C1E),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: statusColor.withValues(alpha: 0.2)),
                ),
                child: Text(
                  detail.statusName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 公司信息
          _buildInfoRow('🏢', detail.companyName.isNotEmpty ? detail.companyName : '-'),
          _buildInfoRow('👤', detail.contact ?? '-'),
          if (detail.contactMobile != null && detail.contactMobile!.isNotEmpty)
            GestureDetector(
              onTap: () {/* 拨打电话 - 移动端系统调用 */},
              child: _buildInfoRow('📱', detail.contactMobile!,
                  valueColor: const Color(0xFF007AFF)),
            ),
          // 报价行
          Row(
            children: [
              const Text('💰', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              const Text('初步报价：',
                  style: TextStyle(fontSize: 15, color: Color(0xFF3C3C43))),
              Text(
                '¥${amount.toInt()}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF34C759),
                ),
              ),
              const Spacer(),
              // 完成跟进后不可再修改报价
              if (_detail!.followStatus != 6)
                GestureDetector(
                  onTap: _showAmountModalSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('✏️', style: TextStyle(fontSize: 14)),
                        SizedBox(width: 4),
                        Text('修改',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF007AFF))),
                      ],
                    ),
                  ),
                ),
            ],
          ),

          // 中文金额
          if (amountChinese.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 28),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFF5E6), Color(0xFFFFF9F0)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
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
            ),

          // 报价历史轨迹
          if (_amountHistory.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 28),
              child: Row(
                children: [
                  const Text('报价轨迹：',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF8E8E93))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        gradient: const LinearGradient(
                          colors: [Color(0xFFE8F4FF), Color(0xFFF0F8FF)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _buildHistoryChain(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // 分割线 + 负责人（姓名与操作按钮拆两行，避免长名字被挤压换行）
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.only(top: 16),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0x0D000000), width: 0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('当前负责人',
                    style: TextStyle(fontSize: 13, color: Color(0xFF8E8E93))),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF5856D6), Color(0xFF7B79E8)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: Text(
                          detail.handler?.isNotEmpty == true
                              ? detail.handler!.characters.first
                              : '?',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        detail.handler ?? '用户',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1C1C1E),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _buildOwnerAction(
                        icon: Icons.swap_horiz_rounded,
                        label: '转移',
                        color: const Color(0xFF5856D6),
                        onTap: _showTransferSheet,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildOwnerAction(
                        icon: Icons.person_add_alt_1_rounded,
                        label: '指派',
                        color: const Color(0xFF007AFF),
                        onTap: _showAssignModalSheet,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 负责人操作按钮（转移/指派）：两枚等宽按钮，不再与姓名抢同一行
  Widget _buildOwnerAction({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 38,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: color)),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildHistoryChain() {
    final list = <Widget>[];
    if (_amountHistory.isEmpty) return list;
    // 最早的价格
    final first = _amountHistory.last;
    list.add(Text(
      '${first.oldAmount.toInt()}',
      style: const TextStyle(
          fontSize: 13, color: Color(0xFF8E8E93), fontWeight: FontWeight.w500),
    ));
    list.add(const Padding(
      padding: EdgeInsets.symmetric(horizontal: 2),
      child: Text('→',
          style: TextStyle(fontSize: 12, color: Color(0xFFC7C7CC))),
    ));
    // 倒序显示每次 newAmount
    for (int i = _amountHistory.length - 1; i >= 0; i--) {
      final item = _amountHistory[i];
      final isCurrent = i == 0;
      list.add(Text(
        '${item.newAmount.toInt()}',
        style: TextStyle(
          fontSize: 13,
          fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
          color: isCurrent ? const Color(0xFF007AFF) : const Color(0xFF8E8E93),
        ),
      ));
      if (i > 0) {
        list.add(const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2),
          child: Text('→',
              style: TextStyle(fontSize: 12, color: Color(0xFFC7C7CC))),
        ));
      }
    }
    return list;
  }

  Widget _buildInfoRow(String icon, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Text(icon, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 15,
                color: valueColor ?? const Color(0xFF3C3C43),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ========== 下次跟进卡片 ==========

  Widget _buildNextFollowUpCard() {
    final detail = _detail!;
    // 查找时间线中最新一条内容的 nextFollowTime
    String? nextTime;
    String? nextDesc;
    if (detail.followContentList.isNotEmpty) {
      final first = detail.followContentList.first;
      nextTime = first.nextFollowTime;
      nextDesc = first.nextFollowDesc;
    }
    if (nextTime == null && detail.upFollowTime != null) {
      nextTime = detail.upFollowTime;
    }
    if (nextTime == null && nextDesc == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF007AFF).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF007AFF).withValues(alpha: 0.12),
            blurRadius: 32,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: const Color(0xFF007AFF).withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border.all(color: const Color(0xFF007AFF).withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('📅', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              const Text(
                '下次跟进安排',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF007AFF),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('🕐', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 8),
              Text(
                nextTime != null ? _formatTime(nextTime) : '未安排',
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF3C3C43),
                ),
              ),
            ],
          ),
          if (nextDesc != null && nextDesc.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 24),
              child: Text(
                nextDesc,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF3C3C43),
                  height: 1.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ========== 添加跟进记录按钮 ==========

  /// 追加一条沟通记录：写 t_follow_content，不新建跟进主记录
  Future<void> _showAddContentSheet() async {
    final contentCtrl = TextEditingController();
    final nextCtrl = TextEditingController();
    final draft = MediaAttachmentDraft();
    bool saving = false;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> submit() async {
            final desc = contentCtrl.text.trim();
            final next = nextCtrl.text.trim();
            if (desc.isEmpty && next.isEmpty && draft.isEmpty) {
              _showToast('请填写跟进内容');
              return;
            }
            setSheetState(() => saving = true);
            final res = await FollowUpApi.addContent(widget.followUpId, {
              'followDesc': desc,
              'nextFollowDesc': next,
              // 图片/语音此前只能在新建跟进时上传，追加记录一直是空的
              'images': draft.imageUrls,
              'voices': draft.voicePayload,
            });
            if (!mounted) return;
            if (res.isSuccess) {
              Navigator.of(ctx).pop(true);
            } else {
              setSheetState(() => saving = false);
              _showToast(res.msg ?? '保存失败，请重试');
            }
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('添加跟进记录',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w600)),
                    ),
                    IconButton(
                      onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: contentCtrl,
                  maxLines: 4,
                  // t_follow_content.follow_desc 为 varchar(255)，超长会被数据库截断
                  maxLength: 255,
                  enabled: !saving,
                  contextMenuBuilder: chineseContextMenuBuilder,
                  decoration: InputDecoration(
                    hintText: '本次沟通内容',
                    filled: true,
                    fillColor: const Color(0xFFF2F2F7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nextCtrl,
                  maxLines: 2,
                  maxLength: 255,
                  enabled: !saving,
                  contextMenuBuilder: chineseContextMenuBuilder,
                  decoration: InputDecoration(
                    hintText: '下次跟进内容（可选）',
                    filled: true,
                    fillColor: const Color(0xFFF2F2F7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // 图片 / 语音附件（以前只能在新建跟进时上传，追加记录一直是空的）
                MediaAttachmentEditor(
                  draft: draft,
                  onChanged: () => setSheetState(() {}),
                ),
                const SizedBox(height: 16),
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
                        : const Text('保存'),
                  ),
                ),
              ],
              ),
            ),
          );
        },
      ),
    );

    contentCtrl.dispose();
    nextCtrl.dispose();
    if (ok == true && mounted) {
      _showToast('跟进记录已添加');
      await _loadDetail();
    }
  }

  Widget _buildAddRecordButton() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF007AFF).withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: const Color(0xFF5AC8FA).withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: _showAddContentSheet,
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('+',
                  style: TextStyle(
                      fontSize: 20,
                      color: Colors.white,
                      fontWeight: FontWeight.w600)),
              SizedBox(width: 8),
              Text('添加跟进记录',
                  style: TextStyle(
                      fontSize: 16,
                      color: Colors.white,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  // ========== 创建合同 / 生成意向单 ==========

  Widget _buildContractActions() {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        children: [
          Expanded(
            child: _buildGradientButton(
              '📄',
              '创建合同',
              const [Color(0xFF5856D6), Color(0xFF7B79E8)],
              () {
                // 跳转新建合同页（携带跟进ID自动预填并关联）
                context.push('/contract/create?followId=${widget.followUpId}');
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildGradientButton(
              _intentLoading ? '⏳' : '⚡',
              _intentLoading ? '生成中...' : '生成意向单',
              const [Color(0xFFFF9500), Color(0xFFFFB34A)],
              _intentLoading ? null : _createIntent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGradientButton(
      String icon, String text, List<Color> colors, VoidCallback? onTap) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(colors: colors),
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: colors.last.withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(icon,
                  style: const TextStyle(fontSize: 20, color: Colors.white)),
              const SizedBox(width: 8),
              Text(text,
                  style: const TextStyle(
                      fontSize: 16,
                      color: Colors.white,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  // ========== 跟进记录时间线 ==========

  Widget _buildTimeline() {
    final list = _detail!.followContentList;
    if (list.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 16),
            child: Text(
              '跟进记录（${list.length}）',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1C1C1E),
              ),
            ),
          ),
          ...List.generate(list.length, (index) {
            final item = list[index];
            return _buildTimelineItem(item, index, list.length);
          }),
        ],
      ),
    );
  }

  Widget _buildTimelineItem(
      FollowUpContent item, int index, int total) {
    return IntrinsicHeight(
      child: Padding(
        padding: const EdgeInsets.only(left: 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 时间线左侧：圆点 + 线条
            SizedBox(
              width: 32,
              child: Column(
                children: [
                  Container(
                    width: 16,
                    height: 16,
                    margin: const EdgeInsets.only(top: 8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: index == 0
                          ? const LinearGradient(
                              colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : null,
                      color: index == 0
                          ? null
                          : const Color(0xFF8E8E93),
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: index == 0
                          ? [
                              BoxShadow(
                                color: const Color(0xFF007AFF).withValues(alpha: 0.4),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                  ),
                  if (index < total - 1)
                    Expanded(
                      child: Container(
                        width: 2,
                        color: const Color(0xFFE5E5EA),
                      ),
                    ),
                ],
              ),
            ),
            // 记录卡片
            const SizedBox(width: 0),
            Expanded(
              child: Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(24),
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
                  border: Border.all(
                      color: Colors.white.withValues(alpha: 0.8), width: 0.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 头部：头像 + 昵称 + 时间
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF5856D6), Color(0xFF7B79E8)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Center(
                            child: Text(
                              item.userNickname.isNotEmpty
                                  ? item.userNickname.characters.first
                                  : '?',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.userNickname,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF1C1C1E),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text('🕐', style: TextStyle(fontSize: 14)),
                        const SizedBox(width: 4),
                        Text(
                          _formatDate(item.createTime),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF8E8E93),
                          ),
                        ),
                      ],
                    ),
                    // 文字内容
                    if (item.followDesc.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        item.followDesc,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF3C3C43),
                          height: 1.6,
                        ),
                      ),
                    ],
                    // 图片
                    if (item.images.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Text('🖼️', style: TextStyle(fontSize: 16)),
                          const SizedBox(width: 8),
                          Text(
                            '图片附件 (${item.images.length})',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF8E8E93),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: item.images.map((img) {
                          return GestureDetector(
                            onTap: () {
                              _showImagePreview(img.imagePath);
                            },
                            child: Container(
                              width: 105,
                              height: 105,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                color: const Color(0xFFF2F2F7),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.network(
                                  img.imagePath,
                                  fit: BoxFit.cover,
                                  errorBuilder:
                                      (context, error, stackTrace) {
                                    return const Center(
                                      child: Icon(Icons.image_outlined,
                                          color: Color(0xFFC7C7CC)),
                                    );
                                  },
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                    // 语音
                    if (item.voices.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Text('🎤', style: TextStyle(fontSize: 16)),
                          const SizedBox(width: 8),
                          Text(
                            '语音记录 (${item.voices.length})',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF8E8E93),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...item.voices.map((voice) {
                        final isPlaying = _playingVoiceId == voice.id;
                        return GestureDetector(
                          onTap: () async {
                            if (_playingVoiceId == voice.id) {
                              await _audioPlayer.stop();
                              setState(() {
                                _playingVoiceId = null;
                                _playingProgress = 0;
                              });
                            } else {
                              await _audioPlayer.stop();
                              final path = voice.voicePath.trim();
                              if (path.isEmpty) {
                                AppToast.show(context, '语音文件路径为空', type: AppToastType.error);
                                return;
                              }
                              try {
                                await _audioPlayer.play(UrlSource(path));
                                setState(() {
                                  _playingVoiceId = voice.id;
                                  _playingProgress = 0;
                                });
                              } catch (e) {
                                AppToast.show(context, '语音播放失败: $e', type: AppToastType.error);
                              }
                            }
                          },
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: isPlaying
                                  ? const Color(0xFF007AFF).withValues(alpha: 0.1)
                                  : const Color(0xFFF2F2F7).withValues(alpha: 0.8),
                              border: isPlaying
                                  ? Border.all(
                                      color: const Color(0xFF007AFF)
                                          .withValues(alpha: 0.3))
                                  : null,
                            ),
                            child: Row(
                              children: [
                                // 播放按钮
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    gradient: isPlaying
                                        ? const LinearGradient(
                                            colors: [
                                              Color(0xFF34C759),
                                              Color(0xFF30D158)
                                            ],
                                          )
                                        : const LinearGradient(
                                            colors: [
                                              Color(0xFF007AFF),
                                              Color(0xFF5AC8FA)
                                            ],
                                          ),
                                  ),
                                  child: Center(
                                    child: isPlaying
                                        ? _buildWaveform()
                                        : const Text('▶',
                                            style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 16)),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                // 语音信息
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            '语音 ${item.voices.indexOf(voice) + 1}',
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w500,
                                              color: Color(0xFF1C1C1E),
                                            ),
                                          ),
                                          if (isPlaying)
                                            const Text(
                                              '播放中',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Color(0xFF34C759),
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      // 进度条
                                      Container(
                                        height: 3,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(2),
                                          color: const Color(0xFF000000)
                                              .withValues(alpha: 0.08),
                                        ),
                                        child: FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor: _playingVoiceId ==
                                                  voice.id
                                              ? _playingProgress / 100
                                              : 0,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                              color: const Color(0xFF007AFF),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${voice.voiceDuration} 秒',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF8E8E93),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                    // 下次跟进安排（记录内的）
                    if (item.nextFollowTime != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          color: const Color(0xFF007AFF).withValues(alpha: 0.05),
                          border: Border.all(
                              color: const Color(0xFF007AFF).withValues(alpha: 0.15)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Text('📅',
                                    style: TextStyle(fontSize: 14)),
                                const SizedBox(width: 8),
                                Text(
                                  '下次跟进',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF007AFF),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _formatTime(item.nextFollowTime),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF8E8E93),
                                  ),
                                ),
                              ],
                            ),
                            if (item.nextFollowDesc != null &&
                                item.nextFollowDesc!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.only(left: 20),
                                child: Text(
                                  item.nextFollowDesc!,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF5E5E5E),
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    // 底部
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.only(top: 12),
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(
                              color: Color(0x0D000000), width: 0.5),
                        ),
                      ),
                      child: const Text(
                        '已提交，不可修改',
                        style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWaveform() {
    return SizedBox(
      height: 20,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildWaveBar(10),
          _buildWaveBar(16),
          _buildWaveBar(12),
          _buildWaveBar(8),
        ],
      ),
    );
  }

  Widget _buildWaveBar(double height) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Container(
        width: 3,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2),
          color: Colors.white,
        ),
      ),
    );
  }

  // ========== 图片预览 ==========

  void _showImagePreview(String url) {
    if (url.isEmpty) return;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black.withValues(alpha: 0.95),
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.broken_image, color: Colors.white54, size: 48),
                          SizedBox(height: 16),
                          Text('图片加载失败', style: TextStyle(color: Colors.white54)),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            Positioned(
              top: 60,
              right: 20,
              child: GestureDetector(
                onTap: () => Navigator.pop(ctx),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 24),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ========== 报价修改弹窗 ==========

  Future<void> _showAmountModalSheet() async {
    // 先更新当前报价中文
    final amount = _detail?.contactAmount ?? 0;
    _currentAmountChinese = _convertToChinese(amount);
    _newAmountController.text = amount.toString();
    _newAmountChinese = _convertToChinese(amount);
    _reasonController.text = '';

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _buildAmountModalContent(ctx),
    );

    if (result == true) {
      await _loadDetail();
    }
  }

  Widget _buildAmountModalContent(BuildContext ctx) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(ctx).size.height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 头部
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Color(0xFFE5E5EA), width: 0.5),
              ),
            ),
            child: Row(
              children: [
                const Text('💰', style: TextStyle(fontSize: 24)),
                const SizedBox(width: 8),
                const Text('修改报价',
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w600)),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(ctx),
                  child: const Text('×',
                      style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w300,
                          color: Color(0xFF8E8E93))),
                ),
              ],
            ),
          ),
          // 内容
          Flexible(
            child: GestureDetector(
              onTap: () => FocusScope.of(ctx).unfocus(),
              child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 当前报价
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE8F4FF), Color(0xFFF0F8FF)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('当前报价',
                            style: TextStyle(
                                fontSize: 14, color: Color(0xFF8E8E93))),
                        Text(
                          '￥${(_detail?.contactAmount ?? 0).toInt()}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF007AFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 当前报价中文
                  if (_currentAmountChinese.isNotEmpty)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFF5E6), Color(0xFFFFF9F0)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                      ),
                      child: Text(
                        _currentAmountChinese,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFF9500),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  // 新报价
                  const Text('新报价 *',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF1C1C1E))),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _newAmountController,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    // 文本选择工具条强制中文
                    contextMenuBuilder: chineseContextMenuBuilder,
                    decoration: InputDecoration(
                      hintText: '请输入新的报价金额',
                      filled: true,
                      fillColor: const Color(0xFFF2F2F7),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                    ),
                    onChanged: (v) {
                      setState(() {
                        _newAmountChinese = _convertToChinese(v);
                      });
                    },
                  ),
                  if (_newAmountChinese.isNotEmpty)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFF5E6), Color(0xFFFFF9F0)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                      ),
                      child: Text(
                        _newAmountChinese,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFF9500),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  // 修改原因
                  const Text('修改原因 *',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF1C1C1E))),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _reasonController,
                    maxLines: 3,
                    // 文本选择工具条强制中文
                    contextMenuBuilder: chineseContextMenuBuilder,
                    decoration: InputDecoration(
                      hintText: '请说明修改原因，如：与客户深入沟通后调整',
                      filled: true,
                      fillColor: const Color(0xFFF2F2F7),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                    ),
                  ),
                  // 修改历史
                  if (_amountHistory.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.only(top: 20),
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(
                              color: Color(0xFFE5E5EA), width: 0.5),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('📄 修改历史',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1C1C1E))),
                          const SizedBox(height: 12),
                          ..._amountHistory.map((h) => Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: const Color(0xFFF2F2F7),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(h.nickName,
                                            style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                                color: Color(0xFF1C1C1E))),
                                        Text(
                                          _formatDate(h.createTime),
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF8E8E93)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Text('￥${h.oldAmount.toInt()}',
                                            style: const TextStyle(
                                                fontSize: 14,
                                                color: Color(0xFFFF3B30),
                                                decoration: TextDecoration
                                                    .lineThrough)),
                                        const SizedBox(width: 8),
                                        const Text('→',
                                            style: TextStyle(
                                                fontSize: 14,
                                                color: Color(0xFF8E8E93))),
                                        const SizedBox(width: 8),
                                        Text('￥${h.newAmount.toInt()}',
                                            style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF34C759))),
                                      ],
                                    ),
                                    if (h.changeReason.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(h.changeReason,
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF8E8E93))),
                                    ],
                                  ],
                                ),
                              )),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          ),
          // 底部按钮
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0xFFE5E5EA), width: 0.5),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF2F2F7),
                        foregroundColor: const Color(0xFF1C1C1E),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        elevation: 0,
                      ),
                      child: const Text('取消',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w500)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StatefulBuilder(
                    builder: (context, setLocalState) {
                      return SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () async {
                            final newAmountText =
                                _newAmountController.text.trim();
                            final reason = _reasonController.text.trim();

                            if (newAmountText.isEmpty) {
                              _showToast('请输入新报价');
                              return;
                            }
                            final newAmountNum =
                                double.tryParse(newAmountText);
                            if (newAmountNum == null || newAmountNum < 0) {
                              _showToast('请输入有效的金额');
                              return;
                            }
                            if (reason.isEmpty) {
                              _showToast('请输入修改原因');
                              return;
                            }

                            final params = {
                              'followId': widget.followUpId,
                              'oldAmount': _detail?.contactAmount ?? 0,
                              'newAmount': newAmountNum,
                              'changeReason': reason,
                            };
                            setLocalState(() => _assignLoading = true);
                            final res =
                                await FollowUpApi.updateAmount(params);
                            setLocalState(() => _assignLoading = false);
                            if (res.isSuccess && mounted) {
                              _showToast('修改成功');
                              Navigator.pop(ctx, true);
                            } else if (mounted) {
                              _showToast(res.msg ?? '修改失败');
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF007AFF),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                            elevation: 4,
                            shadowColor:
                                const Color(0xFF007AFF).withValues(alpha: 0.3),
                          ),
                          child: _assignLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('确认修改',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500)),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ========== 指派弹窗 ==========

  Future<void> _showAssignModalSheet() async {
    // 先加载用户列表
    await _loadUsers();
    if (!mounted) return;

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _buildAssignModalContent(ctx),
    );

    if (result == true) {
      // 刷新详情和已指派用户
      await _loadDetail();
      await _loadAssignedUsers();
    }
  }

  Widget _buildAssignModalContent(BuildContext ctx) {
    // 本地状态
    final localSelectedIds = List<int>.from(_selectedMemberIds);

    return StatefulBuilder(
      builder: (context, setLocalState) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 头部
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom:
                        BorderSide(color: Color(0xFFE5E5EA), width: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        color: const Color(0xFF007AFF),
                      ),
                      child: const Center(
                        child: Text('👥', style: TextStyle(fontSize: 20)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text('指派跟进人',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: const Text('×',
                          style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w300,
                              color: Color(0xFF8E8E93))),
                    ),
                  ],
                ),
              ),
              // 内容
              Flexible(
                child: Column(
                  children: [
                    // 全选/取消全选
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                      child: GestureDetector(
                        onTap: () {
                          setLocalState(() {
                            if (localSelectedIds.length == _users.length) {
                              localSelectedIds.clear();
                            } else {
                              localSelectedIds
                                  .addAll(_users.map((u) => u.userId));
                            }
                          });
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            color: Colors.white,
                            border:
                                Border.all(color: const Color(0xFFF2F2F7), width: 2),
                          ),
                          child: Row(
                            children: [
                              Text(
                                '全选${localSelectedIds.isNotEmpty ? ' (${localSelectedIds.length}人)' : ''}',
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF1C1C1E)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // 用户列表
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                        child: Column(
                          children: _users.map((user) {
                            final isSelected =
                                localSelectedIds.contains(user.userId);
                            return GestureDetector(
                              onTap: () {
                                setLocalState(() {
                                  if (isSelected) {
                                    localSelectedIds.remove(user.userId);
                                  } else {
                                    localSelectedIds.add(user.userId);
                                  }
                                });
                              },
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  color: isSelected
                                      ? const Color(0xFFE8F4FF)
                                      : Colors.white,
                                  border: Border.all(
                                    color: isSelected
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
                                        borderRadius:
                                            BorderRadius.circular(20),
                                        color: isSelected
                                            ? const Color(0xFF007AFF)
                                            : const Color(0xFF5856D6),
                                      ),
                                      child: Center(
                                        child: Text(
                                          user.nickName.isNotEmpty
                                              ? user.nickName.characters.first
                                              : '?',
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    // 名称+职位
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            user.nickName,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w500,
                                              color: Color(0xFF1C1C1E),
                                            ),
                                          ),
                                          if (user.postName != null &&
                                              user.postName!.isNotEmpty)
                                            Text(
                                              user.postName!,
                                              style: const TextStyle(
                                                fontSize: 14,
                                                color: Color(0xFF8E8E93),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    // 选中勾
                                    if (isSelected)
                                      Container(
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          color: const Color(0xFF007AFF),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFF007AFF)
                                                  .withValues(alpha: 0.3),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: const Center(
                                          child: Text('✓',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 14,
                                                  fontWeight:
                                                      FontWeight.w600)),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    // 底部按钮
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(
                              color: Color(0xFFE5E5EA), width: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: ElevatedButton(
                                onPressed: () => Navigator.pop(ctx),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFF2F2F7),
                                  foregroundColor: const Color(0xFF1C1C1E),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  elevation: 0,
                                ),
                                child: const Text('取消',
                                    style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w500)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: ElevatedButton(
                                onPressed: _assignLoading
                                    ? null
                                    : () async {
                                        setLocalState(
                                            () => _assignLoading = true);
                                        final params = {
                                          'followId': widget.followUpId,
                                          'userIds': localSelectedIds,
                                        };
                                        final res = await FollowUpApi
                                            .assignUsers(params);
                                        setLocalState(
                                            () => _assignLoading = false);
                                        if (res.isSuccess && mounted) {
                                          _selectedMemberIds =
                                              localSelectedIds;
                                          _showToast('指派成功');
                                          Navigator.pop(ctx, true);
                                        } else if (mounted) {
                                          _showToast(
                                              res.msg ?? '指派失败');
                                        }
                                      },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF007AFF),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  elevation: 4,
                                  shadowColor: const Color(0xFF007AFF)
                                      .withValues(alpha: 0.3),
                                ),
                                child: _assignLoading
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Text('确认指派',
                                        style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
