import '../../common/utils/json_utils.dart';

class ContractFile {
  final int id;
  final String fileName;
  final String filePath;
  final int contractId;

  ContractFile({
    required this.id,
    required this.fileName,
    required this.filePath,
    required this.contractId,
  });

  factory ContractFile.fromJson(Map<String, dynamic> json) {
    return ContractFile(
      id: asInt(json['id']) ?? 0,
      fileName: json['fileName'] as String? ?? '',
      filePath: json['filePath'] as String? ?? '',
      contractId: asInt(json['contractId']) ?? 0,
    );
  }
}

class Contract {
  final int id;
  final String? contractNo;
  final String? contractName;
  final int? customerId;
  final String? customerName;
  final String? companyName;
  final double? amount;
  final double paidAmount;
  final double unpaidAmount;
  final int status;
  final String? contractDate;
  final String? contactName;
  final String? contactMobile;
  final String? followUserName;
  final int? fileCount;
  final List<ContractFile> files;
  final String? remark;
  final String? createTime;

  Contract({
    required this.id,
    this.contractNo,
    this.contractName,
    this.customerId,
    this.customerName,
    this.companyName,
    this.amount,
    this.paidAmount = 0,
    this.unpaidAmount = 0,
    this.status = 0,
    this.contractDate,
    this.contactName,
    this.contactMobile,
    this.followUserName,
    this.fileCount,
    this.files = const [],
    this.remark,
    this.createTime,
  });

  factory Contract.fromJson(Map<String, dynamic> json) {
    return Contract(
      id: asInt(json['id']) ?? 0,
      contractNo: json['contractNo'] as String?,
      contractName: json['contractName'] as String?,
      customerId: asInt(json['customerId']),
      customerName: json['customerName'] as String?,
      companyName: json['companyName'] as String?,
      amount: asDouble(json['amount']),
      paidAmount: asDouble(json['paidAmount']) ?? 0,
      unpaidAmount: asDouble(json['unpaidAmount']) ?? 0,
      status: asInt(json['status']) ?? 0,
      contractDate: json['contractDate'] as String?,
      contactName: json['contactName'] as String?,
      contactMobile: json['contactMobile'] as String?,
      followUserName: json['followUserName'] as String?,
      fileCount: asInt(json['fileCount']),
      files: (json['files'] as List<dynamic>?)
              ?.map((e) => ContractFile.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      remark: json['remark'] as String?,
      createTime: json['createTime'] as String?,
    );
  }

  String get statusLabel {
    switch (status) {
      case 0:
        return '待审核';
      case 1:
        return '已生效';
      case 2:
        return '已驳回';
      case 3:
        return '失败签约';
      default:
        return '未知';
    }
  }
}
