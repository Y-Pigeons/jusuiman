import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/models.dart';
import '../util/repeat.dart';
import '../util/time.dart';

/// 提醒：到点一次 + 督促（按间隔，最多 10 次，超过 3 小时停）。
/// 全部预先排进系统通知，App 关掉照样会响。
class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const _channel = 'jusuiman_remind';
  static const _nagMax = 10;
  static const _nagWindow = Duration(hours: 3);

  static const _nagLines = [
    '{title} 到点了。先做第一步就行。',
    '还在吗？{title} 已经过了 {m} 分钟。',
    '本猫不催第二遍……好吧，催一下：{title}。',
    '{title} 还没动。要不我陪你 5 分钟？',
  ];

  static bool get ready => _ready;

  static Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // 拿不到时区名就退回设备偏移，别让提醒整块挂掉
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_stat_cat'),
    );
    await _plugin.initialize(settings: settings);

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();

    await android?.createNotificationChannel(const AndroidNotificationChannel(
      _channel,
      '到点提醒',
      description: '到点了、该动了、本猫来催一下',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    ));

    _ready = true;
  }

  static Future<void> requestPermissions() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    await android?.requestExactAlarmsPermission();
  }

  static NotificationDetails _details() => const NotificationDetails(
        android: AndroidNotificationDetails(
          _channel,
          '到点提醒',
          channelDescription: '到点了、该动了、本猫来催一下',
          icon: 'ic_stat_cat',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          category: AndroidNotificationCategory.reminder,
        ),
      );

  /// 按当前任务重排全部提醒。删掉所有旧的再排，避免重复响。
  /// 排进一个队列里串行跑：连续几次保存也不会排出重复提醒。
  static Future<void> _queue = Future<void>.value();

  static Future<void> sync(List<Task> tasks, String today) {
    _queue = _queue.then((_) => _doSync(tasks, today)).catchError((_) {});
    return _queue;
  }

  /// 周期任务往后预排多少天 / 最多排多少条
  static const _futureDays = 35;
  static const _futureBudget = 300;

  static Future<void> _doSync(List<Task> tasks, String today) async {
    if (!_ready) return;
    await _plugin.cancelAll();
    // cancelAll 会连专注到点那一声一起清掉，重排完再补上
    await _scheduleFocusEnd();

    final now = DateTime.now();
    var id = 1000;

    for (final t in tasks) {
      if (t.done || t.dropped || t.time.isEmpty || !t.remind) continue;
      if (t.date.isNotEmpty && t.date != today) continue;
      final due = atTime(now, t.time);
      final r = await _scheduleOccurrence(
        t,
        due,
        now,
        id,
        left: 1000,
        pauseAware: true,
      );
      id = r.id;
    }

    // 重复任务：接下来 35 天里会出现的日子也提前排进系统，
    // 不用每天打开 App，到了那天到点照样响（含督促）。
    final todayDate = DateTime(now.year, now.month, now.day);
    final defs = tasks
        .where((t) => t.isRepeatDef && t.time.isNotEmpty && t.remind)
        .toList();
    var budgetLeft = _futureBudget;
    for (var di = 0; di < defs.length; di++) {
      final def = defs[di];
      final remainingDefs = defs.length - di;
      var left = (budgetLeft / remainingDefs).ceil();
      var used = 0;
      final horizon = def.repeat == 'every'
          ? (def.repeatEvery.clamp(1, 60) + 2).clamp(_futureDays, 62)
          : _futureDays;
      for (var offset = 1; offset <= horizon && left > 0; offset++) {
        final day =
            DateTime(todayDate.year, todayDate.month, todayDate.day + offset);
        final key = dayKey(day);
        if (def.repeatUntil.isNotEmpty &&
            key.compareTo(def.repeatUntil) > 0) {
          break;
        }
        if (!repeatMatches(def, day)) continue;
        final before = left;
        final r = await _scheduleOccurrence(
          def,
          atTime(day, def.time),
          now,
          id,
          left: left,
        );
        id = r.id;
        left = r.left;
        used += before - left;
      }
      budgetLeft = (budgetLeft - used).clamp(0, _futureBudget);
    }

    // 周日汇总：每周日 20:00 一句「这周做了几次」
    final weekStart = startOfWeek(now);
    final weekFrom = dayKey(weekStart);
    final weekTo =
        dayKey(DateTime(weekStart.year, weekStart.month, weekStart.day + 6));
    for (final def in tasks) {
      if (!def.isRepeatDef || !def.weeklySummary) continue;
      var done = 0;
      for (final t in tasks) {
        if (t.seriesId != def.id || !t.done) continue;
        if (t.date.compareTo(weekFrom) < 0 || t.date.compareTo(weekTo) > 0) {
          continue;
        }
        done++;
      }
      var when = DateTime(now.year, now.month, now.day, 20, 0);
      while (when.weekday != DateTime.sunday || !when.isAfter(now)) {
        when = DateTime(when.year, when.month, when.day + 1, 20, 0);
      }
      final body = done > 0
          ? '「${def.title}」这周做了 $done 次。做一次算一次，下周接着来。'
          : '「${def.title}」这周做了 0 次。没关系，下周挑一天重新开始。';
      await _schedule(
        id++,
        '橘岁满 · 周日汇总',
        body,
        when,
        repeat: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  /// 排某一天的一条任务：到点提醒 + 督促链（最多 10 次、3 小时内）。
  /// 返回下一个可用的通知 id 和剩余的排程额度。
  static Future<({int id, int left})> _scheduleOccurrence(
    Task t,
    DateTime due,
    DateTime now,
    int nextId, {
    required int left,
    bool pauseAware = false,
  }) async {
    var id = nextId;
    var room = left;
    final fireAt = due.subtract(Duration(minutes: t.remindLead));
    if (fireAt.isAfter(now) && room > 0) {
      final ok = await _schedule(
        id++,
        '橘岁满 · ${t.time}',
        t.remindLead > 0
            ? '${t.title} 还有 ${t.remindLead} 分钟。先做个开头也行。'
            : '${t.title} 到点了。本猫在这儿，先做第一步。',
        fireAt,
      );
      if (!ok) return (id: id, left: room);
      room--;
    }

    if (!t.nag || room <= 0) return (id: id, left: room);
    // 刚点了「开始专注」，给它 15 分钟安静（和网页版一个规矩）
    if (pauseAware &&
        t.nagPausedUntil != null &&
        now.millisecondsSinceEpoch < t.nagPausedUntil!) {
      return (id: id, left: room);
    }
    final gap = Duration(minutes: t.nagEvery.clamp(5, 180));
    for (var i = 1; i <= _nagMax; i++) {
      if (room <= 0) break;
      final at = fireAt.add(gap * i);
      if (at.difference(fireAt) > _nagWindow) break;
      if (at.isBefore(now)) continue;
      final line = _nagLines[(i - 1) % _nagLines.length]
          .replaceAll('{title}', t.title)
          .replaceAll('{m}', '${gap.inMinutes * i}');
      await _schedule(id++, '橘岁满 · ${t.time}', line, at);
      room--;
    }
    return (id: id, left: room);
  }

  static Future<bool> _schedule(
    int id,
    String title,
    String body,
    DateTime at, {
    DateTimeComponents? repeat,
  }) async {
    final when = tz.TZDateTime.from(at, tz.local);
    for (final mode in [
      AndroidScheduleMode.exactAllowWhileIdle,
      AndroidScheduleMode.inexactAllowWhileIdle,
    ]) {
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: when,
          notificationDetails: _details(),
          androidScheduleMode: mode,
          matchDateTimeComponents: repeat,
        );
        return true;
      } catch (_) {
        // 精确闹钟没授权就退到不精确，别把整批提醒都丢了
      }
    }
    return false;
  }

  /// 正在专注时把这条任务的提醒全部静音（近似做法：整体重排时跳过它）
  static Future<void> cancelAll() async {
    if (!_ready) return;
    await _plugin.cancelAll();
  }

  /* ---------------- 专注到点 ---------------- */

  // 一个不会和任务提醒（1000 起）撞上的 id
  static const _focusId = 999999;
  static int? _focusEndAt;
  static String _focusTitle = '';

  /// 开始专注时排一声「时间到了」：手机锁屏、App 被切走也不会漏。
  /// 每 15 秒的心跳只写数据、不重排通知，所以这一声会一直留着。
  static Future<void> armFocusEnd(DateTime at, String title) async {
    _focusEndAt = at.millisecondsSinceEpoch;
    _focusTitle = title;
    await _scheduleFocusEnd();
  }

  /// 提前停了 / 到点了 / 完成了：把这声撤掉
  static Future<void> disarmFocusEnd() async {
    _focusEndAt = null;
    if (!_ready) return;
    try {
      await _plugin.cancel(id: _focusId);
    } catch (_) {}
  }

  static Future<void> _scheduleFocusEnd() async {
    if (!_ready || _focusEndAt == null) return;
    final at = DateTime.fromMillisecondsSinceEpoch(_focusEndAt!);
    if (!at.isAfter(DateTime.now())) return;
    try {
      await _plugin.cancel(id: _focusId);
    } catch (_) {}
    await _schedule(
      _focusId,
      '橘岁满 · 时间到了',
      '$_focusTitle 这一段结束了。回来告诉本猫你写了什么，一句也行。',
      at,
    );
  }
}
