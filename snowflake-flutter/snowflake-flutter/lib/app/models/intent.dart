import '../../common/utils/json_utils.dart';

class Intent {
  final int id;
  final int? customerId;
  final String? customerName;
  final String? productName;
  final String? expectedDate;
  final String? deadline;
  final int probability;
  final String? stage;
  /// 关联跟进ID（补录合同时带上，便于合同回填跟进）
  final int? followId;
  /// 已转合同ID（status=1 时可跳转查看）
  final int? contractId;
  /// 后端状态：0=待补合同 1=已转合同 9=已失效
  final String? status;
  final String? handler;
  final String? remark;
  final String? createTime;

  Intent({
    required this.id,
    this.customerId,
    this.customerName,
    this.productName,
    this.expectedDate,
    this.deadline,
    this.probability = 50,
    this.stage,
    this.followId,
    this.contractId,
    this.status,
    this.handler,
    this.remark,
    this.createTime,
  });

  factory Intent.fromJson(Map<String, dynamic> json) {
    return Intent(
      id: asInt(json['id']) ?? 0,
      customerId: asInt(json['customerId']),
      customerName: json['customerName'] as String?,
      productName: json['productName'] as String?,
      expectedDate: json['expectedDate']?.toString(),
      deadline: json['deadline']?.toString(),
      probability: asInt(json['probability']) ?? 50,
      stage: json['stage'] as String?,
      followId: asInt(json['followId']),
      contractId: asInt(json['contractId']),
      status: json['status']?.toString(),
      handler: json['handler'] as String?,
      remark: json['remark'] as String?,
      createTime: json['createTime'] as String?,
    );
  }

  /// 意向状态文案
  String get statusName {
    switch (status) {
      case '0':
        return '待补合同';
      case '1':
        return '已转合同';
      case '9':
        return '已失效';
      default:
        return '待补合同';
    }
  }
}
