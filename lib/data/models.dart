import '../util/time.dart';

/// 任务。字段名和网页版的 tasks 保持一致，方便以后互通。
class Task {
  Task({
    required this.id,
    required this.title,
    this.date = '',
    this.time = '',
    this.dur = 25,
    this.tag = '工作',
    this.status = 'todo',
    this.source = 'manual',
    this.focusMin = 0,
    this.carry = 0,
    this.note = '',
    this.review = '',
    this.doneAt,
    this.steps = const [],
    this.stepDone = const [],
    this.remind = true,
    this.remindLead = 0,
    this.nag = false,
    this.nagEvery = 5,
    this.reminded,
    this.nagCount = 0,
    this.nagPausedUntil,
    this.lastNagAt,
    this.repeat = 'none',
    this.repeatDays = const [],
    this.repeatEvery = 2,
    this.repeatUntil = '',
    this.weeklySummary = false,
    this.seriesId = '',
  });

  String id;
  String title;
  String date;
  String time;
  int dur;
  String tag;
  String status;
  String source;
  int focusMin;
  int carry;
  String note;
  String review;
  String? doneAt;
  List<String> steps;

  /// 和 [steps] 一一对应：这一步有没有做过
  List<bool> stepDone;

  bool remind;
  int remindLead;
  bool nag;
  int nagEvery;
  String? reminded;
  int nagCount;
  int? nagPausedUntil;
  int? lastNagAt;

  /// 重复规则：none / daily / weekdays / weekly / monthly / every
  String repeat;

  /// weekly 用：周一=1 … 周日=7
  List<int> repeatDays;

  /// every 用：每 N 天
  int repeatEvery;

  /// 重复到哪天（空 = 一直）
  String repeatUntil;

  /// 周日汇总：周日晚上把这周做了几次说一句
  bool weeklySummary;

  /// 属于哪个重复系列（重复实例才有，重复定义本身为空）
  String seriesId;

  bool get done => status == 'done';

  /// 「不做了」：从待办里放下，不算完成也不算欠着
  bool get dropped => status == 'dropped';

  /// 还放在待办里的任务（没完成、也没放下）
  bool get isOpen => !done && !dropped;

  bool get hasTime => time.isNotEmpty;

  bool stepChecked(int index) =>
      index >= 0 && index < stepDone.length && stepDone[index];

  int get stepsDoneCount {
    var count = 0;
    for (var i = 0; i < steps.length; i++) {
      if (stepChecked(i)) count++;
    }
    return count;
  }

  /// 是不是「重复定义」本身：藏在幕后，列表里只显示它生成的实例
  bool get isRepeatDef => repeat != 'none' && seriesId.isEmpty;

  /// 是不是某个重复系列生成的实例
  bool get isRepeatInstance => seriesId.isNotEmpty;

  /// 重复到哪天的短文案：12月31日 / 2027年1月15日
  String get repeatUntilLabel {
    final d = DateTime.tryParse(repeatUntil);
    if (d == null) return repeatUntil;
    if (d.year == DateTime.now().year) return '${d.month}月${d.day}日';
    return '${d.year}年${d.month}月${d.day}日';
  }

