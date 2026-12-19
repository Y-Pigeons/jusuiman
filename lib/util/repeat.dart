import '../data/models.dart';
import 'time.dart';

/// [day] 这天是否落在重复定义 [def] 的规则里（含开始日期与重复截止日）。
///
/// 任务存储和提醒预约共用这一份规则，避免两处算得不一样。
bool repeatMatches(Task def, DateTime day) {
  final key = dayKey(day);
  if (def.repeatUntil.isNotEmpty && key.compareTo(def.repeatUntil) > 0) {
    return false;
  }
  if (key.compareTo(def.date) < 0) return false;
  final start = DateTime.tryParse(def.date);
  switch (def.repeat) {
    case 'daily':
      return true;
    case 'weekdays':
      return day.weekday <= 5;
    case 'weekly':
      final days = def.repeatDays.isEmpty
          ? (start == null ? const <int>[] : [start.weekday])
          : def.repeatDays;
      return days.contains(day.weekday);
    case 'monthly':
      return start != null && day.day == start.day;
    case 'every':
      if (start == null) return true;
      final diff = DateTime.utc(day.year, day.month, day.day)
          .difference(DateTime.utc(start.year, start.month, start.day))
          .inDays;
      final step = def.repeatEvery.clamp(1, 60);
      return diff >= 0 && diff % step == 0;
    default:
      return false;
  }
}
