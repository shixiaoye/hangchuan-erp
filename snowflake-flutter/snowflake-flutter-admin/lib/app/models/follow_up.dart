class FollowUp {
  final int id;
  final int? customerId;
  final String? customerName;
  final String? content;
  final String? followType;
  final String? contact;
  final String? contactMobile;
  final String? handler;
  final String? remark;
  final String? createTime;
  final String? upFollowTime;
  final String? nextFollowTime;
  final String? nextFollowDesc;
  final double? contactAmount;
  final int? followStatus;

  FollowUp({
    required this.id,
    this.customerId,
    this.customerName,
    this.content,
    this.followType,
    this.contact,
    this.contactMobile,
    this.handler,
    this.remark,
    this.createTime,
    this.upFollowTime,
    this.nextFollowTime,
    this.nextFollowDesc,
    this.contactAmount,
    this.followStatus,
  });

  factory FollowUp.fromJson(Map<String, dynamic> json) {
    return FollowUp(
      id: json['id'] as int? ?? 0,
      customerId: json['customerId'] as int?,
      customerName: json['customerName'] as String?,
      content: json['content'] as String?,
      followType: json['followType'] as String?,
      contact: json['contact'] as String?,
      contactMobile: json['contactMobile'] as String?,
      handler: json['handler'] as String?,
      remark: json['remark'] as String?,
      createTime: json['createTime'] as String?,
      upFollowTime: json['upFollowTime'] as String?,
      nextFollowTime: json['nextFollowTime'] as String?,
      nextFollowDesc: json['nextFollowDesc'] as String?,
      contactAmount: (json['contactAmount'] as num?)?.toDouble(),
      followStatus: json['followStatus'] as int?,
    );
  }

  Map<String, dynamic> toJson() => {
        'customerId': customerId,
        'customerName': customerName,
        'content': content,
        'followType': followType,
        'contact': contact,
        'contactMobile': contactMobile,
        'handler': handler,
        'remark': remark,
        'contactAmount': contactAmount,
        'followStatus': followStatus,
        'upFollowTime': upFollowTime,
        'nextFollowTime': nextFollowTime,
        'nextFollowDesc': nextFollowDesc,
      };

  /// 跟进状态名称映射（与小程序一致）
  String get statusName {
    switch (followStatus) {
      case 1: return '初步接触';
      case 2: return '待跟进';
      case 3: return '跟进中';
      case 4: return '意向客户';
      case 5: return '失败';
      case 6: return '完成跟进';
      default: return followType ?? '未知';
    }
  }

  /// 状态颜色
  int get statusColorHex {
    switch (followStatus) {
      case 1: return 0xFF5AC8FA;
      case 2: return 0xFF007AFF;
      case 3: return 0xFFFF9500;
      case 4: return 0xFF5856D6;
      case 5: return 0xFFFF3B30;
      case 6: return 0xFF34C759;
      default: return 0xFF8E8E93;
    }
  }
}

/// 跟进内容图片
class FollowUpImage {
  final int id;
  final int followContentId;
  final String imagePath;

  FollowUpImage({
    required this.id,
    required this.followContentId,
    required this.imagePath,
  });

  factory FollowUpImage.fromJson(Map<String, dynamic> json) {
    return FollowUpImage(
      id: json['id'] as int? ?? 0,
      followContentId: json['followContentId'] as int? ?? 0,
      imagePath: json['imagePath'] as String? ?? '',
    );
  }
}

/// 跟进语音
class FollowUpVoice {
  final int id;
  final int followContentId;
  final String voicePath;
  final int voiceDuration;

  FollowUpVoice({
    required this.id,
    required this.followContentId,
    required this.voicePath,
    required this.voiceDuration,
  });

  factory FollowUpVoice.fromJson(Map<String, dynamic> json) {
    return FollowUpVoice(
      id: json['id'] as int? ?? 0,
      followContentId: json['followContentId'] as int? ?? 0,
      voicePath: json['voicePath'] as String? ?? '',
      voiceDuration: json['voiceDuration'] as int? ?? 0,
    );
  }
}

/// 跟进内容（含图片和语音）
class FollowUpContent {
  final int id;
  final int followId;
  final String followDesc;
  final int userId;
  final String userNickname;
  final String createTime;
  final String? nextFollowTime;
  final String? nextFollowDesc;
  final List<FollowUpImage> images;
  final List<FollowUpVoice> voices;

  FollowUpContent({
    required this.id,
    required this.followId,
    required this.followDesc,
    required this.userId,
    required this.userNickname,
    required this.createTime,
    this.nextFollowTime,
    this.nextFollowDesc,
    this.images = const [],
    this.voices = const [],
  });

