import '../util/lunar.dart';
import '../util/time.dart';

/* ------------------------------------------------------------------ *
 * 成长里的「目标」、重要日子、橘岁满的长期记忆
 * 都存进同一份本地 JSON，随备份一起走。
 * ------------------------------------------------------------------ */

/// 一个目标追踪：结构式（有总节数/次数）或自由式（只记进展）。
class GoalItem {
  GoalItem({
    required this.id,
    required this.title,
    this.kind = 'free',
    this.target = 0,
    this.progress = 0,
    this.unit = '节',
    this.note = '',
    this.deadline = '',
    this.createdAt = '',
    List<Map<String, dynamic>>? logs,
  }) : logs = logs ?? [];

  String id;
  String title;

  /// structured / free
  String kind;

  /// 结构式：一共多少（节 / 次 / 章）；自由式不用
  int target;
  int progress;
  String unit;
  String note;

  /// 可选的截止日期 YYYY-MM-DD
  String deadline;
  String createdAt;

  /// 进展日志：{id, date, content, delta}
  List<Map<String, dynamic>> logs;

  bool get structured => kind == 'structured' && target > 0;
  double get ratio {
    if (!structured) return 0;
    return (progress / target).clamp(0.0, 1.0);
  }

  int get percent => (ratio * 100).round();
  bool get finished => structured && progress >= target;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'kind': kind,
        'target': target,
        'progress': progress,
        'unit': unit,
        'note': note,
        'deadline': deadline,
        'createdAt': createdAt,
        'logs': logs,
      };

  factory GoalItem.fromJson(Map<String, dynamic> j) => GoalItem(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        kind: (j['kind'] ?? 'free') as String,
        target: (j['target'] as num?)?.toInt() ?? 0,
        progress: (j['progress'] as num?)?.toInt() ?? 0,
        unit: (j['unit'] ?? '节') as String,
        note: (j['note'] ?? '') as String,
        deadline: (j['deadline'] ?? '') as String,
        createdAt: (j['createdAt'] ?? '') as String,
        logs: ((j['logs'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
      );
}

/// 重要的日子：生日、纪念日、一次性的约定。
class ImportantDay {
  ImportantDay({
    required this.id,
    required this.title,
    required this.date,
    this.kind = 'birthday',
    String calendar = 'solar',
    String repeat = 'yearly',
    this.remindDays = 3,
    this.note = '',
  })  : calendar = normalizeCalendar(calendar),
        repeat = normalizeRepeat(repeat);

  static String normalizeCalendar(String? value) =>
      value == 'lunar' ? 'lunar' : 'solar';

  static String normalizeRepeat(String? value) =>
      value == 'monthly' || value == 'once' ? value! : 'yearly';

  String id;
  String title;

  /// YYYY-MM-DD
  String date;

  /// birthday / anniversary / once
  String kind;

  /// solar 公历 / lunar 农历
  String calendar;

  /// yearly 每年 / monthly 每月 / once 只一次
  String repeat;

  int remindDays;
  String note;

  bool get yearly => repeat == 'yearly';

  String get calendarLabel => calendar == 'lunar' ? '农历' : '公历';

  /// 简短重复文案：每年 / 每月 / 一次
  String get repeatLabel => switch (repeat) {
        'monthly' => '每月',
        'once' => '一次',
        _ => '每年',
      };

  static DateTime? _parse(String value) {
    final p = value.split('-');
    if (p.length != 3) return null;
    final y = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    final d = int.tryParse(p[2]);
    if (y == null || m == null || d == null) return null;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final date = DateTime(y, m, d);
    if (date.month != m || date.day != d) return null;
    return date;
  }

  /// 接下来（含今天）的那一天；只一次的日子即使过去也返回原日期。
  DateTime? nextOccurrence([DateTime? from]) {
    final d = _parse(date);
    if (d == null) return null;
    final now = from ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (repeat == 'once') return d;
    if (calendar == 'lunar') {
      final lunarNext = _nextLunar(today, d);
      if (lunarNext != null) return lunarNext;
    }
    if (repeat == 'monthly') return _nextSolarMonthly(today, d.day);
    return _nextSolarYearly(today, d.month, d.day);
  }

  DateTime? _nextSolarYearly(DateTime today, int month, int day) {
    for (var y = today.year; y <= today.year + 10; y++) {
      final maxDay = DateTime(y, month + 1, 0).day;
      final c = DateTime(y, month, day > maxDay ? maxDay : day);
      if (!c.isBefore(today)) return c;
    }
    return null;
  }

  DateTime? _nextSolarMonthly(DateTime today, int day) {
    for (var i = 0; i < 24; i++) {
      final first = DateTime(today.year, today.month + i, 1);
      final maxDay = DateTime(first.year, first.month + 1, 0).day;
      final c = DateTime(
        first.year,
        first.month,
        day > maxDay ? maxDay : day,
      );
      if (!c.isBefore(today)) return c;
    }
    return null;
  }

  int _lunarMonthLen(LunarDate l) =>
      l.isLeap ? lunarLeapDays(l.year) : lunarMonthDays(l.year, l.month);

  /// 农历的下一次：每年按同月同日（闰月生日在平年按普通月过），
  /// 每月按同一个农历日（小月没有三十就按廿九过）。
  DateTime? _nextLunar(DateTime today, DateTime origin) {
    final base = solarToLunar(origin);
    if (base == null) return null;
    final monthly = repeat == 'monthly';
    final maxDays = monthly ? 70 : 420;
    for (var i = 0; i <= maxDays; i++) {
      final candidate = DateTime(today.year, today.month, today.day + i);
      final l = solarToLunar(candidate);
      if (l == null) return null;
      final dayHit = l.day == base.day ||
          (base.day == 30 && l.day == 29 && _lunarMonthLen(l) == 29);
      if (!dayHit) continue;
      if (monthly) return candidate;
      if (l.month != base.month) continue;
      final hasTargetLeap = lunarLeapMonth(l.year) == base.month;
      if (base.isLeap && hasTargetLeap) {
        if (!l.isLeap) continue;
      } else if (l.isLeap) {
        continue;
      }
      return candidate;
    }
    return null;
  }

  int daysUntil([DateTime? from]) {
    final now = from ?? DateTime.now();
    final next = nextOccurrence(now);
    if (next == null) return 0;
    final today = DateTime(now.year, now.month, now.day);
    return next.difference(today).inDays;
  }

  String get kindLabel => switch (kind) {
        'anniversary' => '纪念日',
        'once' => '约定',
        _ => '生日',
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': date,
        'kind': kind,
        'calendar': calendar,
        'repeat': repeat,
        'yearly': yearly,
        'remindDays': remindDays,
        'note': note,
      };

  factory ImportantDay.fromJson(Map<String, dynamic> j) => ImportantDay(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        date: (j['date'] ?? '') as String,
        kind: (j['kind'] ?? 'birthday') as String,
        calendar: normalizeCalendar(j['calendar'] as String?),
        repeat: normalizeRepeat(
          (j['repeat'] as String?) ??
              (j['yearly'] == false ? 'once' : 'yearly'),
        ),
        remindDays: (j['remindDays'] as num?)?.toInt() ?? 3,
        note: (j['note'] ?? '') as String,
      );
}

/// 橘岁满的长期记忆：平时不塞进上下文，聊到相关的事才取出来。
class AiMemory {
  AiMemory({
    required this.id,
    required this.content,
    this.category = 'pref',
    this.createdAt = '',
    this.source = 'manual',
    this.pinned = false,
    this.auto = false,
  });

  String id;
  String content;

  /// pref 偏好 / rule 规律 / sum 摘要
  String category;
  String createdAt;
  String source;

  /// 置顶：排在前面，也不会被自动压缩挤掉
  bool pinned;

  /// 来自聊天后台自动压缩的摘要
  bool auto;

  String get categoryLabel => switch (category) {
        'rule' => '规律',
        'sum' => '摘要',
        _ => '偏好',
      };

  bool get isAuto => auto || source == 'auto';

  String get sourceLabel {
    if (isAuto) return '自动压缩';
    return switch (source) {
      'ai' => '橘岁满记下',
      'demo' => '演示',
      _ => '手动记下',
    };
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'content': content,
        'category': category,
        'createdAt': createdAt,
        'source': source,
        'pinned': pinned,
        'auto': auto,
      };

  factory AiMemory.fromJson(Map<String, dynamic> j) => AiMemory(
        id: j['id'] as String,
        content: (j['content'] ?? '') as String,
        category: (j['category'] ?? 'pref') as String,
        createdAt: (j['createdAt'] ?? '') as String,
        source: (j['source'] ?? 'manual') as String,
        pinned: j['pinned'] == true,
        auto: j['auto'] == true,
      );
}

/// 重要日子的日期展示：12 月 25 日
String dayMonthCn(String key) {
  final p = key.split('-');
  if (p.length != 3) return key;
  return '${int.tryParse(p[1]) ?? p[1]} 月 ${int.tryParse(p[2]) ?? p[2]} 日';
}

/// 今天往后/往前 n 天的 dayKey
String dayKeyOffset(int days) => dayKey(DateTime.now().add(Duration(days: days)));

/// 流程（SOP）：把重复的事存成一套步骤，照着走一遍就好。
class SopItem {
  SopItem({
    required this.id,
    required this.title,
    required this.steps,
    this.usedCount = 0,
    this.lastUsedAt = '',
    this.createdAt = '',
  });

  String id;
  String title;
  List<String> steps;
  int usedCount;
  String lastUsedAt;
  String createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'steps': steps,
        'usedCount': usedCount,
        'lastUsedAt': lastUsedAt,
        'createdAt': createdAt,
      };

  factory SopItem.fromJson(Map<String, dynamic> j) => SopItem(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        steps: ((j['steps'] as List?) ?? const [])
            .map((e) => e.toString())
            .where((e) => e.trim().isNotEmpty)
            .toList(),
        usedCount: (j['usedCount'] as num?)?.toInt() ?? 0,
        lastUsedAt: (j['lastUsedAt'] ?? '') as String,
        createdAt: (j['createdAt'] ?? '') as String,
      );
}

/// 每日模板里的一条事项。
class TemplateItem {
  TemplateItem({required this.title, this.time = ''});

  String title;
  String time;

  Map<String, dynamic> toJson() => {'title': title, 'time': time};

  factory TemplateItem.fromJson(Map<String, dynamic> j) => TemplateItem(
        title: (j['title'] ?? '') as String,
        time: (j['time'] ?? '') as String,
      );
}

/// 每日模板：工作日 / 周末；套用到今天时复制成任务，不消耗模板本身。
class DayTemplate {
  DayTemplate({
    required this.id,
    required this.name,
    required this.items,
  });

  String id;
  String name;
  List<TemplateItem> items;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory DayTemplate.fromJson(Map<String, dynamic> j) => DayTemplate(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        items: ((j['items'] as List?) ?? const [])
            .map(
              (e) => TemplateItem.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .where((e) => e.title.trim().isNotEmpty)
            .toList(),
      );
}