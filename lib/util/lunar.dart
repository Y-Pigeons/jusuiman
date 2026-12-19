/// 公历 / 农历互转（1900–2100），标准查表法。
///
/// 只用于重要日子的「农历每年 / 农历每月」和日期旁边的农历显示，
/// 不依赖网络，也不需要额外的包。
library;

const List<int> _lunarInfo = [
  0x04bd8, 0x04ae0, 0x0a570, 0x054d5, 0x0d260, 0x0d950, 0x16554, 0x056a0, 0x09ad0, 0x055d2,
  0x04ae0, 0x0a5b6, 0x0a4d0, 0x0d250, 0x1d255, 0x0b540, 0x0d6a0, 0x0ada2, 0x095b0, 0x14977,
  0x04970, 0x0a4b0, 0x0b4b5, 0x06a50, 0x06d40, 0x1ab54, 0x02b60, 0x09570, 0x052f2, 0x04970,
  0x06566, 0x0d4a0, 0x0ea50, 0x16a95, 0x05ad0, 0x02b60, 0x186e3, 0x092e0, 0x1c8d7, 0x0c950,
  0x0d4a0, 0x1d8a6, 0x0b550, 0x056a0, 0x1a5b4, 0x025d0, 0x092d0, 0x0d2b2, 0x0a950, 0x0b557,
  0x06ca0, 0x0b550, 0x15355, 0x04da0, 0x0a5b0, 0x14573, 0x052b0, 0x0a9a8, 0x0e950, 0x06aa0,
  0x0aea6, 0x0ab50, 0x04b60, 0x0aae4, 0x0a570, 0x05260, 0x0f263, 0x0d950, 0x05b57, 0x056a0,
  0x096d0, 0x04dd5, 0x04ad0, 0x0a4d0, 0x0d4d4, 0x0d250, 0x0d558, 0x0b540, 0x0b6a0, 0x195a6,
  0x095b0, 0x049b0, 0x0a974, 0x0a4b0, 0x0b27a, 0x06a50, 0x06d40, 0x0af46, 0x0ab60, 0x09570,
  0x04af5, 0x04970, 0x064b0, 0x074a3, 0x0ea50, 0x06b58, 0x05ac0, 0x0ab60, 0x096d5, 0x092e0,
  0x0c960, 0x0d954, 0x0d4a0, 0x0da50, 0x07552, 0x056a0, 0x0abb7, 0x025d0, 0x092d0, 0x0cab5,
  0x0a950, 0x0b4a0, 0x0baa4, 0x0ad50, 0x055d9, 0x04ba0, 0x0a5b0, 0x15176, 0x052b0, 0x0a930,
  0x07954, 0x06aa0, 0x0ad50, 0x05b52, 0x04b60, 0x0a6e6, 0x0a4e0, 0x0d260, 0x0ea65, 0x0d530,
  0x05aa0, 0x076a3, 0x096d0, 0x04afb, 0x04ad0, 0x0a4d0, 0x1d0b6, 0x0d250, 0x0d520, 0x0dd45,
  0x0b5a0, 0x056d0, 0x055b2, 0x049b0, 0x0a577, 0x0a4b0, 0x0aa50, 0x1b255, 0x06d20, 0x0ada0,
  0x14b63, 0x09370, 0x049f8, 0x04970, 0x064b0, 0x168a6, 0x0ea50, 0x06aa0, 0x1a6c4, 0x0aae0,
  0x092e0, 0x0d2e3, 0x0c960, 0x0d557, 0x0d4a0, 0x0da50, 0x05d55, 0x056a0, 0x0a6d0, 0x055d4,
  0x052d0, 0x0a9b8, 0x0a950, 0x0b4a0, 0x0b6a6, 0x0ad50, 0x055a0, 0x0aba4, 0x0a5b0, 0x052b0,
  0x0b273, 0x06930, 0x07337, 0x06aa0, 0x0ad50, 0x14b55, 0x04b60, 0x0a570, 0x054e4, 0x0d160,
  0x0e968, 0x0d520, 0x0daa0, 0x16aa6, 0x056d0, 0x04ae0, 0x0a9d4, 0x0a2d0, 0x0d150, 0x0f252,
  0x0d520,
];

final DateTime _lunarEpoch = DateTime.utc(1900, 1, 31);

/// 农历日期。
class LunarDate {
  const LunarDate(this.year, this.month, this.day, {this.isLeap = false});

  final int year;
  final int month;
  final int day;
  final bool isLeap;

  String get monthLabel => '${isLeap ? '闰' : ''}${lunarMonthName(month)}';
  String get dayLabel => lunarDayName(day);
  String get label => '农历$monthLabel$dayLabel';
}

