/// 供应商端统一时间格式化工具
///
/// 显示规范：
/// - 标题为「日期」的字段（如 送货日期 / 下单日期）：显示 yyyy-MM-dd
/// - 标题为「时间」的字段（如 创建时间 / 操作时间）：显示 yyyy-MM-dd HH:mm，
///   若时间部分为 00（当日零点）则只显示 yyyy-MM-dd
/// - Go 零值时间（0001-01-01 / 0000-00-00）与空值返回 '-'
/// - 兼容 RFC3339（2026-07-20T10:30:00+08:00）与空格分隔格式
String formatBizTime(dynamic value, {bool isDate = false}) {
  if (value == null) return '-';
  final s = value.toString().trim();
  if (s.isEmpty) return '-';

  // 归一化 RFC3339：T → 空格
  final t = s.replaceFirst('T', ' ');
  final body = t.length > 19 ? t.substring(0, 19) : t;
  if (body.length < 10) return s; // 非标准格式原样返回

  // Go 零值时间过滤
  if (body.startsWith('0001-01-01') || body.startsWith('0000-00-00')) {
    return '-';
  }

  final datePart = body.substring(0, 10);
  if (isDate) return datePart; // 日期类：仅年月日

  // 时间类：判断是否为当日零点（00:00:00 / 00:00）
  final timePart = body.length > 10 ? body.substring(10).trim() : '';
  if (timePart.isEmpty) return datePart;
  final hms = timePart.split(':');
  final h = hms.isNotEmpty ? hms[0] : '';
  final m = hms.length > 1 ? hms[1] : '';
  final sec = hms.length > 2 ? hms[2] : '';
  if (h == '00' && m == '00' && (sec.isEmpty || sec == '00')) {
    return datePart; // 零点只显示日期
  }

  return body.length >= 16 ? body.substring(0, 16) : body;
}
