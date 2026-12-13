class Customer {
  final int id;
  final String? customerNo;
  final String? customerName;
  final String? contact;
  final String? phone;
  final String? address;
  final int level;
  final int companyType;
  final String? email;
  final String? hobby;
  final String? birthday;
  final String? contactTags;
  final String? source;
  final String? status;
  final String? remark;
  final String? createBy;
  final String? createTime;

  Customer({
    required this.id,
    this.customerNo,
    this.customerName,
    this.contact,
    this.phone,
    this.address,
    this.level = 0,
    this.companyType = 0,
    this.email,
    this.hobby,
    this.birthday,
    this.contactTags,
    this.source,
    this.status,
    this.remark,
    this.createBy,
    this.createTime,
  });

  factory Customer.fromJson(Map<String, dynamic> json) {
    return Customer(
      id: json['id'] as int? ?? 0,
      customerNo: json['customerNo'] as String?,
      customerName: json['customerName'] as String?,
      contact: json['contact'] as String?,
      phone: json['phone'] as String?,
      address: json['address'] as String?,
      level: json['level'] as int? ?? 0,
      companyType: json['companyType'] as int? ?? 0,
      email: json['email'] as String? ?? json['companyEmail'] as String?,
      hobby: json['hobby'] as String? ?? json['contactHobby'] as String?,
      birthday: json['contactBirthday'] as String?,
      contactTags: json['contactTags'] as String?,
      source: json['source'] as String?,
      status: json['status'] as String?,
      remark: json['remark'] as String?,
      createBy: json['createBy'] as String?,
      createTime: json['createTime'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerName': customerName,
        'contact': contact,
        'phone': phone,
        'address': address,
        'level': level,
        'source': source,
        'status': status,
        'remark': remark,
      };

  bool get isVip => companyType > 1;

  String get levelLabel {
    switch (companyType > 1 ? companyType : level) {
      case 1: return '普通';
      case 2: return '重要';
      case 3: return '重点';
      case 4: return 'VIP';
      case 5: return '战略';
      default: return '普通';
    }
  }
}