const List<String> _monthNames = [
  '一',
  '二',
  '三',
  '四',
  '五',
  '六',
  '七',
  '八',
  '九',
  '十',
  '十一',
  '十二',
];

/// 正月 / 二月 / … / 十一月 / 十二月
String lunarMonthName(int month) {
  if (month < 1 || month > 12) return '';
  return month == 1 ? '正月' : '${_monthNames[month - 1]}月';
}

const List<String> _dayDigits = ['一', '二', '三', '四', '五', '六', '七', '八', '九', '十'];

/// 初一 … 初十 / 十一 … 二十 / 廿一 … 三十
String lunarDayName(int day) {
  if (day < 1 || day > 30) return '';
  if (day == 10) return '初十';
  if (day == 20) return '二十';
  if (day == 30) return '三十';
  final tens = day ~/ 10;
  final prefix = switch (tens) {
    0 => '初',
    1 => '十',
    _ => '廿',
  };
  return '$prefix${_dayDigits[(day % 10) - 1]}';
}

bool _validYear(int y) => y >= 1900 && y <= 2100;

int lunarLeapMonth(int year) {
  if (!_validYear(year)) return 0;
  return _lunarInfo[year - 1900] & 0xf;
}

int lunarLeapDays(int year) {
  if (!_validYear(year) || lunarLeapMonth(year) == 0) return 0;
  return (_lunarInfo[year - 1900] & 0x10000) != 0 ? 30 : 29;
}

/// 农历某年某月（非闰月）的天数：29 或 30。
int lunarMonthDays(int year, int month) {
  if (!_validYear(year) || month < 1 || month > 12) return 0;
  return (_lunarInfo[year - 1900] & (0x10000 >> month)) != 0 ? 30 : 29;
}

int lunarYearDays(int year) {
  if (!_validYear(year)) return 0;
  var sum = 348;
  for (var i = 0x8000; i > 0x8; i >>= 1) {
    if ((_lunarInfo[year - 1900] & i) != 0) sum++;
  }
  return sum + lunarLeapDays(year);
}

int _utcDays(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).difference(_lunarEpoch).inDays;

/// 公历 → 农历；超出 1900–2100 范围返回 null。
LunarDate? solarToLunar(DateTime solar) {
  final offset0 = _utcDays(solar);
  if (offset0 < 0) return null;
  var offset = offset0;
  var y = 1900;
  while (y <= 2100) {
    final yd = lunarYearDays(y);
    if (offset < yd) break;
    offset -= yd;
    y++;
  }
  if (y > 2100) return null;
  final leap = lunarLeapMonth(y);
  for (var m = 1; m <= 12; m++) {
    final md = lunarMonthDays(y, m);
    if (offset < md) return LunarDate(y, m, offset + 1);
    offset -= md;
    if (leap == m) {
      final ld = lunarLeapDays(y);
      if (offset < ld) return LunarDate(y, m, offset + 1, isLeap: true);
      offset -= ld;
    }
  }
  return null;
}

/// 农历 → 公历；日期不存在（如小月的三十）时返回 null。
DateTime? lunarToSolar(
  int lunarYear,
  int lunarMonth,
  int lunarDay, {
  bool isLeapMonth = false,
}) {
  if (!_validYear(lunarYear)) return null;
  if (lunarMonth < 1 || lunarMonth > 12) return null;
  if (lunarDay < 1 || lunarDay > 30) return null;
  if (isLeapMonth && lunarLeapMonth(lunarYear) != lunarMonth) return null;
  final maxDay = isLeapMonth
      ? lunarLeapDays(lunarYear)
      : lunarMonthDays(lunarYear, lunarMonth);
  if (lunarDay > maxDay) return null;

  var offset = 0;
  for (var y = 1900; y < lunarYear; y++) {
    offset += lunarYearDays(y);
  }
  for (var m = 1; m < lunarMonth; m++) {
    offset += lunarMonthDays(lunarYear, m);
    if (lunarLeapMonth(lunarYear) == m) offset += lunarLeapDays(lunarYear);
  }
  if (isLeapMonth) offset += lunarMonthDays(lunarYear, lunarMonth);
  offset += lunarDay - 1;
  final solar = _lunarEpoch.add(Duration(days: offset));
  return DateTime(solar.year, solar.month, solar.day);
}

/// 公历日期旁边的农历：农历十一月十七
String lunarLabelOf(DateTime solar) {
  final lunar = solarToLunar(solar);
  if (lunar == null) return '';
  return lunar.label;
}
