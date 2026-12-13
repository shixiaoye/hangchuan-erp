import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../../../common/api/upload_api.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/utils/chinese_context_menu.dart';
import '../../../common/utils/storage.dart';
import '../../api/customer_api.dart';
import '../../api/follow_up_api.dart';
import '../../models/follow_up.dart';
import '../../../common/components/app_toast.dart';

/// 跟进状态选项（与小程序一致）
final _statusOptions = <Map<String, dynamic>>[
  {'id': 1, 'name': '初步接触', 'color': 0xFF5AC8FA, 'bg': 0x265AC8FA},
  {'id': 2, 'name': '待跟进', 'color': 0xFF007AFF, 'bg': 0x26007AFF},
  {'id': 3, 'name': '跟进中', 'color': 0xFFFF9500, 'bg': 0x26FF9500},
  {'id': 4, 'name': '意向客户', 'color': 0xFF5856D6, 'bg': 0x265856D6},
  {'id': 5, 'name': '失败', 'color': 0xFFFF3B30, 'bg': 0x26FF3B30},
  {'id': 6, 'name': '完成跟进', 'color': 0xFF34C759, 'bg': 0x2634C759},
];

class FollowUpCreatePage extends StatefulWidget {
  final int? followId;
  final int? customerId;
  final String? companyName;
  final String? title;
  final String? contactName;
  final String? contactMobile;
  final int? status;

  const FollowUpCreatePage({
    super.key,
    this.followId,
    this.customerId,
    this.companyName,
    this.title,
    this.contactName,
    this.contactMobile,
    this.status,
  });

  @override
  State<FollowUpCreatePage> createState() => _FollowUpCreatePageState();
}

class _FollowUpCreatePageState extends State<FollowUpCreatePage> {
  final _contentController = TextEditingController();
  final _nextContentController = TextEditingController();
  int _newStatus = 0;
  bool _loading = false;
  // 是否已提交成功（防止退出时误存草稿）
  bool _submitted = false;

  // 草稿存储 key（按客户维度隔离，避免不同客户的草稿互相干扰）
  String get _draftKey =>
      'follow_up_draft_${widget.customerId ?? 'none'}';

  // 是否有值得暂存的用户输入
  bool get _hasDraftContent {
    if (_contentController.text.trim().isNotEmpty) return true;
    if (_nextContentController.text.trim().isNotEmpty) return true;
    if (_contactAmountController.text.trim().isNotEmpty) return true;
    if (_imageUrls.isNotEmpty || _voices.isNotEmpty) return true;
    if (_nextFollowUpDate != null) return true;
    if (_selectedCompanyId != null) return true;
    final title = _titleController.text.trim();
    return title.isNotEmpty && title != (widget.title ?? '');
  }

  // 图片附件（CDN URL）
  final List<String> _imageUrls = [];
  final _picker = ImagePicker();
  final Set<String> _uploadingImages = {};

  // ========== 录音 ==========
  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecorderReady = false;
  final List<Map<String, dynamic>> _voices = [];
  bool _isRecording = false;
  bool _isUploadingVoice = false;

  // ========== 语音转文字 ==========
  late stt.SpeechToText _speechToText;
  bool _isSpeechToTextAvailable = false;
  bool _isListening = false;
  String _recognizedText = '';

  // ========== 语音播放 ==========
  final _voicePlayer = AudioPlayer();
  int? _playingVoiceIndex;

  // 下次跟进时间
  DateTime? _nextFollowUpDate;
  TimeOfDay? _nextFollowUpTime;
  String? _nextFollowUpTimeStr;

  // 标题/公司/联系人 - 从参数获取
  final _titleController = TextEditingController();
  final _companyNameController = TextEditingController();
  final _contactNameController = TextEditingController();
  final _contactMobileController = TextEditingController();
  final _contactAmountController = TextEditingController();

  // 公司选择器
  List<Map<String, dynamic>> _companies = [];
  int? _selectedCompanyId;
  bool _loadingCompanies = false;

  // 中文大写金额
  String _chineseAmount = '';

