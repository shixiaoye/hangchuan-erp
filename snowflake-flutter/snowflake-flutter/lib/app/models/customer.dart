import '../../common/utils/json_utils.dart';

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
  // 开票信息
  final String? invoiceCompany;
  final String? invoiceNumber;
  final String? invoiceBank;
  final String? invoiceBankNum;
  final String? invoiceMobile;
  final String? invoiceAddress;
  // 收货信息
  final String? receivingPerson;
  final String? receivingMobile;
  final String? receivingAddress;
  // 财务信息
  final String? financialPerson;
  final String? financialMobile;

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
    this.invoiceCompany,
    this.invoiceNumber,
    this.invoiceBank,
    this.invoiceBankNum,
    this.invoiceMobile,
    this.invoiceAddress,
    this.receivingPerson,
    this.receivingMobile,
    this.receivingAddress,
    this.financialPerson,
    this.financialMobile,
  });

  factory Customer.fromJson(Map<String, dynamic> json) {
    return Customer(
      id: asInt(json['id']) ?? 0,
      customerNo: json['customerNo'] as String?,
      customerName: json['customerName'] as String?,
      contact: json['contact'] as String?,
      phone: json['phone'] as String?,
      address: json['address'] as String?,
      level: asInt(json['level']) ?? 0,
      companyType: asInt(json['companyType']) ?? 0,
      email: json['email'] as String? ?? json['companyEmail'] as String?,
      hobby: json['hobby'] as String? ?? json['contactHobby'] as String?,
      birthday: json['contactBirthday'] as String?,
      contactTags: json['contactTags'] as String?,
      source: json['source'] as String?,
      status: json['status'] as String?,
      remark: json['remark'] as String?,
      createBy: json['createBy'] as String?,
      createTime: json['createTime'] as String?,
      invoiceCompany: json['invoiceCompany'] as String?,
      invoiceNumber: json['invoiceNumber'] as String?,
      invoiceBank: json['invoiceBank'] as String?,
      invoiceBankNum: json['invoiceBankNum'] as String?,
      invoiceMobile: json['invoiceMobile'] as String?,
      invoiceAddress: json['invoiceAddress'] as String?,
      receivingPerson: json['receivingPerson'] as String?,
      receivingMobile: json['receivingMobile'] as String?,
      receivingAddress: json['receivingAddress'] as String?,
      financialPerson: json['financialPerson'] as String?,
      financialMobile: json['financialMobile'] as String?,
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
        'invoiceCompany': invoiceCompany,
        'invoiceNumber': invoiceNumber,
        'invoiceBank': invoiceBank,
        'invoiceBankNum': invoiceBankNum,
        'invoiceMobile': invoiceMobile,
        'invoiceAddress': invoiceAddress,
        'receivingPerson': receivingPerson,
        'receivingMobile': receivingMobile,
        'receivingAddress': receivingAddress,
        'financialPerson': financialPerson,
        'financialMobile': financialMobile,
      };

  /// 是否录入了开票信息
  bool get hasInvoiceInfo => _any([
        invoiceCompany,
        invoiceNumber,
        invoiceBank,
        invoiceBankNum,
        invoiceMobile,
        invoiceAddress,
      ]);

  /// 是否录入了收货信息
  bool get hasReceivingInfo =>
      _any([receivingPerson, receivingMobile, receivingAddress]);

  /// 是否录入了财务信息
  bool get hasFinancialInfo => _any([financialPerson, financialMobile]);

  static bool _any(List<String?> values) =>
      values.any((v) => v != null && v.trim().isNotEmpty);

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
