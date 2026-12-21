import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/tokens.dart';
import '../util/repeat.dart';
import '../util/time.dart';
import 'extras.dart';
import 'ledger.dart';
import 'models.dart';

/// 全部本地数据。存 SharedPreferences（一个 key 一坨 JSON），
/// 先用着，等数据多了再换 SQLite。
class Store extends ChangeNotifier {
  static const _key = 'jusuiman.db.v3';
  static const _prefsKey = 'jusuiman.prefs.v1';
  static const _profileSinceKey = 'jusuiman.profile.since.v1';

  late SharedPreferences _prefs;

  String today = dayKey(DateTime.now());
  List<Task> tasks = [];
  List<FocusSession> sessions = [];
  List<Habit> habits = [];
  List<Map<String, dynamic>> logs = [];
  List<GoalItem> goals = [];
  List<ImportantDay> importantDays = [];
  List<AiMemory> memories = [];
  List<SopItem> sops = [];
  List<DayTemplate> dayTemplates = [];
  LedgerBook ledger = LedgerBook.defaults();
  String? focusTaskId;
  int seq = 0;

  /// 默认专注时长（分钟）：新建任务时的初始时长、不选任务直接开始专注时用
  int defaultDur = 25;

  /// 外观：false = 暖白，true = 黑夜。单独用 ValueNotifier，
  /// 这样只有换外观时才重建整个 MaterialApp，平时改数据不牵连。
  final ValueNotifier<bool> themeMode = ValueNotifier<bool>(false);
  bool get dark => themeMode.value;
  String profileSince = dayKey(DateTime.now());

  /// 每次落盘后回调（提醒调度挂在这里）
  VoidCallback? onPersist;

  /// 正在跑的那段专注
  FocusSession? active;

  static Future<Store> boot() async {
    final s = Store();
    s._prefs = await SharedPreferences.getInstance();
    s.profileSince =
        s._prefs.getString(_profileSinceKey) ?? dayKey(DateTime.now());
    await s._prefs.setString(_profileSinceKey, s.profileSince);
    s._load();
    s._loadPrefs();
    s.closeStale();
    s.ensureRepeatTasks();
    return s;
  }

