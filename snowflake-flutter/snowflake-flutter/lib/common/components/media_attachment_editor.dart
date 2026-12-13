import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';

import '../api/upload_api.dart';
import 'media_attachment_draft.dart';
import 'app_toast.dart';

/// 图片 / 语音附件编辑器
///
/// 跟进新建页早已支持拍照与录音，但「追加沟通记录」等轻量入口只能写字，
/// 后端 `t_follow_content` 的图片/语音表因此一直是空的。
/// 这里把选图、上传、录音、时长探测封装成独立组件，任何表单都能挂上去，
/// 采集结果写入调用方持有的 [MediaAttachmentDraft]，提交时直接取用。
class MediaAttachmentEditor extends StatefulWidget {
  final MediaAttachmentDraft draft;
  final int maxImages;
  final int maxVoices;

  /// 附件增删后回调（父级据此刷新提交按钮可用态）
  final VoidCallback? onChanged;

  const MediaAttachmentEditor({
    super.key,
    required this.draft,
    this.maxImages = 5,
    this.maxVoices = 5,
    this.onChanged,
  });

  @override
  State<MediaAttachmentEditor> createState() => _MediaAttachmentEditorState();
}

class _MediaAttachmentEditorState extends State<MediaAttachmentEditor> {
  final _picker = ImagePicker();
  final _recorder = AudioRecorder();
  final _voicePlayer = AudioPlayer();

  bool _recorderReady = false;
  bool _isRecording = false;
  bool _uploading = false;
  int? _playingIndex;

  MediaAttachmentDraft get _draft => widget.draft;

