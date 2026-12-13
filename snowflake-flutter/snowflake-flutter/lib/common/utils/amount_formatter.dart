/// 金额展示格式化工具
///
/// 统一各页面口径：小额直接展示元并加千分位，达到万/亿量级时用中文单位，
/// 避免出现「¥14559.0万」这类双单位混用和未格式化的长数字。
class AmountFormatter {
  AmountFormatter._();

  static const _wan = 10000;
  static const _yi = 100000000;

  /// 格式化为带 ¥ 前缀的中文单位金额，如 ¥1,234 / ¥1.46万 / ¥1.46亿
  static String compact(dynamic amount) {
    final value = _toDouble(amount);
    if (value == null) return '-';
    final sign = value < 0 ? '-' : '';
    final abs = value.abs();
    if (abs >= _yi) return '$sign¥${_trim(abs / _yi)}亿';
    if (abs >= _wan) return '$sign¥${_trim(abs / _wan)}万';
    return '$sign¥${thousands(abs)}';
  }

  /// 仅千分位（保留必要小数），用于必须展示精确值的场景
  static String thousands(num? amount) {
    final value = _toDouble(amount);
    if (value == null) return '-';
    final isInt = value == value.roundToDouble();
    final fixed = isInt
        ? value.round().toString()
        : value.toStringAsFixed(2);
    final parts = fixed.split('.');
    final integer = parts[0];
    final buffer = StringBuffer();
    for (var i = 0; i < integer.length; i++) {
      if (i > 0 && (integer.length - i) % 3 == 0) buffer.write(',');
      buffer.write(integer[i]);
    }
    return parts.length > 1 ? '$buffer.${parts[1]}' : buffer.toString();
  }

  /// 万为单位的纯数字（不带 ¥），供「xx 万」这类既有排版复用
  static String wan(dynamic amount) {
    final value = _toDouble(amount);
    if (value == null) return '-';
    return _trim(value / _wan);
  }

  static double? _toDouble(dynamic amount) {
    if (amount == null) return null;
    if (amount is num) return amount.toDouble();
    return double.tryParse(amount.toString());
  }

  /// 去掉无意义的尾随 0：1.4600 → 1.46，1.00 → 1
  static String _trim(double value) {
    var text = value.toStringAsFixed(2);
    while (text.endsWith('0')) {
      text = text.substring(0, text.length - 1);
    }
    if (text.endsWith('.')) text = text.substring(0, text.length - 1);
    return text;
  }
}