  @override
  void initState() {
    super.initState();
    _titleController.text = widget.title ?? '';
    _companyNameController.text = widget.companyName ?? '';
    _contactNameController.text = widget.contactName ?? '';
    _contactMobileController.text = widget.contactMobile ?? '';
    _newStatus = widget.status ?? 0;

    // 监听报价输入变化
    _contactAmountController.addListener(_onAmountChanged);
    // 初始化语音转文字
    _speechToText = stt.SpeechToText();
    _initSpeechToText();

    // 初始化录音
    _initRecorder();

    // 语音播放完成处理
    _voicePlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingVoiceIndex = null);
    });

    // 如果有 followId，从 API 加载详情
    if (widget.followId != null) {
      _loadFollowDetail(widget.followId!);
    }

    // 新建模式下检测未提交的草稿，询问是否回填
    if (widget.followId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _maybeRestoreDraft();
      });
    }
  }

  Future<void> _initSpeechToText() async {
    final available = await _speechToText.initialize();
    if (mounted) setState(() => _isSpeechToTextAvailable = available);
  }

  Future<void> _initRecorder() async {
    final ready = await _audioRecorder.hasPermission();
    if (mounted) setState(() => _isRecorderReady = ready);
  }

  @override
  void dispose() {
    // 新建模式且未提交成功且有关键输入 → 自动暂存草稿
    if (!_submitted && widget.followId == null && _hasDraftContent) {
      _saveDraft();
    }
    _contentController.dispose();
    _nextContentController.dispose();
    _titleController.dispose();
    _companyNameController.dispose();
    _contactNameController.dispose();
    _contactMobileController.dispose();
    _contactAmountController.removeListener(_onAmountChanged);
    _contactAmountController.dispose();
    _audioRecorder.dispose();
    _speechToText.stop();
    _voicePlayer.dispose();
    super.dispose();
  }

  Future<void> _loadFollowDetail(int id) async {
    final res = await FollowUpApi.detail(id);
    if (res.isSuccess && res.data != null && mounted) {
      final detail = FollowUpDetail.fromJson(res.data!);
      setState(() {
        _titleController.text = detail.content ?? '';
        _companyNameController.text = detail.companyName;
        _contactNameController.text = detail.contact ?? '';
        _newStatus = detail.followStatus ?? 0;
      });
    }
  }

  int _charCount = 0;

  // ========== 草稿暂存 ==========

  /// 保存草稿到本地（退出时自动调用）
  void _saveDraft() {
    final draft = {
      'content': _contentController.text,
      'nextContent': _nextContentController.text,
      'title': _titleController.text,
      'companyName': _companyNameController.text,
      'companyId': _selectedCompanyId,
      'contactName': _contactNameController.text,
      'contactMobile': _contactMobileController.text,
      'amount': _contactAmountController.text,
      'status': _newStatus,
      'nextDate': _nextFollowUpDate?.toIso8601String(),
      'nextTimeHour': _nextFollowUpTime?.hour,
      'nextTimeMinute': _nextFollowUpTime?.minute,
      'nextTimeStr': _nextFollowUpTimeStr,
      'imageUrls': _imageUrls,
      'voices': _voices,
    };
    Storage.setString(_draftKey, jsonEncode(draft));
  }

  /// 进入页面时检测草稿，询问用户是否回填
  Future<void> _maybeRestoreDraft() async {
    if (widget.followId != null) return;
    final raw = Storage.getString(_draftKey);
    if (raw == null || raw.isEmpty || !mounted) return;
    final Map<String, dynamic> draft;
    try {
      draft = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    final shouldRestore = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('检测到未提交的草稿'),
        content: const Text('发现之前填写但未提交的跟进记录草稿，是否回填继续编辑？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('丢弃'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('回填'),
          ),
        ],
      ),
    );
    if (shouldRestore == null || !mounted) return;
    if (!shouldRestore) {
      // 用户选择丢弃 → 删除草稿，下次不再提示
      await Storage.remove(_draftKey);
      return;
    }

    // 回填草稿
    setState(() {
      _contentController.text = draft['content'] as String? ?? '';
      _nextContentController.text = draft['nextContent'] as String? ?? '';
      _titleController.text = draft['title'] as String? ?? '';
      _companyNameController.text = draft['companyName'] as String? ?? '';
      _selectedCompanyId = draft['companyId'] as int?;
      _contactNameController.text = draft['contactName'] as String? ?? '';
      _contactMobileController.text = draft['contactMobile'] as String? ?? '';
      _contactAmountController.text = draft['amount'] as String? ?? '';
      _newStatus = draft['status'] as int? ?? 0;
      final dateStr = draft['nextDate'] as String?;
      _nextFollowUpDate =
          dateStr != null ? DateTime.tryParse(dateStr) : null;
      final h = draft['nextTimeHour'] as int?;
      final m = draft['nextTimeMinute'] as int?;
      if (h != null && m != null) {
        _nextFollowUpTime = TimeOfDay(hour: h, minute: m);
      }
      _nextFollowUpTimeStr = draft['nextTimeStr'] as String?;
      _imageUrls
          .addAll((draft['imageUrls'] as List?)?.cast<String>() ?? []);
      _voices.addAll(
          (draft['voices'] as List?)?.cast<Map<String, dynamic>>() ?? []);
    });
  }

  // ========== 图片选择 ==========

  /// 弹出图片来源选择（拍照 / 相册）
  Future<void> _pickImage() async {
    if (_imageUrls.length >= 5) {
      _showToast('最多只能添加5张照片');
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _buildImageSourceSheet(ctx),
    );
    if (source == null) return;
    await _pickImageFromSource(source);
  }

  /// 图片来源底部弹窗
  Widget _buildImageSourceSheet(BuildContext ctx) {
    return Container(
      margin: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          const Text('选择图片来源',
              style: TextStyle(fontSize: 13, color: Color(0xFF8E8E93))),
          const SizedBox(height: 4),
          _sheetItem(ctx, '📷', '拍照', ImageSource.camera),
          _sheetItem(ctx, '🖼️', '从相册选择', ImageSource.gallery),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _sheetItem(
      BuildContext ctx, String icon, String label, ImageSource source) {
    return InkWell(
      onTap: () => Navigator.of(ctx).pop(source),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Text(icon, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 12),
            Text(label,
                style:
                    const TextStyle(fontSize: 16, color: Color(0xFF3C3C43))),
          ],
        ),
      ),
    );
  }

  /// 按来源选择并上传图片（统一走 OSS）
  Future<void> _pickImageFromSource(ImageSource source) async {
    final picked = await _picker.pickImage(source: source);
    if (picked == null) return;
    final file = File(picked.path);
    final tempId = picked.path;
    setState(() => _uploadingImages.add(tempId));
    final url = await UploadApi.uploadImage(file);
    if (mounted) {
      setState(() {
        _uploadingImages.remove(tempId);
        if (url != null && url.isNotEmpty) {
          _imageUrls.add(url);
        } else {
          _showToast('图片上传失败');
        }
      });
    }
  }

  void _removeImage(int index) {
    setState(() => _imageUrls.removeAt(index));
  }

  /// 图片放大预览
  void _showImagePreview(int index) {
    showDialog(
      context: context,
      barrierColor: Colors.black,
      builder: (ctx) {
        return Stack(
          children: [
            // 可缩放图片
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: Image.network(
                  _imageUrls[index],
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return const Center(
                      child: Text('图片加载失败',
                          style: TextStyle(color: Colors.white)),
                    );
                  },
                ),
              ),
            ),
            // 关闭按钮
            Positioned(
              top: 44,
              right: 16,
              child: GestureDetector(
                onTap: () => Navigator.of(ctx).pop(),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white24,
                  ),
                  child: const Center(
                    child: Icon(Icons.close, color: Colors.white, size: 22),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ========== 语音 ==========

  void _toggleRecording() async {
    if (!_isRecorderReady) {
      _showToast('录音权限未开启，请在设置中允许麦克风权限');
      return;
    }

    if (_isRecording) {
      // 停止录音
      HapticFeedback.lightImpact();
      final path = await _audioRecorder.stop();
      setState(() {
        _isRecording = false;
        _isUploadingVoice = true;
      });
      if (path != null && path.isNotEmpty) {
        // 获取录音时长
        int voiceDuration = 0;
        try {
          final player = AudioPlayer();
          await player.setSource(DeviceFileSource(path));
          final dur = await player.getDuration();
          if (dur != null) voiceDuration = dur.inSeconds;
          await player.dispose();
        } catch (_) {}

        final url = await UploadApi.uploadVoice(File(path));
        if (mounted) {
          setState(() {
            _isUploadingVoice = false;
            if (url != null && url.isNotEmpty) {
              _voices.add({
                'filePath': url,
                'duration': voiceDuration,
                'isLocal': false,
              });
            } else {
              _showToast('语音上传失败');
            }
          });
        }
      } else if (mounted) {
        setState(() => _isUploadingVoice = false);
      }
    } else {
      if (_voices.length >= 5) {
        _showToast('最多只能录制5条语音');
        return;
      }
      // 开始录音
      HapticFeedback.mediumImpact();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final filePath = '${Directory.systemTemp.path}/voice_$timestamp.m4a';
      await _audioRecorder.start(const RecordConfig(), path: filePath);
      setState(() {
        _isRecording = true;
      });
    }
  }

  void _removeVoice(int index) {
    setState(() => _voices.removeAt(index));
  }

  // ========== 语音转文字 ==========

  Future<void> _startSpeechToText() async {
    if (!_isSpeechToTextAvailable) {
      _showToast('语音识别不可用');
      return;
    }
    _recognizedText = '';
    HapticFeedback.mediumImpact(); // 长按开始语音识别，震动反馈
    await _speechToText.listen(
      localeId: 'zh_CN',
      onResult: (result) {
        _recognizedText = result.recognizedWords;
      },
    );
    if (mounted) setState(() => _isListening = true);
  }

  Future<void> _stopSpeechToText() async {
    await _speechToText.stop();
    if (_recognizedText.isNotEmpty && mounted) {
      final currentText = _contentController.text;
      final cursorPos = _contentController.selection.baseOffset;
      String newText;
      int newOffset;
      if (cursorPos >= 0 && cursorPos <= currentText.length) {
        newText = currentText.substring(0, cursorPos) +
            _recognizedText +
            currentText.substring(cursorPos);
        newOffset = cursorPos + _recognizedText.length;
      } else {
        newText = currentText + _recognizedText;
        newOffset = newText.length;
      }
      _contentController.text = newText;
      _contentController.selection = TextSelection.collapsed(offset: newOffset);
      _charCount = newText.length;
    }
    _recognizedText = '';
    if (mounted) setState(() => _isListening = false);
  }

  // ========== 下次跟进时间 ==========

  Future<void> _pickNextTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _nextFollowUpDate ?? DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      locale: const Locale('zh'),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: _nextFollowUpTime ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (time == null || !mounted) return;
    setState(() {
      _nextFollowUpDate = date;
      _nextFollowUpTime = time;
      _nextFollowUpTimeStr =
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} '
          '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    });
  }

  // ========== 提交 ==========

  Future<void> _handleSubmit() async {
    final content = _contentController.text.trim();
    if (content.isEmpty) {
      _showToast('请输入跟进描述');
      return;
    }

    // 悬浮按钮新建时，需先创建客户
    if (widget.customerId == null) {
      if (_titleController.text.trim().isEmpty) {
        _showToast('请输入跟进名称');
        return;
      }
      if (_companyNameController.text.trim().isEmpty) {
        _showToast('请输入所属公司');
        return;
      }
      if (_contactNameController.text.trim().isEmpty) {
        _showToast('请输入联系人');
        return;
      }
      if (_contactMobileController.text.trim().isEmpty) {
        _showToast('请输入联系方式');
        return;
      }
    }

    setState(() => _loading = true);

    // 悬浮按钮新建：如果从选择器选了公司则直接用其 ID，否则新建客户
    int? finalCustomerId = widget.customerId;
    if (finalCustomerId == null) {
      if (_selectedCompanyId != null) {
        finalCustomerId = _selectedCompanyId;
      } else {
        final customerRes = await CustomerApi.create({
          'customerName': _companyNameController.text.trim(),
          'contact': _contactNameController.text.trim(),
          'phone': _contactMobileController.text.trim(),
        });
        if (!customerRes.isSuccess || customerRes.data == null) {
          if (mounted) {
            setState(() => _loading = false);
            _showToast(customerRes.msg ?? '客户创建失败');
          }
          return;
        }
        finalCustomerId = customerRes.data!['id'] as int?;
        if (finalCustomerId == null) {
          if (mounted) {
            setState(() => _loading = false);
            _showToast('客户创建失败');
          }
          return;
        }
      }
    }

    final data = {
      if (widget.followId != null) 'id': widget.followId,
      'customerId': finalCustomerId,
      'content': _titleController.text,
      'contact': _contactNameController.text,
      if (widget.contactMobile != null)
        'contactMobile': widget.contactMobile
      else
        if (_contactMobileController.text.isNotEmpty)
          'contactMobile': _contactMobileController.text,
      'followStatus': _newStatus,
      'remark': content,
      if (_contactAmountController.text.isNotEmpty)
        'contactAmount': double.tryParse(_contactAmountController.text) ?? 0,
      if (_nextFollowUpDate != null && _nextFollowUpTime != null)
        'upFollowTime':
            '${_nextFollowUpDate!.year}-${_nextFollowUpDate!.month.toString().padLeft(2, '0')}-${_nextFollowUpDate!.day.toString().padLeft(2, '0')}'
            'T${_nextFollowUpTime!.hour.toString().padLeft(2, '0')}:${_nextFollowUpTime!.minute.toString().padLeft(2, '0')}:00+08:00',
      // 下次跟进内容
      if (_nextContentController.text.trim().isNotEmpty)
        'nextFollowDesc': _nextContentController.text.trim(),
      // 附件（CDN URL）
      if (_imageUrls.isNotEmpty) 'images': _imageUrls,
      if (_voices.isNotEmpty)
        'voices':
            _voices.map((v) => {'voicePath': v['filePath'], 'voiceDuration': v['duration']}).toList(),
    };

    final res = await FollowUpApi.create(data);
    setState(() => _loading = false);

    if (res.isSuccess && mounted) {
      _submitted = true;
      // 提交成功，清除草稿
      await Storage.remove(_draftKey);
      _showToast('跟进记录已保存');
      context.pop();
    } else if (mounted) {
      _showToast(res.msg ?? '跟进记录添加失败');
    }
  }

  void _showToast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg, duration: const Duration(seconds: 2));
  }

  void _onAmountChanged() {
    final text = _contactAmountController.text.trim();
    if (text.isEmpty) {
      if (_chineseAmount.isNotEmpty) setState(() => _chineseAmount = '');
      return;
    }
    final amount = double.tryParse(text);
    if (amount == null || amount < 0) {
      if (_chineseAmount.isNotEmpty) setState(() => _chineseAmount = '');
      return;
    }
    final cn = _numberToChinese(amount);
    if (cn != _chineseAmount) setState(() => _chineseAmount = cn);
  }

  /// 将数字金额转换为中文大写金额
  String _numberToChinese(num value) {
    if (value < 0) return '负${_numberToChinese(-value)}';
    if (value == 0) return '零元整';

    const cn = [
      '零', '壹', '贰', '叁', '肆',
      '伍', '陆', '柒', '捌', '玖',
    ];
    const unit = ['', '拾', '佰', '仟'];
    const bigUnit = ['', '万', '亿'];

    // 分离整数小数，四舍五入到两位小数
    final yuan = value.floor();
    final dec = ((value - yuan) * 100 + 0.5).floor();
    final jiao = dec ~/ 10;
    final fen = dec % 10;

    // 转换整数部分
    String intCn = '';
    if (yuan > 0) {
      intCn = _convertIntToCn(yuan.toString(), cn, unit, bigUnit);
    }

    final buf = StringBuffer();
    if (intCn.isEmpty) {
      buf.write('零元');
    } else {
      buf.write(intCn);
      buf.write('元');
    }

    if (jiao == 0 && fen == 0) {
      buf.write('整');
    } else {
      if (jiao > 0) {
        buf.write(cn[jiao]);
        buf.write('角');
      }
      if (fen > 0) {
        if (jiao == 0) buf.write('零');
        buf.write(cn[fen]);
        buf.write('分');
      }
    }

    return buf.toString();
  }

  /// 整数转中文（按四位分组处理）
  String _convertIntToCn(
    String numStr,
    List<String> cn,
    List<String> unit,
    List<String> bigUnit,
  ) {
    final len = numStr.length;
    final numGroups = (len + 3) ~/ 4;
    final padded = numStr.padLeft(numGroups * 4, '0');

    final parts = <String>[];
    bool prevGroupNonZero = false;

    for (int g = 0; g < numGroups; g++) {
      final start = g * 4;
      final groupStr = padded.substring(start, start + 4);
      final groupVal = int.parse(groupStr);
      final bigIdx = numGroups - 1 - g;

      if (groupVal == 0) {
        if (prevGroupNonZero) {
          // 检查后面是否还有非零组
          bool hasLower = false;
          for (int k = g + 1; k < numGroups; k++) {
            final ks = k * 4;
            if (int.parse(padded.substring(ks, ks + 4)) > 0) {
              hasLower = true;
              break;
            }
          }
          if (hasLower) parts.add('零');
        }
        prevGroupNonZero = false;
        continue;
      }

      // 检查当前组开头是否有前导零（组间补零）
      final firstNonZero = groupStr.indexOf(RegExp('[1-9]'));
      if (firstNonZero > 0 && prevGroupNonZero) {
        parts.add('零');
      }

      // 转换当前组
      final groupCn = StringBuffer();
      bool hasNonZeroInGroup = false;
      bool addedZero = false;
      for (int j = 0; j < 4; j++) {
        final d = int.parse(groupStr[j]);
        final unitIdx = 3 - j;
        if (d > 0) {
          if (!addedZero && hasNonZeroInGroup) {
            // 检查前几位是否有零
            bool hasZeroBefore = false;
            for (int k = j - 1; k >= 0; k--) {
              if (int.parse(groupStr[k]) == 0) {
                hasZeroBefore = true;
                break;
              }
              if (int.parse(groupStr[k]) > 0) break;
            }
            if (hasZeroBefore) {
              groupCn.write('零');
              addedZero = true;
            }
          }
          groupCn.write(cn[d]);
          groupCn.write(unit[unitIdx]);
          hasNonZeroInGroup = true;
        }
      }

      parts.add('$groupCn${bigUnit[bigIdx]}');
      prevGroupNonZero = true;
    }

    return parts.join();
  }

  // ========== Build ==========

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(title: '添加跟进记录'),
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
          child: Column(
            children: [
              _buildInfoCard(),
              _buildStatusCard(),
              _buildDescCard(),
              _buildVoiceCard(),
              _buildImageCard(),
              _buildNextFollowCard(),
              _buildSubmitButton(),
            ],
          ),
        ),
      ),
    );
  }

  // ========== 信息卡片 ==========

  /// 显示公司选择器
  Future<void> _showCompanyPicker() async {
    if (_companies.isEmpty && !_loadingCompanies) {
      setState(() => _loadingCompanies = true);
      final res = await CustomerApi.all();
      if (mounted) {
        setState(() {
          _loadingCompanies = false;
          if (res.isSuccess && res.data != null) {
            _companies = res.data!.cast<Map<String, dynamic>>();
          }
        });
      }
    }

    if (!mounted || _companies.isEmpty) return;

    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return _CompanyPickerSheet(
          companies: _companies,
          selectedId: _selectedCompanyId,
        );
      },
    );

    if (selected != null && mounted) {
      final name = selected['customerName'] as String? ?? '';
      final contact = selected['contact'] as String? ?? '';
      final phone = selected['phone'] as String? ?? '';
      final id = selected['id'] as int?;
      setState(() {
        _selectedCompanyId = id;
        _companyNameController.text = name;
        _contactNameController.text = contact;
        _contactMobileController.text = phone;
      });
    }
  }

  Widget _buildInfoCard() {
    final isNew = widget.customerId == null;
    if (isNew) {
      // 悬浮按钮新建：显示可编辑的基本信息输入
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: _glassDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('基本信息',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF3C3C43))),
            const SizedBox(height: 12),
            _buildInputRow('跟进名称', '*', _titleController),
            const SizedBox(height: 10),
            // 所属公司：点击弹出选择器
            _buildCompanyPickerRow(),
            const SizedBox(height: 10),
            _buildInputRow('联系人', '*', _contactNameController),
            const SizedBox(height: 10),
            _buildInputRow('联系方式', '*', _contactMobileController,
                keyboardType: TextInputType.phone),
            const SizedBox(height: 10),
            // 初步报价 + 中文大写显示
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInputRow('初步报价', '', _contactAmountController,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true)),
                if (_chineseAmount.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 80, top: 6),
                    child: Text(
                      _chineseAmount,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFF8E8E93),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    // 详情页跳转：只读显示
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _titleController.text.isNotEmpty
                ? _titleController.text
                : '跟进记录',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1C1C1E),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _companyNameController.text.isNotEmpty ||
                    _contactNameController.text.isNotEmpty
                ? '${_companyNameController.text} · ${_contactNameController.text}'
                : '',
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF8E8E93),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompanyPickerRow() {
    return Row(
      children: [
        const SizedBox(
          width: 72,
          child: Row(
            children: [
              Text('所属公司',
                  style: TextStyle(
                      fontSize: 15, color: Color(0xFF3C3C43))),
              Text('*',
                  style: TextStyle(color: Color(0xFFFF3B30), fontSize: 15)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            onTap: _showCompanyPicker,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.white,
                border: Border.all(color: const Color(0xFFE5E5EA)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _companyNameController.text.isNotEmpty
                          ? _companyNameController.text
                          : '请选择所属公司',
                      style: TextStyle(
                        fontSize: 15,
                        color: _companyNameController.text.isNotEmpty
                            ? const Color(0xFF1C1C1E)
                            : const Color(0xFFC7C7CC),
                      ),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down,
                      color: Color(0xFFC7C7CC), size: 20),
                  if (_loadingCompanies) ...[
                    const SizedBox(width: 4),
                    const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInputRow(String label, String required,
      TextEditingController controller,
      {TextInputType? keyboardType}) {
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Row(
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 15, color: Color(0xFF3C3C43))),
              if (required.isNotEmpty)
                const Text('*',
                    style: TextStyle(color: Color(0xFFFF3B30), fontSize: 15)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            // 文本选择工具条强制中文
            contextMenuBuilder: chineseContextMenuBuilder,
            style: const TextStyle(fontSize: 15, color: Color(0xFF1C1C1E)),
            decoration: InputDecoration(
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide:
                    const BorderSide(color: Color(0xFFE5E5EA)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide:
                    const BorderSide(color: Color(0xFFE5E5EA)),
              ),
              filled: true,
              fillColor: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  // ========== 跟进状态卡片 ==========

  Widget _buildStatusCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('更新跟进状态',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF3C3C43))),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 3.8,
            children: _statusOptions.map((opt) {
              final id = opt['id']!;
              final name = opt['name'] as String;
              final isActive = _newStatus == id;
              final color = Color(opt['color']!);
              final bgColor = Color(opt['bg']!);
              return GestureDetector(
                onTap: () => setState(() => _newStatus = id),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: isActive ? bgColor : Colors.white.withOpacity(0.8),
                    border: Border.all(
                      color: isActive ? color : const Color(0x0D000000),
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: isActive ? color : const Color(0xFF3C3C43),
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

  // ========== 跟进描述卡片 ==========

  Widget _buildDescCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 头部
          Row(
            children: [
              const Text('📝', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
              const Text('跟进描述',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF3C3C43))),
              const Text(' *',
                  style: TextStyle(fontSize: 14, color: Color(0xFFFF3B30))),
              const Spacer(),
              const Text('支持语音转文字',
                  style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93))),
            ],
          ),
          const SizedBox(height: 12),
          // 输入框
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: Colors.white.withOpacity(0.8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: _contentController,
              maxLines: 5,
              minLines: 3,
              // 文本选择工具条强制中文
              contextMenuBuilder: chineseContextMenuBuilder,
              onChanged: (v) => setState(() => _charCount = v.length),
              decoration: InputDecoration(
                hintText: '请输入本次跟进的详细内容（必填）...',
                hintStyle: const TextStyle(color: Color(0xFFC7C7CC)),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              style: const TextStyle(
                fontSize: 15,
                color: Color(0xFF1C1C1E),
                height: 1.6,
              ),
            ),
          ),
          const SizedBox(height: 8),
          // 底部字数统计
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '已输入 $_charCount 字',
                style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
              ),
              if (_contentController.text.trim().isNotEmpty)
                const Text('✓ 已填写',
                    style: TextStyle(fontSize: 12, color: Color(0xFF34C759))),
            ],
          ),
          // 语音转文字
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
                Row(
                  children: [
                    const Text('🔊', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 8),
                    const Text('语音转文字',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF3C3C43))),
                  ],
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onLongPressStart: (_) => _startSpeechToText(),
                  onLongPressEnd: (_) => _stopSpeechToText(),
                  onLongPressCancel: () => _stopSpeechToText(),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF007AFF).withOpacity(0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_isListening)
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        else
                          const Icon(Icons.mic, color: Colors.white, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          _isListening ? '正在聆听...' : '按住说话，松开转换为文字',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                      ],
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

  // ========== 语音记录卡片（对应小程序"录音记录（可选）"） ==========

  Widget _buildVoiceCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 头部
          Row(
            children: [
              const Text('🎤', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('录音记录（可选）',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF3C3C43))),
              ),
              GestureDetector(
                onTap: _isUploadingVoice ? null : _toggleRecording,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: _isRecording
                        ? const Color(0xFFFF3B30)
                        : _isUploadingVoice
                            ? const Color(0xFFC7C7CC).withOpacity(0.3)
                            : const Color(0xFF007AFF).withOpacity(0.1),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _isUploadingVoice
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Color(0xFF007AFF)),
                            )
                          : const Text('🎤', style: TextStyle(fontSize: 16)),
                      const SizedBox(width: 6),
                      Text(
                        _isRecording
                            ? '停止'
                            : (_isUploadingVoice ? '上传中' : '录音'),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: _isRecording
                              ? Colors.white
                              : _isUploadingVoice
                                  ? const Color(0xFFC7C7CC)
                                  : const Color(0xFF007AFF),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 语音列表
          if (_voices.isNotEmpty)
            ...List.generate(_voices.length, (index) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: const Color(0xFFF2F2F7).withOpacity(0.8),
                ),
                child: Row(
                  children: [
                    // 播放按钮
                    GestureDetector(
                      onTap: () async {
                        final voice = _voices[index];
                        final path = voice['filePath'] as String;
                        if (path.isEmpty) return;
                        if (_playingVoiceIndex == index) {
                          await _voicePlayer.stop();
                          setState(() => _playingVoiceIndex = null);
                        } else {
                          await _voicePlayer.stop();
                          await _voicePlayer.play(UrlSource(path));
                          setState(() => _playingVoiceIndex = index);
                        }
                      },
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _playingVoiceIndex == index
                              ? const Color(0xFFFF3B30)
                              : null,
                          gradient: _playingVoiceIndex == index
                              ? null
                              : const LinearGradient(
                                  colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                        ),
                        child: Center(
                          child: Icon(
                            _playingVoiceIndex == index
                                ? Icons.stop
                                : Icons.play_arrow,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // 语音信息
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '语音 ${index + 1}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF1C1C1E),
                            ),
                          ),
                          Text(
                            '${_voices[index]['duration']} 秒',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF8E8E93),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // 删除按钮
                    GestureDetector(
                      onTap: () => _removeVoice(index),
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('🗑️', style: TextStyle(fontSize: 16)),
                      ),
                    ),
                  ],
                ),
              );
            })
          else
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('暂无语音',
                    style: TextStyle(fontSize: 14, color: Color(0xFF8E8E93))),
              ),
            ),
        ],
      ),
    );
  }

  // ========== 照片附件卡片（对应小程序"照片附件（可选）"） ==========

  Widget _buildImageCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 头部
          Row(
            children: [
              const Text('🖼️', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('照片附件（可选）',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF3C3C43))),
              ),
              GestureDetector(
                onTap: (_imageUrls.length >= 5 || _uploadingImages.isNotEmpty)
                    ? null
                    : _pickImage,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: const Color(0xFF007AFF).withOpacity(0.1),
                  ),
                  child: _uploadingImages.isNotEmpty
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('📷', style: TextStyle(fontSize: 16)),
                            SizedBox(width: 6),
                            Text('添加',
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF007AFF))),
                          ],
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 图片网格
          if (_imageUrls.isNotEmpty)
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: _imageUrls.length,
              itemBuilder: (context, index) {
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GestureDetector(
                      onTap: () => _showImagePreview(index),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.network(
                          _imageUrls[index],
                          width: double.infinity,
                          height: double.infinity,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, progress) {
                            if (progress == null) return child;
                            return Container(
                              color: const Color(0xFFF2F2F7),
                              child: const Center(
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: const Color(0xFFF2F2F7),
                              child: const Center(
                                child: Icon(Icons.image_outlined,
                                    color: Color(0xFFC7C7CC)),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    // 删除按钮
                    Positioned(
                      top: -8,
                      right: -8,
                      child: GestureDetector(
                        onTap: () => _removeImage(index),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFFF3B30),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFF3B30).withOpacity(0.4),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Text('✕',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            )
          else
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('暂无照片',
                    style: TextStyle(fontSize: 14, color: Color(0xFF8E8E93))),
              ),
            ),
        ],
      ),
    );
  }

  // ========== 下次跟进卡片 ==========

  Widget _buildNextFollowCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(20),
      decoration: _glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('📅', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              const Text('下次跟进安排',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1C1C1E))),
            ],
          ),
          const SizedBox(height: 16),
          // 下次跟进时间
          const Text('下次跟进时间',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF3C3C43))),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _pickNextTime,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Colors.white.withOpacity(0.8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                _nextFollowUpTimeStr ?? '请选择时间',
                style: TextStyle(
                  fontSize: 15,
                  color: _nextFollowUpTimeStr != null
                      ? const Color(0xFF1C1C1E)
                      : const Color(0xFFC7C7CC),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // 下次跟进内容
          const Text('下次跟进内容',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF3C3C43))),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: Colors.white.withOpacity(0.8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: _nextContentController,
              maxLines: 3,
              minLines: 2,
              // 文本选择工具条强制中文
              contextMenuBuilder: chineseContextMenuBuilder,
              decoration: InputDecoration(
                hintText: '请输入下次跟进计划...',
                hintStyle: const TextStyle(color: Color(0xFFC7C7CC)),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              style: const TextStyle(
                fontSize: 15,
                color: Color(0xFF1C1C1E),
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ========== 提交按钮 ==========

  Widget _buildSubmitButton() {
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
            color: const Color(0xFF007AFF).withOpacity(0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: const Color(0xFF5AC8FA).withOpacity(0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: _loading ? null : _handleSubmit,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_loading)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              else ...[
                const Text('✓',
                    style: TextStyle(
                        fontSize: 20,
                        color: Colors.white,
                        fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                const Text('保存跟进记录',
                    style: TextStyle(
                        fontSize: 16,
                        color: Colors.white,
                        fontWeight: FontWeight.w600)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ========== 公用 ==========

  BoxDecoration _glassDecoration() {
    return BoxDecoration(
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
    );
  }
}

/// 公司选择底部弹窗
class _CompanyPickerSheet extends StatefulWidget {
  final List<Map<String, dynamic>> companies;
  final int? selectedId;

  const _CompanyPickerSheet({
    required this.companies,
    this.selectedId,
  });

  @override
  State<_CompanyPickerSheet> createState() => _CompanyPickerSheetState();
}

class _CompanyPickerSheetState extends State<_CompanyPickerSheet> {
  String _searchQuery = '';

  List<Map<String, dynamic>> get _filtered {
    if (_searchQuery.isEmpty) return widget.companies;
    final q = _searchQuery.toLowerCase();
    return widget.companies.where((c) {
      final name = (c['customerName'] as String? ?? '').toLowerCase();
      final contact = (c['contact'] as String? ?? '').toLowerCase();
      final phone = (c['phone'] as String? ?? '').toLowerCase();
      return name.contains(q) || contact.contains(q) || phone.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.85,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            // 顶部拖拽指示条
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // 标题
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('选择所属公司',
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w600)),
            ),
            // 搜索框
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                decoration: InputDecoration(
                  hintText: '搜索公司名称、联系人...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  filled: true,
                  fillColor: Colors.grey.shade100,
                ),
                // 文本选择工具条强制中文
                contextMenuBuilder: chineseContextMenuBuilder,
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
            ),
            const SizedBox(height: 8),
            // 公司列表
            Expanded(
              child: _filtered.isEmpty
                  ? const Center(child: Text('暂无匹配的公司'))
                  : ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = _filtered[index];
                        final id = item['id'] as int?;
                        final name = item['customerName'] as String? ?? '';
                        final contact = item['contact'] as String? ?? '';
                        final phone = item['phone'] as String? ?? '';
                        final isSelected = id == widget.selectedId;
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 2),
                          leading: CircleAvatar(
                            backgroundColor:
                                const Color(0xFF5AC8FA).withOpacity(0.15),
                            child: Text(
                              name.isNotEmpty ? name[0] : '?',
                              style: const TextStyle(
                                  color: Color(0xFF5AC8FA),
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                          title: Text(name,
                              style: const TextStyle(fontWeight: FontWeight.w500)),
                          subtitle: contact.isNotEmpty || phone.isNotEmpty
                              ? Text('$contact  $phone',
                                  style: const TextStyle(
                                      color: Color(0xFF8E8E93), fontSize: 13))
                              : null,
                          trailing:
                              isSelected ? const Icon(Icons.check, color: Color(0xFF007AFF)) : null,
                          onTap: () => Navigator.of(context).pop(item),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
