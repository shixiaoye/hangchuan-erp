/// 物料编辑临时数据（提交送货单页的明细行模型）
///
/// 从 submit_outbound_page.dart 提取为独立文件：物料编辑已拆为独立页面，
/// 两个页面都要用到同一个行模型，放在页面文件里会形成页面互相 import。
class TempMaterial {
  String? materialId;
  String materialCode = '';
  String name = '';
  String spec = '';
  String length = '';
  String material = '';
  String quantity = '';
  String unit = '';
  String unitPrice = '';
  String amount = '0.00';
  String? categoryId;
  // 分类只随采购订单明细带出并原样上送，供应商端不再提供选择入口
  String categoryName = '';
  String remark = '';
  // 捎带补发：来源原差异单明细ID（0=正常行）
  int parentDetailId = 0;

  Map<String, dynamic> toJson() => {
        'materialId': materialId,
        'materialCode': materialCode,
        'name': name,
        'spec': spec,
        'length': length,
        'material': material,
        'quantity': quantity,
        'unit': unit,
        'unitPrice': unitPrice,
        'amount': amount,
        'categoryId': categoryId,
        'categoryName': categoryName,
        'remark': remark,
        'parentDetailId': parentDetailId,
      };

  TempMaterial copy() => TempMaterial()
    ..materialId = materialId
    ..materialCode = materialCode
    ..name = name
    ..spec = spec
    ..length = length
    ..material = material
    ..quantity = quantity
    ..unit = unit
    ..unitPrice = unitPrice
    ..amount = amount
    ..categoryId = categoryId
    ..categoryName = categoryName
    ..remark = remark
    ..parentDetailId = parentDetailId;
}