  void _loadPrefs() {
    final raw = _prefs.getString(_prefsKey);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final d = (j['defaultDur'] as num?)?.toInt();
      if (d != null) defaultDur = d.clamp(5, 90).toInt();
      themeMode.value = j['dark'] == true;
    } catch (_) {
      // 读坏了就用 25 / 暖白
    }
  }

  void _savePrefs() {
    _prefs.setString(
      _prefsKey,
      jsonEncode({'defaultDur': defaultDur, 'dark': dark}),
    );
  }

  void setDefaultDur(int mins) {
    final v = mins.clamp(5, 90).toInt();
    if (v == defaultDur) return;
    defaultDur = v;
    _savePrefs();
    notifyListeners();
  }

  /// 切外观：先换调色板与系统栏，再通知全树重绘。
  void setDark(bool value) {
    if (value == themeMode.value) return;
    themeMode.value = value;
    setYCPalette(value);
    applySystemChrome(value);
    _savePrefs();
    notifyListeners();
  }

  /* ---------------- 读写 ---------------- */
  void _load() {
    final raw = _prefs.getString(_key);
    if (raw == null) {
      _seed();
      _persist();
      return;
    }
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      today = (j['today'] as String?) ?? dayKey(DateTime.now());
      seq = (j['seq'] as num?)?.toInt() ?? 0;
      focusTaskId = j['focusTaskId'] as String?;
      tasks = ((j['tasks'] as List?) ?? const [])
          .map((e) => Task.fromJson(e as Map<String, dynamic>))
          .toList();
      sessions = ((j['sessions'] as List?) ?? const [])
          .map((e) => FocusSession.fromJson(e as Map<String, dynamic>))
          .toList();
      habits = ((j['habits'] as List?) ?? const [])
          .map((e) => Habit.fromJson(e as Map<String, dynamic>))
          .toList();
      logs = ((j['logs'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      goals = ((j['goals'] as List?) ?? const [])
          .map((e) => GoalItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      importantDays = ((j['importantDays'] as List?) ?? const [])
          .map(
            (e) => ImportantDay.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      memories = ((j['memories'] as List?) ?? const [])
          .map((e) => AiMemory.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      sops = j['sops'] is List
          ? (j['sops'] as List)
                .map(
                  (e) => SopItem.fromJson(Map<String, dynamic>.from(e as Map)),
                )
                .toList()
          : _defaultSops();
      dayTemplates = j['dayTemplates'] is List
          ? (j['dayTemplates'] as List)
                .map(
                  (e) =>
                      DayTemplate.fromJson(Map<String, dynamic>.from(e as Map)),
                )
                .toList()
          : _defaultDayTemplates();
      ledger = LedgerBook.fromJson(j['ledger'])..onChange = save;
      active = sessions
          .where((s) => s.endAt == null)
          .fold<FocusSession?>(
            null,
            (prev, s) =>
                prev == null ? s : (s.startAt > prev.startAt ? s : prev),
          );
    } catch (_) {
      _seed();
    }
  }

  void _persist() {
    final j = jsonEncode({
      'today': today,
      'seq': seq,
      'focusTaskId': focusTaskId,
      'tasks': tasks.map((t) => t.toJson()).toList(),
      'sessions': sessions.map((s) => s.toJson()).toList(),
      'habits': habits.map((h) => h.toJson()).toList(),
      'logs': logs,
      'goals': goals.map((g) => g.toJson()).toList(),
      'importantDays': importantDays.map((d) => d.toJson()).toList(),
      'memories': memories.map((m) => m.toJson()).toList(),
      'sops': sops.map((s) => s.toJson()).toList(),
      'dayTemplates': dayTemplates.map((t) => t.toJson()).toList(),
      'ledger': ledger.toJson(),
    });
    _prefs.setString(_key, j);
  }

  void save() {
    _persist();
    notifyListeners();
    onPersist?.call();
  }

  /* ---------------- 初始演示数据 ---------------- */
  void _seed() {
    today = dayKey(DateTime.now());
    seq = 6;
    focusTaskId = 't_03';
    tasks = [
      Task(
        id: 't_01',
        title: '整理房间',
        time: '09:00',
        dur: 20,
        tag: '生活',
        status: 'done',
        doneAt: '09:22',
        note: '轻轻松松搞定',
        review: '棒棒哒！',
        focusMin: 18,
      ),
      Task(
        id: 't_02',
        title: '英语听力 20 分钟',
        time: '11:00',
        dur: 20,
        tag: '学习',
        status: 'done',
        doneAt: '11:24',
        review: '非常不错',
        focusMin: 20,
      ),
      Task(
        id: 't_03',
        title: '写汇报开头一句',
        time: '14:10',
        dur: 25,
        tag: '工作',
        nag: true,
      ),
      Task(id: 't_04', title: '组会', time: '15:00', dur: 60, tag: '工作'),
      Task(id: 't_05', title: '整理项目文档', time: '18:00', dur: 40, tag: '工作'),
      Task(id: 't_06', title: '阅读《原则》', time: '20:00', dur: 30, tag: '学习'),
    ].map((t) => t..date = today).toList();
    sessions = [
      FocusSession.demo(
        id: 'f_01',
        taskId: 't_01',
        title: '整理房间',
        date: today,
        startHour: 9,
        startMinute: 4,
        minutes: 18,
      ),
      FocusSession.demo(
        id: 'f_02',
        taskId: 't_02',
        title: '英语听力 20 分钟',
        date: today,
        startHour: 11,
        startMinute: 4,
        minutes: 20,
      ),
    ];
    logs = [
      {
        'id': 'l_001',
        'task_id': 't_01',
        'action': 'done',
        'at': '09:22',
        'note': '轻轻松松搞定',
      },
      {
        'id': 'l_002',
        'task_id': 't_02',
        'action': 'done',
        'at': '11:24',
        'note': '',
      },
    ];
    habits = [
      Habit(
        id: 'h_01',
        title: '喝水',
        emoji: '💧',
        target: 8,
        unit: '杯',
        tone: 'blue',
        createdAt: DateTime.now().millisecondsSinceEpoch,
        done: {
          _back(1): 8,
          _back(2): 6,
          _back(3): 8,
          dayKey(DateTime.now()): 3,
        },
      ),
      Habit(
        id: 'h_02',
        title: '冥想 10 分钟',
        emoji: '🍃',
        target: 1,
        tone: 'sage',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
      Habit(
        id: 'h_03',
        title: '阅读 30 分钟',
        emoji: '📖',
        target: 1,
        unit: '分钟',
        tone: 'apricot',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    ];
    goals = [
      GoalItem(
        id: 'g_01',
        title: '《原则》共读',
        kind: 'structured',
        target: 28,
        progress: 12,
        unit: '节',
        note: '每天读一节，周末补进度',
        createdAt: today,
      ),
      GoalItem(
        id: 'g_02',
        title: '毕业论文',
        kind: 'free',
        note: '先写最丑的一句',
        createdAt: today,
        logs: [
          {
            'id': 'gl_01',
            'date': today,
            'content': '写完 3.2 的文献综述，还剩两段没补。翻到一篇很贴的，明天加进去。',
            'delta': 0,
          },
        ],
      ),
    ];
    importantDays = [
      ImportantDay(
        id: 'd_01',
        title: '外婆生日',
        date: dayKeyOffset(12),
        kind: 'birthday',
        repeat: 'yearly',
        remindDays: 3,
        note: '提前准备好礼物',
      ),
      ImportantDay(
        id: 'd_02',
        title: '妈妈生日',
        date: dayKeyOffset(45),
        kind: 'birthday',
        repeat: 'yearly',
        remindDays: 3,
      ),
      ImportantDay(
        id: 'd_03',
        title: '在一起纪念日',
        date: dayKeyOffset(80),
        kind: 'anniversary',
        repeat: 'yearly',
        remindDays: 3,
      ),
    ];
    memories = [
      AiMemory(
        id: 'm_01',
        content: '称呼你「小隅」。不用「宝子」「亲爱的」。',
        category: 'pref',
        createdAt: today,
        source: 'demo',
      ),
      AiMemory(
        id: 'm_02',
        content: '不喜欢被连续催。超过 3 次会烦，改成一次一句、给一个具体动作更有效。',
        category: 'pref',
        createdAt: today,
        source: 'demo',
      ),
      AiMemory(
        id: 'm_03',
        content: '整理类的事放在晚上更容易做；写东西要放在上午。',
        category: 'rule',
        createdAt: today,
        source: 'demo',
      ),
    ];
    sops = _defaultSops();
    dayTemplates = _defaultDayTemplates();
    ledger = LedgerBook.demo()..onChange = save;
  }

  static List<SopItem> _defaultSops() {
    final today = dayKey(DateTime.now());
    return [
      SopItem(
        id: 'sop_01',
        title: '周一开工',
        steps: const [
          '打开邮箱，只看标题',
          '写下本周三件事，多的划掉',
          '清空收件箱里 5 分钟能回完的',
          '把三件事排进日程',
          '关掉通知，回到第一件',
        ],
        usedCount: 12,
        lastUsedAt: today,
        createdAt: today,
      ),
      SopItem(
        id: 'sop_02',
        title: '周日收尾',
        steps: const [
          '看这周做完的和没做的',
          '没做的：留下 / 改期 / 放下',
          '写一句这周学到什么',
          '只给下周定一个重点',
        ],
        usedCount: 9,
        lastUsedAt: today,
        createdAt: today,
      ),
      SopItem(
        id: 'sop_03',
        title: '出差打包',
        steps: const [
          '证件、充电器、耳机',
          '电脑 + 转接头',
          '两天药量',
          '换洗两套 + 外套',
          '洗漱包',
          '会议材料打印一份',
          '家里垃圾倒掉、插头拔掉',
          '看一眼车牌号',
        ],
        usedCount: 4,
        lastUsedAt: today,
        createdAt: today,
      ),
      SopItem(
        id: 'sop_04',
        title: '大扫除',
        steps: const [
          '先把地面清空',
          '从上到下擦一遍灰',
          '换床单',
          '桌子只留三样东西',
          '扫地 + 拖地',
          '垃圾下楼',
        ],
        usedCount: 3,
        lastUsedAt: today,
        createdAt: today,
      ),
    ];
  }

  /// 公开的默认模板副本（清空后恢复用）
  static List<DayTemplate> defaultDayTemplates() => _defaultDayTemplates();

  static List<DayTemplate> _defaultDayTemplates() => [
    DayTemplate(
      id: 'tpl_workday',
      name: '工作日',
      items: [
        TemplateItem(title: '喝水', time: '07:30'),
        TemplateItem(title: '10 分钟拉伸', time: '07:45'),
        TemplateItem(title: '看今天三件事', time: '08:10'),
        TemplateItem(title: '第一件事 90 分钟', time: '09:00'),
        TemplateItem(title: '午休 20 分钟', time: '13:00'),
        TemplateItem(title: '下午只推进一件', time: '14:00'),
        TemplateItem(title: '一句话复盘', time: '21:30'),
        TemplateItem(title: '22:30 放下手机', time: '22:30'),
      ],
    ),
    DayTemplate(
      id: 'tpl_weekend',
      name: '周末',
      items: [
        TemplateItem(title: '慢慢吃早饭', time: '09:00'),
        TemplateItem(title: '洗床单', time: '10:00'),
        TemplateItem(title: '采购一周菜', time: '11:00'),
        TemplateItem(title: '散步 30 分钟', time: '15:00'),
        TemplateItem(title: '整理房间 20 分钟', time: '16:00'),
        TemplateItem(title: '给家里打个电话', time: '17:00'),
        TemplateItem(title: '准备明天衣服', time: '21:00'),
        TemplateItem(title: '22:30 放下手机', time: '22:30'),
      ],
    ),
  ];

  /// 演示数据：往前第 n 天的 dayKey
  String _back(int n) => dayKey(DateTime.now().subtract(Duration(days: n)));

  /* ---------------- 查询 ---------------- */
  Task? byId(String? id) {
    if (id == null) return null;
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  List<Task> get openTasks {
    final list = tasks
        .where(
          (t) =>
              !t.isRepeatDef &&
              t.isOpen &&
              (t.date.isEmpty || t.date.compareTo(today) <= 0),
        )
        .toList();
    list.sort(
      (a, b) => (a.time.isEmpty ? '99:99' : a.time).compareTo(
        b.time.isEmpty ? '99:99' : b.time,
      ),
    );
    return list;
  }

  List<Task> get doneTasks =>
      tasks.where((t) => t.done && !t.isRepeatDef).toList();

  /// 全部会出现在列表里的任务（重复定义本身、已经放下的不算）
  List<Task> get visibleTasks =>
      tasks.where((t) => !t.isRepeatDef && !t.dropped).toList();

  /// 今天及以前（完成环的分母）
  List<Task> get scopeTasks => tasks
      .where(
        (t) =>
            !t.isRepeatDef &&
            !t.dropped &&
            (t.date.isEmpty || t.date.compareTo(today) <= 0),
      )
      .toList();

  List<Task> tasksOn(String date) {
    final list = tasks
        .where(
          (t) =>
              !t.isRepeatDef &&
              !t.dropped &&
              t.time.isNotEmpty &&
              t.date == date,
        )
        .toList();
    list.sort((a, b) => a.time.compareTo(b.time));
    return list;
  }

  List<FocusSession> sessionsOn(String date) {
    final list = sessions.where((s) => s.date == date).toList();
    list.sort((a, b) => a.startAt.compareTo(b.startAt));
    return list;
  }

  List<FocusSession> get runningSessions =>
      sessions.where((s) => s.endAt == null).toList();

  int minutesOn(String date) => sessionsOn(date).fold(0, (a, s) => a + s.min);

  int get focusMinutes =>
      sessions.fold<int>(0, (total, session) => total + session.min);

  int get daysTogether {
    final start = DateTime.tryParse(profileSince);
    if (start == null) return 1;
    final todayDate = DateTime.now();
    return DateTime(
          todayDate.year,
          todayDate.month,
          todayDate.day,
        ).difference(DateTime(start.year, start.month, start.day)).inDays +
        1;
  }

  int get activeStreak {
    final activeDays = <String>{
      ...doneTasks.map((task) => task.date).where((date) => date.isNotEmpty),
      ...sessions
          .where((session) => session.min > 0)
          .map((session) => session.date),
    };
    var cursor = DateTime.now();
    String key(DateTime date) =>
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    if (!activeDays.contains(key(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var count = 0;
    while (activeDays.contains(key(cursor))) {
      count++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }

  List<Map<String, dynamic>> get lifeRecords => logs
      .where(
        (entry) =>
            entry['kind'] == 'diary' ||
            entry['kind'] == 'memo' ||
            entry['kind'] == 'review',
      )
      .toList()
      .reversed
      .toList();

  Map<String, dynamic>? addLifeRecord({
    required String kind,
    required String content,
    String mood = '',
    String reply = '',
    String date = '',
  }) {
    final text = content.trim();
    if (text.isEmpty ||
        (kind != 'diary' && kind != 'memo' && kind != 'review')) {
      return null;
    }
    seq++;
    final now = DateTime.now();
    final picked = date.trim();
    final recordDate = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(picked)
        ? picked
        : dayKey(now);
    final record = <String, dynamic>{
      'id': 'life_${now.millisecondsSinceEpoch}_$seq',
      'kind': kind,
      'content': text,
      'date': recordDate,
      'createdAt': now.toIso8601String(),
      if (kind == 'diary' && mood.trim().isNotEmpty) 'mood': mood.trim(),
      if (kind == 'memo' && reply.trim().isNotEmpty) 'reply': reply.trim(),
    };
    logs.add(record);
    save();
    return record;
  }

  void updateLifeRecord(
    String id,
    String content, {
    String? mood,
    String? date,
  }) {
    final text = content.trim();
    if (text.isEmpty) return;
    final record = logs.where((entry) => entry['id'] == id).firstOrNull;
    if (record == null) return;
    record['content'] = text;
    if (record['kind'] == 'diary' && mood != null) {
      final m = mood.trim();
      if (m.isEmpty) {
        record.remove('mood');
      } else {
        record['mood'] = m;
      }
    }
    if (date != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date.trim())) {
      record['date'] = date.trim();
    }
    record['updatedAt'] = DateTime.now().toIso8601String();
    save();
  }

  /// 碎碎念发出去后，橘岁满过一小会儿回一句；记录被删了就不写
  void setLifeRecordReply(String id, String reply) {
    final text = reply.trim();
    if (text.isEmpty) return;
    final record = logs.where((entry) => entry['id'] == id).firstOrNull;
    if (record == null || record['kind'] != 'memo') return;
    record['reply'] = text;
    save();
  }

  void deleteLifeRecord(String id) {
    logs.removeWhere((entry) => entry['id'] == id);
    save();
  }

  List<Task> get carriedTasks {
    final list = tasks
        .where(
          (t) =>
              !t.isRepeatDef &&
              t.isOpen &&
              t.date.isNotEmpty &&
              t.date.compareTo(today) < 0,
        )
        .toList();
    list.sort((a, b) => a.date.compareTo(b.date));
    return list;
  }

  /// 已经标记「不做了」的任务（只留个底，不再出现在待办和统计里）
  List<Task> get droppedTasks =>
      tasks.where((t) => t.dropped && !t.isRepeatDef).toList();

  /* ---------------- 跨天 ---------------- */
  bool ensureToday() {
    final now = dayKey(DateTime.now());
    if (now == today) return false;
    today = now;
    closeStale();
    ensureRepeatTasks();
    save();
    return true;
  }

  /* ---------------- 重复任务 ---------------- */

  /// 某个重复定义在 [day] 这天要不要做
  bool _matchesRepeat(Task def, DateTime day) => repeatMatches(def, day);

  /// 把每个重复定义里「今天及以前还缺的实例」补出来。
  /// 只补最近 120 天，避免老任务一次生成太多。
  void ensureRepeatTasks() {
    final defs = tasks.where((t) => t.isRepeatDef).toList();
    if (defs.isEmpty) return;
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final floor = todayDate.subtract(const Duration(days: 120));
    var changed = false;
    for (final def in defs) {
      final start = DateTime.tryParse(def.date);
      if (start == null) continue;
      var cursor = DateTime(start.year, start.month, start.day);
      if (cursor.isBefore(floor)) cursor = floor;
      var guard = 0;
      while (!cursor.isAfter(todayDate) && guard < 200) {
        guard++;
        if (_matchesRepeat(def, cursor)) {
          final key = dayKey(cursor);
          final existing = tasks
              .where((t) => t.seriesId == def.id && t.date == key)
              .toList();
          if (existing.isEmpty) {
            seq++;
            tasks.add(
              Task(
                id: 't_${pad2(seq)}',
                title: def.title,
                date: key,
                time: def.time,
                dur: def.dur,
                tag: def.tag,
                source: 'repeat',
                seriesId: def.id,
                steps: List<String>.from(def.steps),
                stepDone: List<bool>.filled(def.steps.length, false),
                remind: def.remind,
                remindLead: def.remindLead,
                nag: def.nag,
                nagEvery: def.nagEvery,
                repeat: def.repeat,
                repeatDays: List<int>.from(def.repeatDays),
                repeatEvery: def.repeatEvery,
                repeatUntil: def.repeatUntil,
                weeklySummary: def.weeklySummary,
              ),
            );
            changed = true;
          } else {
            // 旧版本生成的实例没有带上重复规则，顺手补齐（列表里的小标签要用）
            for (final inst in existing) {
              if (inst.repeat == 'none') {
                inst.repeat = def.repeat;
                inst.repeatDays = List<int>.from(def.repeatDays);
                inst.repeatEvery = def.repeatEvery;
                inst.repeatUntil = def.repeatUntil;
                inst.weeklySummary = def.weeklySummary;
                changed = true;
              }
            }
          }
        }
        cursor = cursor.add(const Duration(days: 1));
      }
    }
    if (changed) _persist();
  }

  /// 找某个实例对应的重复定义
  Task? repeatDefOf(Task task) {
    if (task.seriesId.isEmpty) return null;
    for (final t in tasks) {
      if (t.id == task.seriesId) return t;
    }
    return null;
  }

  /// 打开了「周日汇总」的重复任务定义
  List<Task> get weeklySummaryDefs =>
      tasks.where((t) => t.isRepeatDef && t.weeklySummary).toList();

  /// 某个重复任务这一周（周一到周日）完成了几次
  int weeklyDoneCount(Task def) {
    final start = startOfWeek(DateTime.now());
    final from = dayKey(start);
    final to = dayKey(DateTime(start.year, start.month, start.day + 6));
    var count = 0;
    for (final t in tasks) {
      if (t.seriesId != def.id || !t.done) continue;
      if (t.date.compareTo(from) < 0 || t.date.compareTo(to) > 0) continue;
      count++;
    }
    return count;
  }

  /// 重复定义下一次出现的日期（今天或将来），找不到返回 null
  DateTime? nextRepeatDate(Task def) {
    final start = DateTime.tryParse(def.date);
    if (start == null) return null;
    final now = DateTime.now();
    var cursor = DateTime(now.year, now.month, now.day);
    for (var i = 0; i < 400; i++) {
      if (_matchesRepeat(def, cursor)) return cursor;
      cursor = cursor.add(const Duration(days: 1));
    }
    return null;
  }

  /// 删掉一个重复定义，连同它今天及以后的实例
  void deleteRepeatSeries(Task def) {
    tasks.removeWhere(
      (t) => t.seriesId == def.id && t.date.compareTo(today) >= 0,
    );
    deleteTask(def);
  }

  /* ---------------- 习惯 ---------------- */

  List<Habit> get habitsForToday {
    final now = DateTime.now();
    return habits.where((h) => !h.archived && h.matchesDate(now)).toList();
  }

  /// 连续打卡到今天的第几天（今天没打就看昨天往前）
  int habitStreak(Habit h) {
    var cursor = DateTime.now();
    if (h.countOn(dayKey(cursor)) <= 0) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var count = 0;
    var guard = 0;
    while (guard < 730) {
      guard++;
      final d = cursor;
      if (!h.matchesDate(d)) {
        // 不该做的日子直接跳过，不算断
        cursor = cursor.subtract(const Duration(days: 1));
        continue;
      }
      if (h.countOn(dayKey(d)) > 0) {
        count++;
        cursor = cursor.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }
    return count;
  }

  /// 历史最长连续天数
  int habitLongest(Habit h) {
    final keys = h.done.keys.where((k) => h.countOn(k) > 0).toList()..sort();
    if (keys.isEmpty) return 0;
    var best = 0;
    var run = 0;
    DateTime? prev;
    for (final k in keys) {
      final d = DateTime.tryParse(k);
      if (d == null) continue;
      if (prev != null) {
        final gap = d.difference(prev).inDays;
        // 中间只有「不该做的日子」就不算断
        var broken = false;
        if (gap > 1) {
          for (var i = 1; i < gap; i++) {
            if (h.matchesDate(prev.add(Duration(days: i)))) {
              broken = true;
              break;
            }
          }
        }
        run = broken ? 1 : run + 1;
      } else {
        run = 1;
      }
      prev = d;
      if (run > best) best = run;
    }
    return best;
  }

  /// 打卡 +1 / -1：delta 为 ±1，到目标就停
  void checkIn(Habit h, {int delta = 1, String? date}) {
    final key = date ?? today;
    final cur = h.countOn(key);
    final next = (cur + delta).clamp(0, h.target).toInt();
    if (next == cur) return;
    if (next <= 0) {
      h.done.remove(key);
    } else {
      h.done[key] = next;
    }
    save();
  }

  void setHabitCount(Habit h, int value, {String? date}) {
    final key = date ?? today;
    final next = value.clamp(0, h.target).toInt();
    if (next <= 0) {
      h.done.remove(key);
    } else {
      h.done[key] = next;
    }
    save();
  }

  Habit addHabit({
    required String title,
    String emoji = '✅',
    int target = 1,
    String unit = '',
    String repeat = 'daily',
    List<int> days = const [],
    String tone = 'sage',
  }) {
    seq++;
    final now = DateTime.now().millisecondsSinceEpoch;
    final h = Habit(
      id: 'h_${now}_$seq',
      title: title,
      emoji: emoji,
      target: target.clamp(1, 99).toInt(),
      unit: unit,
      repeat: repeat,
      days: days,
      tone: tone,
      createdAt: now,
    );
    habits.add(h);
    save();
    return h;
  }

  void updateHabit(
    Habit h, {
    String? title,
    String? emoji,
    int? target,
    String? unit,
    String? repeat,
    List<int>? days,
    String? tone,
  }) {
    if (title != null && title.trim().isNotEmpty) h.title = title.trim();
    if (emoji != null) h.emoji = emoji;
    if (target != null) h.target = target.clamp(1, 99).toInt();
    if (unit != null) h.unit = unit;
    if (repeat != null) h.repeat = repeat;
    if (days != null) h.days = days;
    if (tone != null) h.tone = tone;
    // 目标调小时，已有的次数别超过目标
    for (final k in h.done.keys.toList()) {
      if (h.done[k]! > h.target) h.done[k] = h.target;
    }
    save();
  }

  void deleteHabit(Habit h) {
    habits.removeWhere((x) => x.id == h.id);
    save();
  }

  /* ---------------- 目标 ---------------- */

  GoalItem addGoal({
    required String title,
    String kind = 'free',
    int target = 0,
    String unit = '节',
    String note = '',
    String deadline = '',
  }) {
    seq++;
    final g = GoalItem(
      id: 'goal_${DateTime.now().millisecondsSinceEpoch}_$seq',
      title: title.trim(),
      kind: kind == 'structured' ? 'structured' : 'free',
      target: target < 0 ? 0 : target,
      unit: unit.trim().isEmpty ? '节' : unit.trim(),
      note: note.trim(),
      deadline: deadline.trim(),
      createdAt: today,
    );
    goals.add(g);
    save();
    return g;
  }

  void updateGoal(
    GoalItem g, {
    String? title,
    String? kind,
    int? target,
    int? progress,
    String? unit,
    String? note,
    String? deadline,
  }) {
    if (title != null && title.trim().isNotEmpty) g.title = title.trim();
    if (kind != null) g.kind = kind == 'structured' ? 'structured' : 'free';
    if (target != null) g.target = target < 0 ? 0 : target;
    if (progress != null) {
      final max = g.target > 0 ? g.target : null;
      g.progress = progress < 0
          ? 0
          : (max != null && progress > max ? max : progress);
    }
    if (unit != null && unit.trim().isNotEmpty) g.unit = unit.trim();
    if (note != null) g.note = note.trim();
    if (deadline != null) g.deadline = deadline.trim();
    if (g.target > 0 && g.progress > g.target) g.progress = g.target;
    save();
  }

  void addGoalLog(GoalItem g, String content, {int delta = 0}) {
    final text = content.trim();
    if (text.isEmpty && delta == 0) return;
    seq++;
    final now = DateTime.now();
    g.logs.add({
      'id': 'gl_${now.millisecondsSinceEpoch}_$seq',
      'date': dayKey(now),
      'content': text,
      'delta': delta,
    });
    if (delta != 0) {
      final next = g.progress + delta;
      final max = g.target > 0 ? g.target : null;
      g.progress = next < 0 ? 0 : (max != null && next > max ? max : next);
    }
    save();
  }

  void deleteGoalLog(GoalItem g, String logId) {
    g.logs.removeWhere((log) => log['id'] == logId);
    save();
  }

  void deleteGoal(GoalItem g) {
    goals.removeWhere((item) => item.id == g.id);
    save();
  }

  /* ---------------- 重要的日子 ---------------- */

  ImportantDay addImportantDay({
    required String title,
    required String date,
    String kind = 'birthday',
    String calendar = 'solar',
    String repeat = 'yearly',
    int remindDays = 3,
    String note = '',
  }) {
    seq++;
    final d = ImportantDay(
      id: 'day_${DateTime.now().millisecondsSinceEpoch}_$seq',
      title: title.trim(),
      date: date,
      kind: kind,
      calendar: calendar,
      repeat: repeat,
      remindDays: remindDays.clamp(0, 30),
      note: note.trim(),
    );
    importantDays.add(d);
    save();
    return d;
  }

  void updateImportantDay(
    ImportantDay d, {
    String? title,
    String? date,
    String? kind,
    String? calendar,
    String? repeat,
    int? remindDays,
    String? note,
  }) {
    if (title != null && title.trim().isNotEmpty) d.title = title.trim();
    if (date != null && date.trim().isNotEmpty) d.date = date.trim();
    if (kind != null) d.kind = kind;
    if (calendar != null) d.calendar = ImportantDay.normalizeCalendar(calendar);
    if (repeat != null) d.repeat = ImportantDay.normalizeRepeat(repeat);
    if (remindDays != null) d.remindDays = remindDays.clamp(0, 30);
    if (note != null) d.note = note.trim();
    save();
  }

  void deleteImportantDay(ImportantDay d) {
    importantDays.removeWhere((item) => item.id == d.id);
    save();
  }

  /// 接下来的重要日子（含今天），按距离今天的天数排序；一次性的过去日子不算。
  List<({ImportantDay day, DateTime next, int days})> upcomingImportantDays({
    int withinDays = 9999,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final list = <({ImportantDay day, DateTime next, int days})>[];
    for (final d in importantDays) {
      final next = d.nextOccurrence(now);
      if (next == null) continue;
      final days = next.difference(today).inDays;
      if (days < 0 || days > withinDays) continue;
      list.add((day: d, next: next, days: days));
    }
    list.sort((a, b) {
      final c = a.days.compareTo(b.days);
      return c != 0 ? c : a.day.title.compareTo(b.day.title);
    });
    return list;
  }

  /* ---------------- 橘岁满的长期记忆 ---------------- */

  AiMemory? addMemory(
    String content, {
    String category = 'pref',
    String source = 'manual',
    bool pinned = true,
    bool auto = false,
  }) {
    final text = content.trim();
    if (text.isEmpty) return null;
    final clean = text.length > 200 ? text.substring(0, 200) : text;
    seq++;
    final now = DateTime.now();
    final m = AiMemory(
      id: 'mem_${now.millisecondsSinceEpoch}_$seq',
      content: clean,
      category: category == 'rule' || category == 'sum' ? category : 'pref',
      createdAt: auto
          ? '${dayKey(now)} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}'
          : dayKey(now),
      source: source,
      pinned: pinned,
      auto: auto,
    );
    memories.add(m);
    // 自动压缩的摘要：没置顶的最多留 24 条，最旧的先被挤掉。
    if (auto && !pinned) {
      final autoUnpinned = memories
          .where((item) => item.auto && !item.pinned)
          .toList();
      if (autoUnpinned.length > 24) {
        final remove = autoUnpinned.take(autoUnpinned.length - 24).toSet();
        memories.removeWhere(remove.contains);
      }
    }
    save();
    return m;
  }

  void updateMemory(
    AiMemory m, {
    String? content,
    String? category,
    bool? pinned,
  }) {
    if (content != null && content.trim().isNotEmpty) {
      final text = content.trim();
      m.content = text.length > 200 ? text.substring(0, 200) : text;
      m.auto = false;
      if (m.source == 'auto') m.source = 'manual';
    }
    if (category != null) {
      m.category = category == 'rule' || category == 'sum' ? category : 'pref';
    }
    if (pinned != null) m.pinned = pinned;
    save();
  }

  void deleteMemory(AiMemory m) {
    memories.removeWhere((item) => item.id == m.id);
    save();
  }

  /* ---------------- 流程（SOP） ---------------- */

  List<String> _cleanSteps(List<String> steps) =>
      steps.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  SopItem addSop({required String title, required List<String> steps}) {
    seq++;
    final s = SopItem(
      id: 'sop_${DateTime.now().millisecondsSinceEpoch}_$seq',
      title: title.trim(),
      steps: _cleanSteps(steps),
      createdAt: today,
    );
    sops.add(s);
    save();
    return s;
  }

  void updateSop(SopItem s, {String? title, List<String>? steps}) {
    if (title != null && title.trim().isNotEmpty) s.title = title.trim();
    if (steps != null) s.steps = _cleanSteps(steps);
    save();
  }

  void markSopUsed(SopItem s) {
    s.usedCount++;
    s.lastUsedAt = today;
    save();
  }

  void deleteSop(SopItem s) {
    sops.removeWhere((item) => item.id == s.id);
    save();
  }

  /* ---------------- 每日模板 ---------------- */

  void addTemplateItem(
    DayTemplate template, {
    required String title,
    String time = '',
  }) {
    final text = title.trim();
    if (text.isEmpty) return;
    template.items.add(TemplateItem(title: text, time: time.trim()));
    save();
  }

  void updateTemplateItem(TemplateItem item, {String? title, String? time}) {
    if (title != null && title.trim().isNotEmpty) item.title = title.trim();
    if (time != null) item.time = time.trim();
    save();
  }

  void removeTemplateItem(DayTemplate template, TemplateItem item) {
    template.items.removeWhere((e) => identical(e, item));
    save();
  }

  /// 把模板复制成今天的任务；模板本身不变，套用后照样可以单独改。
  int applyDayTemplate(DayTemplate template) {
    var added = 0;
    for (final item in template.items) {
      final title = item.title.trim();
      if (title.isEmpty) continue;
      final tag = RegExp(r'(复盘|三件|第一件|推进|看今天|材料|论文|学习)').hasMatch(title)
          ? '工作'
          : '生活';
      addTask(
        title: title,
        time: item.time.trim().isEmpty ? null : item.time.trim(),
        date: today,
        tag: tag,
      );
      added++;
    }
    return added;
  }

  /* ---------------- 回到演示数据 ---------------- */
  void resetDemo() {
    final savedLifeRecords = lifeRecords;
    tasks = [];
    sessions = [];
    logs = [];
    focusTaskId = null;
    active = null;
    _seed();
    logs.addAll(savedLifeRecords);
    save();
  }

  /* ---------------- 备份 / 恢复 / 清空 ---------------- */

  /// 整份数据导出成一段文字（备份用）
  String exportBackup() {
    return jsonEncode({
      'app': 'jusuiman',
      'kind': 'backup',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'data': {
        'today': today,
        'seq': seq,
        'focusTaskId': focusTaskId,
        'tasks': tasks.map((t) => t.toJson()).toList(),
        'sessions': sessions.map((s) => s.toJson()).toList(),
        'habits': habits.map((h) => h.toJson()).toList(),
        'logs': logs,
        'goals': goals.map((g) => g.toJson()).toList(),
        'importantDays': importantDays.map((d) => d.toJson()).toList(),
        'memories': memories.map((m) => m.toJson()).toList(),
        'sops': sops.map((s) => s.toJson()).toList(),
        'dayTemplates': dayTemplates.map((t) => t.toJson()).toList(),
        'ledger': ledger.toJson(),
      },
    });
  }

  /// 从备份文字恢复：会用备份整份换掉现在的数据。不认识的格式返回 false，不动现有数据。
  bool importBackup(String raw) {
    try {
      final j = jsonDecode(raw.trim());
      if (j is! Map) return false;
      final map = Map<String, dynamic>.from(j);
      final data = map['data'] is Map
          ? Map<String, dynamic>.from(map['data'] as Map)
          : map;
      final tList = data['tasks'];
      final sList = data['sessions'];
      if (tList is! List || sList is! List) return false;
      final newTasks = tList
          .map((e) => Task.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final newSessions = sList
          .map(
            (e) => FocusSession.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      final newLogs = ((data['logs'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      tasks = newTasks;
      sessions = newSessions;
      habits = ((data['habits'] as List?) ?? const [])
          .map((e) => Habit.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      logs = newLogs;
      if (data['goals'] is List) {
        goals = (data['goals'] as List)
            .map((e) => GoalItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      if (data['importantDays'] is List) {
        importantDays = (data['importantDays'] as List)
            .map(
              (e) => ImportantDay.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
      }
      if (data['memories'] is List) {
        memories = (data['memories'] as List)
            .map((e) => AiMemory.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      if (data['sops'] is List) {
        sops = (data['sops'] as List)
            .map((e) => SopItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      if (data['dayTemplates'] is List) {
        dayTemplates = (data['dayTemplates'] as List)
            .map(
              (e) => DayTemplate.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
      }
      if (data['ledger'] is Map) {
        ledger = LedgerBook.fromJson(data['ledger'])..onChange = save;
      }
      seq = (data['seq'] as num?)?.toInt() ?? newTasks.length;
      focusTaskId = data['focusTaskId'] as String?;
      today = (data['today'] as String?) ?? dayKey(DateTime.now());
      active = sessions
          .where((s) => s.endAt == null)
          .fold<FocusSession?>(
            null,
            (prev, s) =>
                prev == null ? s : (s.startAt > prev.startAt ? s : prev),
          );
      closeStale();
      save();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 清空全部记录（任务、专注、日志）。设置和 AI 配置不动。
  void clearAll() {
    tasks = [];
    sessions = [];
    habits = [];
    logs = [];
    goals = [];
    importantDays = [];
    memories = [];
    sops = _defaultSops();
    dayTemplates = _defaultDayTemplates();
    ledger = LedgerBook.defaults()..onChange = save;
    focusTaskId = null;
    active = null;
    seq = 0;
    today = dayKey(DateTime.now());
    save();
  }

  /* ---------------- 任务 ---------------- */
  static List<String> _normalizeTaskSteps(List<String> steps) {
    final out = <String>[];
    for (final raw in steps) {
      final s = raw.trim();
      if (s.isEmpty) continue;
      out.add(s.length > 60 ? s.substring(0, 60) : s);
      if (out.length >= 12) break;
    }
    return out;
  }

  Task addTask({
    required String title,
    String? time,
    int dur = 25,
    String tag = '工作',
    bool remind = true,
    bool nag = false,
    int nagEvery = 5,
    int remindLead = 0,
    String? date,
    String repeat = 'none',
    List<int> repeatDays = const [],
    int repeatEvery = 2,
    String repeatUntil = '',
    bool weeklySummary = false,
    List<String> steps = const [],
  }) {
    seq++;
    final isRepeat = repeat != 'none';
    final cleanSteps = _normalizeTaskSteps(steps);
    final t = Task(
      id: 't_${pad2(seq)}',
      title: title,
      date: date ?? today,
      time: time == null ? '' : normTime(time),
      dur: dur,
      tag: tag,
      remind: remind,
      nag: nag,
      nagEvery: nagEvery,
      remindLead: remindLead,
      repeat: repeat,
      repeatDays: repeatDays,
      repeatEvery: repeatEvery,
      repeatUntil: isRepeat ? repeatUntil : '',
      weeklySummary: isRepeat && weeklySummary,
      steps: cleanSteps,
      stepDone: List<bool>.filled(cleanSteps.length, false),
    );
    tasks.add(t);
    if (isRepeat) ensureRepeatTasks();
    save();
    return t;
  }

  Task? findTaskByText(String text, {bool openOnly = false}) {
    final needle = text.trim().toLowerCase();
    if (needle.isEmpty) return null;
    final candidates = tasks
        .where((task) => !task.dropped && (!openOnly || !task.done))
        .toList();
    for (final task in candidates) {
      if (task.title.toLowerCase() == needle) return task;
    }
    for (final task in candidates) {
      if (needle.contains(task.title.toLowerCase()) ||
          task.title.toLowerCase().contains(needle)) {
        return task;
      }
    }
    return null;
  }

  void updateTask(
    Task task, {
    String? title,
    String? date,
    String? time,
    int? dur,
    String? tag,
    bool? remind,
    bool? nag,
    int? nagEvery,
    String? note,
    String? review,
    String? repeat,
    List<int>? repeatDays,
    int? repeatEvery,
    String? repeatUntil,
    bool? weeklySummary,
    List<String>? steps,
  }) {
    if (title != null && title.trim().isNotEmpty) task.title = title.trim();
    if (date != null) task.date = date;
    if (time != null) task.time = time.isEmpty ? '' : normTime(time);
    if (dur != null) task.dur = dur.clamp(5, 180).toInt();
    if (tag != null && tag.trim().isNotEmpty) task.tag = tag.trim();
    if (remind != null) task.remind = remind;
    if (nag != null) {
      if (!nag) {
        task.nagCount = 0;
        task.lastNagAt = null;
      }
      task.nag = nag;
    }
    if (nagEvery != null) task.nagEvery = nagEvery.clamp(5, 60).toInt();
    if (note != null) task.note = note;
    if (review != null) task.review = review;
    if (steps != null) {
      final oldSteps = List<String>.from(task.steps);
      final oldDone = List<bool>.generate(
        oldSteps.length,
        (i) => task.stepChecked(i),
      );
      final clean = _normalizeTaskSteps(steps);
      task.steps = clean;
      task.stepDone = List<bool>.generate(clean.length, (i) {
        if (i < oldSteps.length && oldSteps[i] == clean[i]) {
          return i < oldDone.length && oldDone[i];
        }
        return false;
      });
    }
    if (repeat != null) {
      task.repeat = repeat;
      if (repeatDays != null) task.repeatDays = repeatDays;
      if (repeatEvery != null) task.repeatEvery = repeatEvery.clamp(1, 60);
      if (repeatUntil != null) task.repeatUntil = repeatUntil;
      if (weeklySummary != null) task.weeklySummary = weeklySummary;
      if (repeat == 'none') {
        // 取消重复：今天及以后生成的实例一起收掉，定义变回普通任务
        task.repeatUntil = '';
        task.weeklySummary = false;
        tasks.removeWhere(
          (x) => x.seriesId == task.id && x.date.compareTo(today) >= 0,
        );
        if (task.date.compareTo(today) < 0) task.date = today;
      }
    }
    // 改的是「重复定义」，顺手把今天及以后没完成的实例同步过去
    if (task.isRepeatDef) {
      for (final inst in tasks.where(
        (x) => x.seriesId == task.id && !x.done && x.date.compareTo(today) >= 0,
      )) {
        inst.title = task.title;
        inst.time = task.time;
        inst.dur = task.dur;
        inst.tag = task.tag;
        inst.remind = task.remind;
        inst.nag = task.nag;
        inst.nagEvery = task.nagEvery;
        inst.remindLead = task.remindLead;
        inst.repeat = task.repeat;
        inst.repeatDays = List<int>.from(task.repeatDays);
        inst.repeatEvery = task.repeatEvery;
        inst.repeatUntil = task.repeatUntil;
        inst.weeklySummary = task.weeklySummary;
        if (steps != null) {
          inst.steps = List<String>.from(task.steps);
          inst.stepDone = List<bool>.filled(task.steps.length, false);
        }
      }
      ensureRepeatTasks();
    }
    save();
  }

  void toggleStep(Task task, int index) {
    if (index < 0 || index >= task.steps.length) return;
    final next = List<bool>.generate(
      task.steps.length,
      (i) => task.stepChecked(i),
    );
    next[index] = !next[index];
    task.stepDone = next;
    save();
  }

  /// 「不做了」：放下这件事，不算完成也不算欠着
  void dropTask(Task task) {
    if (task.dropped) return;
    task.status = 'dropped';
    task.doneAt = null;
    if (focusTaskId == task.id) focusTaskId = null;
    seq++;
    logs.add({
      'id': 'l_${seq.toString().padLeft(3, '0')}',
      'task_id': task.id,
      'action': 'skip',
      'at': hm(DateTime.now()),
      'note': '不做了',
    });
    save();
  }

  /// 把放下的任务放回待办
  void restoreTask(Task task) {
    if (!task.dropped) return;
    task.status = 'todo';
    save();
  }

  /// 之前留下的任务挪到今天：记一次顺延
  void carryTaskToToday(Task task) {
    task.date = today;
    task.carry += 1;
    save();
  }

  /// 改期：只换日期，不累积顺延次数
  void rescheduleTask(Task task, String date) {
    task.date = date;
    save();
  }

  void deleteTask(Task task) {
    tasks.removeWhere((item) => item.id == task.id);
    if (focusTaskId == task.id) focusTaskId = null;
    save();
  }

  ({String note, String review, String say}) _verdict(int mins) {
    if (mins >= 60) {
      return (
        note: '任务完成，但人累了',
        review: '恐怖如斯的专注力，快休息吧。',
        say: '喵呜！！！马上给你划掉！专注了 ${mDur(mins)}，太厉害了。',
      );
    }
    if (mins > 0 && mins < 20) {
      return (note: '轻轻松松搞定', review: '棒棒哒！', say: '哇！这么快吗？没有骗猫？');
    }
    if (mins > 0) {
      return (note: '', review: '非常不错', say: '圆满完成，有没有溜号呀？');
    }
    return (note: '', review: '非常不错', say: '好哒，那本猫给你记下了。');
  }

  /// 把这次任务相关专注里的查岗回答收成一句，写评价时当参考。
  String _checkInReviewNote(Task t) {
    final answers = <String>[];
    final list =
        sessions
            .where(
              (s) =>
                  s.taskId == t.id || (s.taskId == null && s.title == t.title),
            )
            .toList()
          ..sort((a, b) => a.startAt.compareTo(b.startAt));
    for (final s in list) {
      for (final c in s.checkIns) {
        final a = (c['a'] ?? '').toString().trim();
        if (a.isNotEmpty) answers.add(a);
      }
    }
    if (answers.isEmpty) return '';
    final recent = answers.length > 3
        ? answers.sublist(answers.length - 3)
        : answers;
    final quoted = recent.map((a) => '「$a」').join('、');
    return '\n查岗时你说过$quoted。';
  }

  ({String note, String review, String say}) finishTask(
    Task t, {
    int? minutes,
  }) {
    final mins = minutes ?? t.focusMin;
    final v = _verdict(mins);
    final checkInNote = _checkInReviewNote(t);
    final review = checkInNote.isEmpty ? v.review : '${v.review}$checkInNote';
    t.status = 'done';
    t.doneAt = hm(DateTime.now());
    t.note = v.note;
    t.review = review;
    if (mins > 0) t.focusMin = mins;
    seq++;
    logs.add({
      'id': 'l_${seq.toString().padLeft(3, '0')}',
      'task_id': t.id,
      'action': 'done',
      'at': t.doneAt,
      'note': v.note,
      'min': mins,
    });
    save();
    return (note: v.note, review: review, say: v.say);
  }

  void unfinish(Task t) {
    t.status = 'todo';
    t.doneAt = null;
    t.note = '';
    t.review = '';
    logs.removeWhere((l) => l['task_id'] == t.id && l['action'] == 'done');
    save();
  }

  /* ---------------- 专注记录 ---------------- */
  FocusSession beginFocus(Task? t) {
    // 上一条还开着，先按最后一次心跳收掉
    if (active != null) endFocus(completed: false);
    final now = DateTime.now();
    final s = FocusSession(
      id: 'f_${now.millisecondsSinceEpoch}',
      taskId: t?.id,
      title: t?.title ?? '自由专注',
      date: dayKey(now),
      startAt: now.millisecondsSinceEpoch,
      start: hm(now),
      beat: now.millisecondsSinceEpoch,
      segs: [
        [now.millisecondsSinceEpoch, 0],
      ],
    );
    if (t != null) {
      t.nagPausedUntil = now
          .add(const Duration(minutes: 15))
          .millisecondsSinceEpoch;
    }
    sessions.add(s);
    if (sessions.length > 400) {
      sessions = sessions.sublist(sessions.length - 400);
    }
    active = s;
    save();
    return s;
  }

  void beatFocus(FocusSession s) {
    final now = DateTime.now().millisecondsSinceEpoch;
    s.beat = now;
    // 心跳时把开着的那一段也往后推：App 被杀掉时能按最后一次心跳收尾
    if (s.segs.isNotEmpty && s.segs.last.length > 1 && s.segs.last[1] == 0) {
      s.segs.last[1] = now;
    }
    _persist(); // 心跳不 notify，避免每秒重建
  }

  /// 专注时随机查岗：先记下问题，用户不回也没关系。
  void addFocusCheckIn(FocusSession s, String question) {
    s.checkIns.add({
      'at': DateTime.now().millisecondsSinceEpoch,
      'q': question,
      'a': '',
    });
    _persist();
  }

  /// 用户回答查岗：只留作之后写评价的参考，不自动判对错。
  void answerFocusCheckIn(FocusSession s, String answer) {
    final text = answer.trim();
    if (text.isEmpty || s.checkIns.isEmpty) return;
    s.checkIns.last['a'] = text;
    s.checkIns.last['answeredAt'] = DateTime.now().millisecondsSinceEpoch;
    save();
  }

  /// 按了暂停：把当前这一小段收尾，之后的时间不算进专注
  void pauseFocus() {
    final s = active;
    if (s == null) return;
    if (s.segs.isNotEmpty && s.segs.last[1] == 0) {
      s.segs.last[1] = DateTime.now().millisecondsSinceEpoch;
    }
    _persist();
  }

  /// 按了继续：开新的一小段
  void resumeFocus() {
    final s = active;
    if (s == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (s.segs.isEmpty || s.segs.last[1] > 0) {
      s.segs.add([now, 0]);
    }
    _persist();
  }

  /// [grace]：按「停在这儿也算数」的规矩，不足一分钟也记一分钟（网页版一致）
  /// [capMin]：到点收尾时按计划时长封顶，别把后台睡眠的时间算进去
  FocusSession? endFocus({
    required bool completed,
    bool grace = false,
    int? capMin,
  }) {
    final s = active;
    if (s == null) return null;
    final now = DateTime.now();
    s.endAt = now.millisecondsSinceEpoch;
    s.end = hm(now);
    if (s.segs.isNotEmpty && s.segs.last[1] == 0) {
      s.segs.last[1] = s.endAt!;
    }
    // 只算真正在专注的时间，暂停的那段不算
    final focusedMs = s.doneSegs.fold<int>(0, (a, x) => a + (x[1] - x[0]));
    s.sec = focusedMs > 0
        ? (focusedMs / 1000).round()
        : ((s.endAt! - s.startAt) / 1000).round();
    s.min = (s.sec / 60).round();
    if (grace && s.min < 1) s.min = 1;
    if (capMin != null && s.min > capMin) s.min = capMin;
    s.beat = s.endAt;
    s.done = completed;
    final t = byId(s.taskId);
    if (t != null && s.min > 0) t.focusMin += s.min;
    active = null;
    save();
    return s;
  }

  /// 页面被杀掉时用最后一次心跳收尾，标成中断，不把没专注的时间算进去。
  void closeStale() {
    var changed = false;
    for (final s in sessions) {
      if (s.endAt != null) continue;
      final stop = s.beat ?? s.startAt;
      s.endAt = stop;
      s.end = hm(DateTime.fromMillisecondsSinceEpoch(stop));
      if (s.segs.isNotEmpty && s.segs.last[1] == 0) s.segs.last[1] = stop;
      final focusedMs = s.doneSegs.fold<int>(0, (a, x) => a + (x[1] - x[0]));
      s.sec = focusedMs > 0
          ? (focusedMs / 1000).round()
          : ((stop - s.startAt) / 1000).round();
      s.min = (s.sec / 60).round();
      s.done = false;
      changed = true;
      if (active?.id == s.id) active = null;
    }
    if (changed) _persist();
  }
}
