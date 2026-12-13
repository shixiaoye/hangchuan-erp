/// JSON 宽松解析工具。
///
/// 后端字段类型一旦变化（如 id 返回字符串、金额返回字符串/整数），
/// 直接 `as int?` / `as double?` 会在运行期抛类型错误导致整页崩溃。
/// 模型层统一用这些方法解析数字字段，解析失败时退化为 null。
library;

/// 转 int（支持 int / double / 数字字符串）
int? asInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  return int.tryParse(text) ?? double.tryParse(text)?.toInt();
}

/// 转 double（支持 int / double / 数字字符串）
double? asDouble(dynamic value) {
  if (value == null) return null;
  if (value is double) return value;
  if (value is num) return value.toDouble();
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  return double.tryParse(text);
}

/// 转 String（数字/布尔等非字符串值也能安全转换）
String? asString(dynamic value) {
  if (value == null) return null;
  return value is String ? value : value.toString();
}
