import '../data/extras.dart';

/* ------------------------------------------------------------------ *
 * 目标节奏提示：按进度和截止日期，说一句人话。
 * 不依赖 Flutter，方便单独验证边界。
 * ------------------------------------------------------------------ */

DateTime? _parseDay(String value) {
  final v = value.trim();
  if (v.isEmpty) return null;
  final d = DateTime.tryParse(v);
  if (d == null) return null;
  return DateTime(d.year, d.month, d.day);
}

String _md(DateTime d, DateTime today) =>
    d.year == today.year ? '${d.month}月${d.day}日' : '${d.year}年${d.month}月${d.day}日';

String _fmtPace(double n) {
  if (n >= 10) return n.ceil().toString();
  final s = n.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// 自由式目标的节奏提示：上次推进 + 距截止还有多久
String goalFreePaceText(GoalItem g, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final last = lastProgressText(g, now: now);
  final deadline = _parseDay(g.deadline);
  if (deadline == null) {
    return '$last · 没有截止日，按自己的步调来，想推进时记一笔就行。';
  }
  final daysLeft = deadline.difference(today).inDays;
  if (daysLeft < 0) {
    return '$last · 已过截止日，不用补账，想继续就从今天记一笔。';
  }
  if (daysLeft == 0) {
    return '$last · 今天截止，做一点点也算数。';
  }
  return '$last · 距截止还有 $daysLeft 天，不用赶，保持节奏就好。';
}

/// 目标卡片副标题：结构式给总量，自由式给上次推进与节奏
String goalSubtitle(GoalItem g, {DateTime? now}) {
  if (g.structured) {
    return '结构式 · 共 ${g.target} ${g.unit} · 已完成 ${g.progress} / ${g.target}';
  }
  final note = g.note.trim();
  return '自由式 · ${goalFreePaceText(g, now: now)}${note.isEmpty ? '' : ' · $note'}';
}

/// 自由式目标上次推进是什么时候
String lastProgressText(GoalItem g, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  DateTime? latest;
  for (final log in g.logs) {
    final d = _parseDay(log['date'] as String? ?? '');
    if (d == null) continue;
    if (latest == null || d.isAfter(latest)) latest = d;
  }
  if (latest == null) return '还没记过进展';
  final days = today.difference(latest).inDays;
  if (days <= 0) return '今天推进了一点';
  if (days == 1) return '昨天推进了一点';
  return '上次推进 $days 天前';
}

/// 结构式目标的节奏提示（进度条下面那一行）
String goalPaceText(GoalItem g, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final left = (g.target - g.progress).clamp(0, g.target);
  if (g.finished || left <= 0) {
    return '这一程走完了，可以给自己留一句。';
  }
  final deadline = _parseDay(g.deadline);
  final created = _parseDay(g.createdAt);

  DateTime? projected;
  if (g.progress > 0) {
    final elapsed = created == null
        ? 1
        : today.difference(created).inDays + 1;
    final rate = g.progress / (elapsed < 1 ? 1 : elapsed);
    if (rate > 0) {
      final daysNeed = (left / rate).ceil();
      projected = today.add(Duration(days: daysNeed));
    }
  }

  if (deadline == null) {
    if (projected == null) {
      return '还剩 $left ${g.unit}，记一笔就有自己的节奏了。';
    }
    return '还剩 $left ${g.unit} · 按这个速度约 ${_md(projected, today)} 走完';
  }

  final daysLeft = deadline.difference(today).inDays;
  if (daysLeft < 0) {
    return '已过截止日 · 还剩 $left ${g.unit}，按自己的节奏来';
  }
  if (daysLeft == 0) {
    return '今天截止 · 还剩 $left ${g.unit}';
  }
  final needPerDay = left / daysLeft;
  if (projected == null) {
    return '还剩 $left ${g.unit} · 还有 $daysLeft 天 · '
        '平均每天 ${_fmtPace(needPerDay)} ${g.unit} 就来得及';
  }
  if (!projected.isAfter(deadline)) {
    return '还剩 $left ${g.unit} · 还有 $daysLeft 天 · '
        '按这个速度约 ${_md(projected, today)} 走完，刚刚好';
  }
  final lateDays = projected.difference(deadline).inDays;
  return '还剩 $left ${g.unit} · 还有 $daysLeft 天 · '
      '按这个速度约 ${_md(projected, today)} 走完，比计划晚 $lateDays 天，可以调调节奏。';
}
