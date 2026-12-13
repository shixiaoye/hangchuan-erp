class Intent {
  final int id;
  final int? customerId;
  final String? customerName;
  final String? productName;
  final int probability;
  final String? stage;
  final String? handler;
  final String? remark;
  final String? createTime;

  Intent({
    required this.id,
    this.customerId,
    this.customerName,
    this.productName,
    this.probability = 50,
    this.stage,
    this.handler,
    this.remark,
    this.createTime,
  });

  factory Intent.fromJson(Map<String, dynamic> json) {
    return Intent(
      id: json['id'] as int? ?? 0,
      customerId: json['customerId'] as int?,
      customerName: json['customerName'] as String?,
      productName: json['productName'] as String?,
      probability: json['probability'] as int? ?? 50,
      stage: json['stage'] as String?,
      handler: json['handler'] as String?,
      remark: json['remark'] as String?,
      createTime: json['createTime'] as String?,
    );
  }
}