  @override
  void initState() {
    super.initState();
    _initRecorder();
    _voicePlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingIndex = null);
    });
  }

  Future<void> _initRecorder() async {
    // 未授权时不阻塞文字提交，仅在点击录音时提示
    final ready = await _recorder.hasPermission();
    if (mounted) setState(() => _recorderReady = ready);
  }

  @override
  void dispose() {
    if (_isRecording) _recorder.stop();
    _recorder.dispose();
    _voicePlayer.dispose();
    super.dispose();
  }

  void _notifyChanged() {
    widget.onChanged?.call();
  }

  void _toast(String text) {
    AppToast.show(context, text, duration: const Duration(seconds: 2));
  }

  // ========== 图片 ==========

  Future<void> _pickImage() async {
    if (_draft.imageUrls.length >= widget.maxImages) {
      _toast('最多只能添加${widget.maxImages}张照片');
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _buildSourceSheet(ctx),
    );
    if (source == null) return;

    final picked = await _picker.pickImage(source: source);
    if (picked == null) return;

    setState(() => _uploading = true);
    final url = await UploadApi.uploadImage(File(picked.path));
    if (!mounted) return;
    setState(() {
      _uploading = false;
      if (url != null && url.isNotEmpty) {
        _draft.imageUrls.add(url);
        _notifyChanged();
      } else {
        _toast('图片上传失败');
      }
    });
  }

  Widget _buildSourceSheet(BuildContext ctx) {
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
                style: const TextStyle(fontSize: 16, color: Color(0xFF3C3C43))),
          ],
        ),
      ),
    );
  }

  void _removeImage(int index) {
    setState(() {
      _draft.imageUrls.removeAt(index);
      _notifyChanged();
    });
  }

  void _previewImage(int index) {
    showDialog(
      context: context,
      barrierColor: Colors.black,
      builder: (ctx) => Stack(
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: Image.network(
                _draft.imageUrls[index],
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Text('图片加载失败',
                    style: TextStyle(color: Colors.white)),
              ),
            ),
          ),
          Positioned(
            top: 44,
            right: 16,
            child: GestureDetector(
              onTap: () => Navigator.of(ctx).pop(),
              child: Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                    shape: BoxShape.circle, color: Colors.white24),
                child:
                    const Center(child: Icon(Icons.close, color: Colors.white, size: 22)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ========== 语音 ==========

  Future<void> _toggleRecording() async {
    if (!_recorderReady) {
      final granted = await _recorder.hasPermission();
      if (!granted) {
        _toast('录音权限未开启，请在设置中允许麦克风权限');
        return;
      }
      setState(() => _recorderReady = true);
    }

    if (_isRecording) {
      HapticFeedback.lightImpact();
      final path = await _recorder.stop();
      setState(() {
        _isRecording = false;
        _uploading = true;
      });
      if (path == null || path.isEmpty) {
        if (mounted) setState(() => _uploading = false);
        return;
      }
      final duration = await _probeDuration(path);
      final url = await UploadApi.uploadVoice(File(path));
      if (!mounted) return;
      setState(() {
        _uploading = false;
        if (url != null && url.isNotEmpty) {
          _draft.voices.add({
            'voicePath': url,
            'voiceDuration': duration,
          });
          _notifyChanged();
        } else {
          _toast('语音上传失败');
        }
      });
      return;
    }

    if (_draft.voices.length >= widget.maxVoices) {
      _toast('最多只能录制${widget.maxVoices}条语音');
      return;
    }
    HapticFeedback.mediumImpact();
    final filePath =
        '${Directory.systemTemp.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(), path: filePath);
    if (mounted) setState(() => _isRecording = true);
  }

  /// 用一次性播放器取录音时长，取不到就记 0（不影响提交）
  Future<int> _probeDuration(String path) async {
    final player = AudioPlayer();
    try {
      await player.setSource(DeviceFileSource(path));
      final dur = await player.getDuration();
      return dur?.inSeconds ?? 0;
    } catch (_) {
      return 0;
    } finally {
      await player.dispose();
    }
  }

  Future<void> _playVoice(int index) async {
    if (_playingIndex == index) {
      await _voicePlayer.stop();
      setState(() => _playingIndex = null);
      return;
    }
    setState(() => _playingIndex = index);
    await _voicePlayer.play(UrlSource(_draft.voices[index]['voicePath'] as String));
  }

  void _removeVoice(int index) {
    setState(() {
      _draft.voices.removeAt(index);
      if (_playingIndex == index) {
        _voicePlayer.stop();
        _playingIndex = null;
      } else if (_playingIndex != null && index < _playingIndex!) {
        _playingIndex = _playingIndex! - 1;
      }
      _notifyChanged();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildImageSection(),
        const SizedBox(height: 12),
        _buildVoiceSection(),
      ],
    );
  }

  Widget _buildImageSection() {
    final hasRoom = _draft.imageUrls.length < widget.maxImages;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ...List.generate(_draft.imageUrls.length, (index) {
          return Stack(
            children: [
              GestureDetector(
                onTap: () => _previewImage(index),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    _draft.imageUrls[index],
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 64,
                      height: 64,
                      color: const Color(0xFFF2F2F7),
                      child: const Icon(Icons.broken_image_outlined,
                          size: 20, color: Color(0xFFC7C7CC)),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: GestureDetector(
                  onTap: () => _removeImage(index),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                        color: Color(0xCC000000), shape: BoxShape.circle),
                    child: const Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ],
          );
        }),
        if (hasRoom)
          GestureDetector(
            onTap: _uploading ? null : _pickImage,
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F7),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE5E5EA)),
              ),
              child: const Icon(Icons.add_a_photo_outlined,
                  size: 22, color: Color(0xFF8E8E93)),
            ),
          ),
      ],
    );
  }

  Widget _buildVoiceSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _uploading ? null : _toggleRecording,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _isRecording ? const Color(0xFFFF3B30) : const Color(0xFFF2F2F7),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE5E5EA)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isRecording ? Icons.stop_rounded : Icons.mic_none,
                  size: 18,
                  color: _isRecording ? Colors.white : const Color(0xFF8E8E93),
                ),
                const SizedBox(width: 6),
                Text(
                  _isRecording ? '停止录音' : '录语音',
                  style: TextStyle(
                    fontSize: 13,
                    color: _isRecording ? Colors.white : const Color(0xFF5E5E5E),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_draft.voices.isNotEmpty) ...[
          const SizedBox(height: 8),
          ...List.generate(_draft.voices.length, (index) {
            final voice = _draft.voices[index];
            final playing = _playingIndex == index;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => _playVoice(index),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: playing
                            ? const Color(0xFFE8F2FF)
                            : const Color(0xFFF2F2F7),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            playing ? Icons.pause_circle_filled : Icons.play_circle_outline,
                            size: 18,
                            color: const Color(0xFF007AFF),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${voice['voiceDuration'] ?? 0}″',
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF5E5E5E)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _removeVoice(index),
                    icon: const Icon(Icons.close,
                        size: 16, color: Color(0xFFC7C7CC)),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}