  /// 「每天」「工作日」这种一句话说明；不重复返回空串
  String get repeatLabel {
    final base = switch (repeat) {
      'daily' => '每天',
      'weekdays' => '工作日',
      'weekly' => repeatDays.isEmpty
          ? '每周'
          : '每周${repeatDays.map((d) => weekCn[d % 7]).join('')}',
      'monthly' => '每月',
      'every' => '每 $repeatEvery 天',
      _ => '',
    };
    if (base.isEmpty) return '';
    if (repeatUntil.isNotEmpty) return '$base · 到$repeatUntilLabel';
    return base;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': date,
        'time': time,
        'dur': dur,
        'tag': tag,
        'status': status,
        'source': source,
        'focusMin': focusMin,
        'carry': carry,
        'note': note,
        'review': review,
        'doneAt': doneAt,
        'steps': steps,
        'stepDone': stepDone,
        'remind': remind,
        'remindLead': remindLead,
        'nag': nag,
        'nagEvery': nagEvery,
        'reminded': reminded,
        'nagCount': nagCount,
        'nagPausedUntil': nagPausedUntil,
        'lastNagAt': lastNagAt,
        'repeat': repeat,
        'repeatDays': repeatDays,
        'repeatEvery': repeatEvery,
        'repeatUntil': repeatUntil,
        'weeklySummary': weeklySummary,
        'seriesId': seriesId,
      };

  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        date: (j['date'] ?? '') as String,
        time: (j['time'] ?? '') as String,
        dur: (j['dur'] as num?)?.toInt() ?? 25,
        tag: (j['tag'] ?? '工作') as String,
        status: (j['status'] ?? 'todo') as String,
        source: (j['source'] ?? 'manual') as String,
        focusMin: (j['focusMin'] as num?)?.toInt() ?? 0,
        carry: (j['carry'] as num?)?.toInt() ?? 0,
        note: (j['note'] ?? '') as String,
        review: (j['review'] ?? '') as String,
        doneAt: j['doneAt'] as String?,
        steps: ((j['steps'] as List?) ?? const []).map((e) => e.toString()).toList(),
        stepDone: ((j['stepDone'] as List?) ?? const [])
            .map((e) => e == true)
            .toList(),
        remind: j['remind'] as bool? ?? true,
        remindLead: (j['remindLead'] as num?)?.toInt() ?? 0,
        nag: j['nag'] as bool? ?? false,
        nagEvery: (j['nagEvery'] as num?)?.toInt() ?? 5,
        reminded: j['reminded'] as String?,
        nagCount: (j['nagCount'] as num?)?.toInt() ?? 0,
        nagPausedUntil: (j['nagPausedUntil'] as num?)?.toInt(),
        lastNagAt: (j['lastNagAt'] as num?)?.toInt(),
        repeat: (j['repeat'] ?? 'none') as String,
        repeatDays:
            ((j['repeatDays'] as List?) ?? const []).map((e) => (e as num).toInt()).toList(),
        repeatEvery: (j['repeatEvery'] as num?)?.toInt() ?? 2,
        repeatUntil: (j['repeatUntil'] ?? '') as String,
        weeklySummary: j['weeklySummary'] as bool? ?? false,
        seriesId: (j['seriesId'] ?? '') as String,
      );
}

/// 一段专注：开始时间、结束时间、熬了多少分钟。
class FocusSession {
  FocusSession({
    required this.id,
    required this.title,
    required this.date,
    required this.startAt,
    required this.start,
    this.endAt,
    this.end,
    this.taskId,
    this.min = 0,
    this.sec = 0,
    this.done = false,
    this.beat,
    this.segs = const [],
  });

  String id;
  String? taskId;
  String title;
  String date;
  int startAt;
  int? endAt;
  String start;
  String? end;
  int min;
  int sec;
  bool done;
  int? beat;

  /// 真实专注的每一小段（[开始毫秒, 结束毫秒]）：按一次暂停就切开一段。
  /// 最后一段如果还开着，结束时间是 0。
  List<List<int>> segs;

  bool get running => endAt == null;

  /// 真的在专注的那些段（去掉还没收尾的）
  List<List<int>> get doneSegs => segs.where((s) => s.length > 1 && s[1] > s[0]).toList();

  /// 中间停过（不止一段）
  bool get broken => doneSegs.length > 1;

  /// 画时间轴用：把还没收尾的那一段按「现在」补齐
  List<List<int>> get renderSegs {
    final now = DateTime.now().millisecondsSinceEpoch;
    return segs
        .where((s) => s.length > 1)
        .map((s) => [s[0], s[1] > 0 ? s[1] : now])
        .where((s) => s[1] > s[0])
        .toList();
  }

  /// "09:04 – 09:22 · 18 分钟"
  String get spanText {
    final tail = end == null ? '进行中' : end!;
    return '$start – $tail';
  }

  String get durText => '$min 分钟';

  Map<String, dynamic> toJson() => {
        'id': id,
        'taskId': taskId,
        'title': title,
        'date': date,
        'startAt': startAt,
        'endAt': endAt,
        'start': start,
        'end': end,
        'min': min,
        'sec': sec,
        'done': done,
        'beat': beat,
        'segs': segs,
      };

