String pad2(int n) => n.toString().padLeft(2, '0');

/// 2026-12-14
String dayKey(DateTime d) => '${d.year}-${pad2(d.month)}-${pad2(d.day)}';

/// 14:10
String hm(DateTime d) => '${pad2(d.hour)}:${pad2(d.minute)}';

const weekCn = ['日', '一', '二', '三', '四', '五', '六'];

/// 12月14日 · 星期一
String cnDate(DateTime d) => '${d.month}月${d.day}日 · 星期${weekCn[d.weekday % 7]}';

/// 十四 月名，和网页版一致
const monCn = ['一', '二', '三', '四', '五', '六', '七', '八', '九', '十', '十一', '十二'];

int isoWeek(DateTime d) {
  final t = DateTime(d.year, d.month, d.day);
  final thursday = t.add(Duration(days: 3 - ((t.weekday + 6) % 7)));
  final firstThursday = DateTime(thursday.year, 1, 4)
      .add(Duration(days: 3 - ((DateTime(thursday.year, 1, 4).weekday + 6) % 7)));
  return 1 + (thursday.difference(firstThursday).inDays / 7).round();
}

DateTime startOfWeek(DateTime d) =>
    DateTime(d.year, d.month, d.day).subtract(Duration(days: (d.weekday + 6) % 7));

/// 1 小时 25 分 / 25 分钟
String mDur(int m) {
  if (m < 60) return '$m 分钟';
  final rest = m % 60;
  return '${m ~/ 60} 小时${rest != 0 ? ' $rest 分' : ''}';
}

/// 今天 / 12/09
String dateShort(String key, String today) {
  if (key == today) return '今天';
  final parts = key.split('-');
  if (parts.length != 3) return key;
  return '${int.parse(parts[1])}/${int.parse(parts[2])}';
}

/// "9:00" → "09:00"；不是时间就落到 15:30（和网页版一致）
String normTime(String s) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s.trim());
  if (m == null) return '15:30';
  final h = int.parse(m.group(1)!);
  final mi = int.parse(m.group(2)!);
  if (h > 23 || mi > 59) return '15:30';
  return '${pad2(h)}:${pad2(mi)}';
}

/// 把 "14:10" 放到某一天上
DateTime atTime(DateTime day, String time) {
  final p = time.split(':');
  return DateTime(day.year, day.month, day.day,
      int.tryParse(p[0]) ?? 0, p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
}

int secondsBetween(int fromMs, int toMs) => ((toMs - fromMs) / 1000).round();
