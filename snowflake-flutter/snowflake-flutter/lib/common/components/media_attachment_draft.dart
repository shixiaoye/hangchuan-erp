/// 附件采集结果（图片 CDN URL + 语音记录）
///
/// 键名与后端 `t_follow_content` 的图片/语音表对齐，
/// 提交时可直接作为 `images` / `voices` 字段发出。
class MediaAttachmentDraft {
  final List<String> imageUrls = [];

  /// 每项形如 {'voicePath': 'https://...', 'voiceDuration': 12}
  final List<Map<String, dynamic>> voices = [];

  bool get isEmpty => imageUrls.isEmpty && voices.isEmpty;
  bool get hasAny => !isEmpty;

  /// 后端要求的语音载荷格式
  List<Map<String, dynamic>> get voicePayload => voices
      .map((v) => {
            'voicePath': v['voicePath'],
            'voiceDuration': v['voiceDuration'] ?? 0,
          })
      .toList();

  void clear() {
    imageUrls.clear();
    voices.clear();
  }
}