  factory FocusSession.fromJson(Map<String, dynamic> j) => FocusSession(
        id: j['id'] as String,
        taskId: j['taskId'] as String?,
        title: (j['title'] ?? '自由专注') as String,
        date: (j['date'] ?? '') as String,
        startAt: (j['startAt'] as num?)?.toInt() ?? 0,
        endAt: (j['endAt'] as num?)?.toInt(),
        start: (j['start'] ?? '') as String,
        end: j['end'] as String?,
        min: (j['min'] as num?)?.toInt() ?? 0,
        sec: (j['sec'] as num?)?.toInt() ?? 0,
        done: j['done'] as bool? ?? false,
        beat: (j['beat'] as num?)?.toInt(),
        segs: (j['segs'] as List?)
                ?.map((e) => (e as List).map((n) => (n as num).toInt()).toList())
                .toList() ??
            const [],
      );

  static FocusSession demo({
    required String id,
    required String taskId,
    required String title,
    required String date,
    required int startHour,
    required int startMinute,
    required int minutes,
  }) {
    final d = DateTime.tryParse(date) ?? DateTime.now();
    final from = DateTime(d.year, d.month, d.day, startHour, startMinute);
    final to = from.add(Duration(minutes: minutes));
    return FocusSession(
      id: id,
      taskId: taskId,
      title: title,
      date: date,
      startAt: from.millisecondsSinceEpoch,
      endAt: to.millisecondsSinceEpoch,
      start: hm(from),
      end: hm(to),
      min: minutes,
      sec: minutes * 60,
      done: true,
      beat: to.millisecondsSinceEpoch,
      segs: [
        [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch]
      ],
    );
  }
}

/// 一个习惯：喝水 8 杯、冥想、阅读 30 分钟这种。
/// [done] 记录每天打了几次/多少：dateKey → 次数。
class Habit {
  Habit({
    required this.id,
    required this.title,
    this.emoji = '✅',
    this.target = 1,
    this.unit = '',
    this.repeat = 'daily',
    this.days = const [],
    this.tone = 'sage',
    this.createdAt = 0,
    Map<String, int>? done,
    this.archived = false,
  }) : done = done ?? {};

  String id;
  String title;
  String emoji;

  /// 每天的目标次数；1 = 做完就算打卡
  int target;

  /// 单位：杯、分钟、次…（空则不显示）
  String unit;

  /// daily / weekdays / weekly
  String repeat;

  /// weekly 用：周一=1 … 周日=7
  List<int> days;

  /// 配色：sage / apricot / blue
  String tone;

  /// 开始记录的时间（毫秒），用来算「第几天」
  int createdAt;

  /// 每天打卡次数：dateKey → 次数
  Map<String, int> done;

  bool archived;

  bool get isCount => target > 1;
  bool get isDoneTodayType => target <= 1;

  int countOn(String date) => done[date] ?? 0;

  bool get weekly => repeat == 'weekly';

  /// 某个日期是不是这个习惯的「应做日」
  bool matchesDate(DateTime d) {
    switch (repeat) {
      case 'weekdays':
        return d.weekday <= 5;
      case 'weekly':
        if (days.isEmpty) return true;
        return days.contains(d.weekday);
      default:
        return true;
    }
  }

  String get repeatLabel {
    switch (repeat) {
      case 'weekdays':
        return '工作日';
      case 'weekly':
        if (days.isEmpty) return '每周';
        return '每周${days.map((x) => weekCn[x % 7]).join('')}';
      default:
        return '每天';
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'emoji': emoji,
        'target': target,
        'unit': unit,
        'repeat': repeat,
        'days': days,
        'tone': tone,
        'createdAt': createdAt,
        'done': done,
        'archived': archived,
      };

  factory Habit.fromJson(Map<String, dynamic> j) => Habit(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        emoji: (j['emoji'] ?? '✅') as String,
        target: (j['target'] as num?)?.toInt() ?? 1,
        unit: (j['unit'] ?? '') as String,
        repeat: (j['repeat'] ?? 'daily') as String,
        days: ((j['days'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        tone: (j['tone'] ?? 'sage') as String,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
        done: ((j['done'] as Map?) ?? const {})
            .map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        archived: j['archived'] as bool? ?? false,
      );
}
