/// 数量格式化：<1000 原样；≥1000 显示几万（如 0.12万 / 1.5万 / 12.34万）；
/// 达到千万级显示几千万（如 1.23千万）；达到亿级显示几亿（如 1.12亿）。
/// 最多保留两位小数，去掉末尾多余的 0。
String formatCount(num value) {
  if (value < 1000) return value.toString();

  String trim(double d) {
    var s = d.toStringAsFixed(2);
    // 去掉末尾多余的 0 与小数点：1.50 → 1.5，2.00 → 2
    s = s.replaceAll(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
    return s;
  }

  if (value >= 100000000) return '${trim(value / 100000000)}亿';
  if (value >= 10000000) return '${trim(value / 10000000)}千万';
  return '${trim(value / 10000)}万';
}