  factory FollowUpContent.fromJson(Map<String, dynamic> json) {
    return FollowUpContent(
      id: json['id'] as int? ?? 0,
      followId: json['followId'] as int? ?? 0,
      followDesc: json['followDesc'] as String? ?? '',
      userId: json['userId'] as int? ?? 0,
      userNickname: json['userNickname'] as String? ?? '',
      createTime: json['createTime'] as String? ?? '',
      nextFollowTime: json['nextFollowTime'] as String?,
      nextFollowDesc: json['nextFollowDesc'] as String?,
      images: (json['images'] as List<dynamic>?)
              ?.map((e) => FollowUpImage.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      voices: (json['voices'] as List<dynamic>?)
              ?.map((e) => FollowUpVoice.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

/// 跟进详情（含时间线内容）
class FollowUpDetail {
  final int id;
  final int? customerId;
  final String? customerName;
  final String? content;
  final String? contact;
  final String? contactMobile;
  final String? handler;
  final String? createTime;
  final String? upFollowTime;
  final double? contactAmount;
  final int? followStatus;
  final String companyName;
  final int userId;
  final int contractStatus;
  final List<FollowUpContent> followContentList;

  FollowUpDetail({
    required this.id,
    this.customerId,
    this.customerName,
    this.content,
    this.contact,
    this.contactMobile,
    this.handler,
    this.createTime,
    this.upFollowTime,
    this.contactAmount,
    this.followStatus,
    this.companyName = '',
    this.userId = 0,
    this.contractStatus = 0,
    this.followContentList = const [],
  });

  factory FollowUpDetail.fromJson(Map<String, dynamic> json) {
    return FollowUpDetail(
      id: json['id'] as int? ?? 0,
      customerId: json['customerId'] as int?,
      customerName: json['customerName'] as String?,
      content: json['content'] as String?,
      contact: json['contact'] as String?,
      contactMobile: json['contactMobile'] as String?,
      handler: json['handler'] as String?,
      createTime: json['createTime'] as String?,
      upFollowTime: json['upFollowTime'] as String?,
      contactAmount: (json['contactAmount'] as num?)?.toDouble(),
      followStatus: json['followStatus'] as int?,
      companyName: json['companyName'] as String? ?? '',
      userId: json['userId'] as int? ?? 0,
      contractStatus: json['contractStatus'] as int? ?? 0,
      followContentList: (json['followContentList'] as List<dynamic>?)
              ?.map((e) =>
                  FollowUpContent.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  /// 跟进状态名称映射（与小程序一致）
  String get statusName {
    switch (followStatus) {
      case 1: return '初步接触';
      case 2: return '待跟进';
      case 3: return '跟进中';
      case 4: return '意向客户';
      case 5: return '失败';
      case 6: return '完成跟进';
      default: return '未知';
    }
  }

  /// 状态颜色
  int get statusColorHex {
    switch (followStatus) {
      case 1: return 0xFF5AC8FA;
      case 2: return 0xFF007AFF;
      case 3: return 0xFFFF9500;
      case 4: return 0xFF5856D6;
      case 5: return 0xFFFF3B30;
      case 6: return 0xFF34C759;
      default: return 0xFF8E8E93;
    }
  }
}

/// 报价修改历史
class AmountHistory {
  final int id;
  final int followId;
  final double oldAmount;
  final double newAmount;
  final String changeReason;
  final int userId;
  final String nickName;
  final String createTime;

  AmountHistory({
    required this.id,
    required this.followId,
    required this.oldAmount,
    required this.newAmount,
    required this.changeReason,
    required this.userId,
    required this.nickName,
    required this.createTime,
  });

  factory AmountHistory.fromJson(Map<String, dynamic> json) {
    return AmountHistory(
      id: json['id'] as int? ?? 0,
      followId: json['followId'] as int? ?? 0,
      oldAmount: (json['oldAmount'] as num?)?.toDouble() ?? 0,
      newAmount: (json['newAmount'] as num?)?.toDouble() ?? 0,
      changeReason: json['changeReason'] as String? ?? '',
      userId: json['userId'] as int? ?? 0,
      nickName: json['nickName'] as String? ?? '',
      createTime: json['createTime'] as String? ?? '',
    );
  }
}

/// 用户（用于指派）
class FollowUser {
  final int userId;
  final String nickName;
  final String? avatar;
  final String? postName;
  final String? companyName;

  FollowUser({
    required this.userId,
    required this.nickName,
    this.avatar,
    this.postName,
    this.companyName,
  });

  factory FollowUser.fromJson(Map<String, dynamic> json) {
    return FollowUser(
      userId: json['userId'] as int? ?? 0,
      nickName: json['nickName'] as String? ?? '',
      avatar: json['avatar'] as String?,
      postName: json['postName'] as String?,
      companyName: json['companyName'] as String?,
    );
  }
}