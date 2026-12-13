/// 系统通知消息（来自 Go Notification Service）
/// 对应后端 ntf_notification 表，用于展示极光推送下发的消息
class SysNotification {
  final int id;
  final String? title;
  final String? content;
  final String? type;
  final int? senderId;
  final int? receiverId;
  final String? isRead;
  final int? bizId;
  final String? bizType;
  final String? createTime;

  SysNotification({
    required this.id,
    this.title,
    this.content,
    this.type,
    this.senderId,
    this.receiverId,
    this.isRead,
    this.bizId,
    this.bizType,
    this.createTime,
  });

  /// 是否已读（isRead 为 "1" 表示已读）
  bool get read => isRead == '1';

  factory SysNotification.fromJson(Map<String, dynamic> json) {
    return SysNotification(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String?,
      content: json['content'] as String?,
      type: json['type'] as String?,
      senderId: (json['senderId'] as num?)?.toInt(),
      receiverId: (json['receiverId'] as num?)?.toInt(),
      isRead: json['isRead'] as String?,
      bizId: (json['bizId'] as num?)?.toInt(),
      bizType: json['bizType'] as String?,
      createTime: json['createTime'] as String?,
    );
  }
}
