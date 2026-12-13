import 'dart:math';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../../common/components/nav_bar.dart';
import '../../api/follow_up_api.dart';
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
  bool _loading = true;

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
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    await Future.wait([
      _loadDetail(),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadDetail() async {
    final res = await FollowUpApi.detail(widget.followUpId);
    if (res.isSuccess && res.data != null && mounted) {
      setState(() {
        _detail = FollowUpDetail.fromJson(res.data!);
      });
    }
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

  // ========== Build ==========

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: const NavBar(title: '跟进详情'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _detail == null
              ? const Center(child: Text('跟进记录不存在'))
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                  child: Column(
                    children: [
                      _buildInfoCard(),
                      _buildNextFollowUpCard(),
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
    final statusBg = statusColor.withOpacity(0.15);
    final amount = detail.contactAmount ?? 0;
    final amountChinese = _convertToChinese(amount);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 32,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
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
                  border: Border.all(color: statusColor.withOpacity(0.2)),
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

          // 分割线 + 负责人
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.only(top: 16),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0x0D000000), width: 0.5),
              ),
            ),
            child: Row(
              children: [
                const Text('当前负责人：',
                    style: TextStyle(fontSize: 14, color: Color(0xFF8E8E93))),
                const SizedBox(width: 8),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF5856D6), Color(0xFF7B79E8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Text(
                      detail.handler?.isNotEmpty == true
                          ? detail.handler!.characters.first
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
                    detail.handler ?? '用户',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1C1C1E),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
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
        color: const Color(0xFF007AFF).withOpacity(0.08),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF007AFF).withOpacity(0.12),
            blurRadius: 32,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: const Color(0xFF007AFF).withOpacity(0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border.all(color: const Color(0xFF007AFF).withOpacity(0.2)),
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
                                color: const Color(0xFF007AFF).withOpacity(0.4),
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
                  color: Colors.white.withOpacity(0.6),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 32,
                      offset: const Offset(0, 8),
                    ),
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                  border: Border.all(
                      color: Colors.white.withOpacity(0.8), width: 0.5),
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
                                  ? const Color(0xFF007AFF).withOpacity(0.1)
                                  : const Color(0xFFF2F2F7).withOpacity(0.8),
                              border: isPlaying
                                  ? Border.all(
                                      color: const Color(0xFF007AFF)
                                          .withOpacity(0.3))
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
                                              .withOpacity(0.08),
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
                          color: const Color(0xFF007AFF).withOpacity(0.05),
                          border: Border.all(
                              color: const Color(0xFF007AFF).withOpacity(0.15)),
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


}
