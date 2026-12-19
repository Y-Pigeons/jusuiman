import 'dart:math' as math;

/* ------------------------------------------------------------------ *
 * 生活记录：日记心情、碎碎念即时回应、年度统计的纯计算。
 * 页面只负责展示；这里不依赖 Flutter，方便单独验证。
 * ------------------------------------------------------------------ */

/// 日记可选的四种心情（和原型一致）
const moodOptions = <String>['挺好', '平静', '有点累', '不想说话'];

/// 碎碎念发出去后的即时回应（原型里的几句，加上轻量的情绪辨认）
const memoReplies = <String>[
  '记着了。',
  '嗯，我在听。',
  '这句我留着。',
  '那就先这样，不用解决。',
  '说完了就轻松点。',
];

String memoReplyFor(String content, {int? seed}) {
  final text = content.trim();
  if (RegExp(r'(累|困|烦|难过|委屈|崩|不想|焦虑|压力|想哭|撑不住)').hasMatch(text)) {
    return '先歇一会儿。这句本猫替你留着，不用急着解决。';
  }
  if (RegExp(r'(开心|高兴|好耶|终于|完成|成功|喜欢|幸福|轻松|不错)').hasMatch(text)) {
    return '记着了。今天这一点亮，值得留着。';
  }
  final i =
      ((seed ?? DateTime.now().millisecondsSinceEpoch) % memoReplies.length +
              memoReplies.length) %
          memoReplies.length;
  return memoReplies[i];
}

/// 一条记录的日期：优先用记录自己的 date，旧数据没有就看 createdAt。
String recordDayKey(Map<String, dynamic> record) {
  final date = (record['date'] as String? ?? '').trim();
  if (date.length >= 10) return date.substring(0, 10);
  final created = DateTime.tryParse(record['createdAt'] as String? ?? '');
  if (created == null) return '';
  return '${created.year.toString().padLeft(4, '0')}-'
      '${created.month.toString().padLeft(2, '0')}-'
      '${created.day.toString().padLeft(2, '0')}';
}

/// 记录属于哪一年；解析不了返回 null
int? recordYear(Map<String, dynamic> record) {
  final key = recordDayKey(record);
  if (key.length < 4) return null;
  return int.tryParse(key.substring(0, 4));
}

String? recordMood(Map<String, dynamic> record) {
  if (record['kind'] != 'diary') return null;
  final mood = (record['mood'] as String? ?? '').trim();
  return mood.isEmpty ? null : mood;
}

String? recordReply(Map<String, dynamic> record) {
  if (record['kind'] != 'memo') return null;
  final reply = (record['reply'] as String? ?? '').trim();
  return reply.isEmpty ? null : reply;
}

int recordChars(Map<String, dynamic> record) =>
    (record['content'] as String? ?? '').replaceAll(RegExp(r'\s+'), '').length;

class LifeYearStats {
  LifeYearStats({
    required this.year,
    required this.kind,
    required this.total,
    required this.activeDays,
    required this.monthCounts,
    required this.moodCounts,
    required this.kindCounts,
    required this.totalChars,
  });

  final int year;
  final String kind;
  final int total;
  final int activeDays;

  /// 1–12 月各有多少条
  final List<int> monthCounts;

  /// 心情 -> 出现次数（保持选项顺序）
  final Map<String, int> moodCounts;

  /// diary / memo / review -> 条数
  final Map<String, int> kindCounts;
  final int totalChars;

  bool get isEmpty => total == 0;

  int get maxMonthCount =>
      monthCounts.isEmpty ? 0 : monthCounts.reduce(math.max);

  int get topMonth {
    var best = 0;
    for (var i = 1; i < monthCounts.length; i++) {
      if (monthCounts[i] > monthCounts[best]) best = i;
    }
    return best + 1;
  }

  /// 出现最多的心情；没有心情记录返回 null
  String? get topMood {
    String? best;
    var bestCount = 0;
    for (final entry in moodCounts.entries) {
      if (entry.value > bestCount) {
        best = entry.key;
        bestCount = entry.value;
      }
    }
    return best;
  }
}

LifeYearStats computeLifeYearStats(
  List<Map<String, dynamic>> records,
  int year, {
  String kind = 'all',
}) {
  final monthCounts = List<int>.filled(12, 0);
  final moodCounts = <String, int>{for (final m in moodOptions) m: 0};
  final kindCounts = <String, int>{'diary': 0, 'memo': 0, 'review': 0};
  final days = <String>{};
  var total = 0;
  var totalChars = 0;
  for (final r in records) {
    final k = r['kind'] as String? ?? 'diary';
    if (k != 'diary' && k != 'memo' && k != 'review') continue;
    if (kind != 'all' && k != kind) continue;
    if (recordYear(r) != year) continue;
    final key = recordDayKey(r);
    if (key.isEmpty) continue;
    final month = int.tryParse(key.substring(5, 7)) ?? 0;
    if (month < 1 || month > 12) continue;
    total++;
    kindCounts[k] = (kindCounts[k] ?? 0) + 1;
    monthCounts[month - 1]++;
    days.add(key);
    totalChars += recordChars(r);
    final mood = recordMood(r);
    if (mood != null) {
      moodCounts[mood] = (moodCounts[mood] ?? 0) + 1;
    }
  }
  // 只留下出现过的心情，仍保持选项顺序（不认识的旧值放最后）
  final orderedMoods = <String, int>{};
  for (final m in moodOptions) {
    final n = moodCounts[m] ?? 0;
    if (n > 0) orderedMoods[m] = n;
  }
  for (final entry in moodCounts.entries) {
    if (!orderedMoods.containsKey(entry.key) && entry.value > 0) {
      orderedMoods[entry.key] = entry.value;
    }
  }
  return LifeYearStats(
    year: year,
    kind: kind,
    total: total,
    activeDays: days.length,
    monthCounts: monthCounts,
    moodCounts: orderedMoods,
    kindCounts: kindCounts,
    totalChars: totalChars,
  );
}

/// 年度统计里「橘岁满读到的」一句话
String lifeYearInsight(LifeYearStats s) {
  if (s.total == 0) {
    return '${s.year} 年还没有记录。写一句就算开了头，不用等特别的一天。';
  }
  final buf = StringBuffer(
    '${s.year} 年写了 ${s.total} 条记录，落在 ${s.activeDays} 天里，一共 ${s.totalChars} 个字。',
  );
  final top = s.topMood;
  if (top != null) {
    buf.write('心情出现最多的是「$top」（${s.moodCounts[top]} 次）。');
  }
  if (s.maxMonthCount > 0) {
    buf.write('${s.topMonth} 月写得最多（${s.maxMonthCount} 条）。');
  }
  buf.write('这些只是照个镜子，不评好坏。');
  return buf.toString();
}
