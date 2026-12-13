/// 格式化时间字符串为 "yyyy-MM-dd HH:mm:ss" 格式
/// 注意：后端返回 ISO8601（含 +08:00 时区标记），DateTime.parse 会转为 UTC，
/// 直接取字段会差 8 小时，需 toLocal() 转回本地时区再展示
String formatDateTime(String? time, {String placeholder = '-'}) {
  if (time == null || time.isEmpty) return placeholder;
  try {
    final dt = DateTime.parse(time).toLocal();
    final y = dt.year.toString();
    final M = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$y-$M-$d $h:$m:$s';
  } catch (_) {
    return time;
  }
}
