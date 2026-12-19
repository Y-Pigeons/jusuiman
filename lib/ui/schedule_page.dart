import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'cat.dart';
import 'task_row.dart';
import 'task_sheet.dart';
import 'widgets.dart';

class SchedulePage extends StatefulWidget {
  const SchedulePage({
    super.key,
    required this.store,
    required this.onFocus,
    required this.onOpenAi,
  });

  final Store store;
  final void Function(Task? task) onFocus;
  final VoidCallback onOpenAi;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

enum _CalView { day, three, week, month }

class _SchedulePageState extends State<SchedulePage> {
  static const _hourH = 64.0;
  static const _fromHour = 8;
  static const _toHour = 21;

  late String _date = widget.store.today;
  _CalView _view = _CalView.day;

  DateTime get _day => DateTime.tryParse(_date) ?? DateTime.now();

  List<DateTime> get _threeDays {
    final d = DateTime(_day.year, _day.month, _day.day);
    return [for (var i = 0; i < 3; i++) d.add(Duration(days: i))];
  }

  List<DateTime> get _weekDays {
    final s = startOfWeek(_day);
    return [for (var i = 0; i < 7; i++) s.add(Duration(days: i))];
  }

  void _shift(int dir) {
    final d = _day;
    setState(() {
      switch (_view) {
        case _CalView.day:
          _date = dayKey(DateTime(d.year, d.month, d.day + dir));
          break;
        case _CalView.three:
          _date = dayKey(DateTime(d.year, d.month, d.day + dir * 3));
          break;
        case _CalView.week:
          _date = dayKey(DateTime(d.year, d.month, d.day + dir * 7));
          break;
        case _CalView.month:
          final target = DateTime(d.year, d.month + dir, 1);
          final lastDay = DateTime(target.year, target.month + 1, 0).day;
          _date = dayKey(
            DateTime(target.year, target.month, d.day > lastDay ? lastDay : d.day),
          );
          break;
      }
    });
    HapticFeedback.selectionClick();
  }

  void _pick(String key, {bool openDay = false}) {
    HapticFeedback.selectionClick();
    setState(() {
      _date = key;
      if (openDay) _view = _CalView.day;
    });
  }

  void _setView(_CalView v) {
    if (v == _view) return;
    HapticFeedback.selectionClick();
    setState(() => _view = v);
  }

  Future<void> _openSearch() async {
    final task = await showScheduleSearch(context, widget.store);
    if (!mounted || task == null) return;
    final target = DateTime.tryParse(task.date);
    setState(() {
      if (target != null) _date = task.date;
      _view = _CalView.day;
    });
    if (!mounted) return;
    await showTaskSheet(
      context,
      widget.store,
      task,
      onFocus: widget.onFocus,
    );
  }

  String get _rangeLabel {
    final d = _day;
    switch (_view) {
      case _CalView.day:
        return '${d.month} 月 ${d.day} 日';
      case _CalView.three:
        final e = d.add(const Duration(days: 2));
        return '${d.month}/${d.day} – ${e.month}/${e.day}';
      case _CalView.week:
        final s = startOfWeek(d);
        final e = s.add(const Duration(days: 6));
        return '${s.month}/${s.day} – ${e.month}/${e.day}';
      case _CalView.month:
        return '${d.year} 年 ${d.month} 月';
    }
  }

  String get _rangeSub {
    final d = _day;
    switch (_view) {
      case _CalView.day:
        return '星期${weekCn[d.weekday % 7]} · 第 ${isoWeek(d)} 周';
      case _CalView.three:
        return '连着看三天';
      case _CalView.week:
        return '第 ${isoWeek(d)} 周';
      case _CalView.month:
        return '这个月的安排';
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final day = _day;
    final sessions = store.sessionsOn(_date);
    final sum = sessions.fold(0, (a, s) => a + s.min);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${monCn[day.month - 1]}月 · 第 ${isoWeek(day)} 周',
                        style: TextStyle(
                            fontSize: 11.5, color: YC.ink3, letterSpacing: .9)),
                    const SizedBox(height: 6),
                    const Text('日程',
                        style: TextStyle(
                            fontFamily: YC.serif,
                            fontSize: 24, fontWeight: FontWeight.w600, height: 1.25)),
                  ],
                ),
              ),
              _IconBtn(
                icon: Icons.search_rounded,
                onTap: _openSearch,
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: widget.onOpenAi,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: YC.cream,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: YC.catBorder, width: 2),
                    boxShadow: [
                      BoxShadow(color: YC.avatarShadow, blurRadius: 14, offset: const Offset(0, 6)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(catFace, fit: BoxFit.cover, gaplessPlayback: true),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _ViewSwitch(value: _view, onChanged: _setView),
          const SizedBox(height: 10),
          _CalNav(
            label: _rangeLabel,
            sub: _rangeSub,
            onPrev: () => _shift(-1),
            onNext: () => _shift(1),
            onToday: _date == store.today
                ? null
                : () => setState(() => _date = store.today),
          ),
          const SizedBox(height: 4),
          ..._body(store, day, sessions, sum),
        ],
      ),
    );
  }

  List<Widget> _body(
    Store store,
    DateTime day,
    List<FocusSession> sessions,
    int sum,
  ) {
    switch (_view) {
      case _CalView.day:
        final tasks = store.tasksOn(_date);
        return [
          _WeekStrip(
            weekStart: startOfWeek(day),
            selected: _date,
            today: store.today,
            marked: (k) => store.tasksOn(k).isNotEmpty,
            onPick: (k) => _pick(k),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: (_toHour - _fromHour) * _hourH,
            child: Stack(
              children: [
                _Timeline(
                  store: store,
                  date: _date,
                  hourH: _hourH,
                  fromHour: _fromHour,
                  toHour: _toHour,
                  onFocus: widget.onFocus,
                ),
                if (tasks.isEmpty)
                  Positioned(
                    top: 18,
                    left: 48,
                    right: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: YC.cream2,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: YC.line),
                          ),
                          child: Text(
                            '这天还没有安排',
                            style: TextStyle(fontSize: 11.5, color: YC.ink3),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SectionTitle('专注记录', trailing: '$sum 分钟'),
          YCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: sessions.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: EmptyLine(
                        _date == store.today ? '今天还没专注过。点上面的「开始」就行。' : '这天没有专注记录。'),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < sessions.length; i++)
                        _SessionRow(
                          s: sessions[i],
                          today: store.today,
                          divider: i != sessions.length - 1,
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 8),
        ];
      case _CalView.three:
        return _rangeBody(store, _threeDays, '这三天');
      case _CalView.week:
        return _rangeBody(store, _weekDays, '本周安排');
      case _CalView.month:
        return _monthBody(store, day);
    }
  }

  List<Widget> _rangeBody(Store store, List<DateTime> days, String title) {
    var count = 0;
    var done = 0;
    var minutes = 0;
    for (final d in days) {
      final k = dayKey(d);
      final list = store.tasksOn(k);
      count += list.length;
      done += list.where((t) => t.done).length;
      minutes += store.minutesOn(k);
    }
    return [
      _MultiDayGrid(
        store: store,
        days: days,
        selected: _date,
        today: store.today,
        hourH: 46,
        fromHour: _fromHour,
        toHour: _toHour,
        compact: days.length > 3,
        onPickDay: (k) => _pick(k, openDay: true),
        onOpenTask: (t) =>
            showTaskSheet(context, store, t, onFocus: widget.onFocus),
      ),
      const SizedBox(height: 10),
      _RangeSummary(count: count, done: done, minutes: minutes),
      SectionTitle(title, trailing: '$count 件'),
      if (count == 0)
        YCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: EmptyLine(days.length > 3 ? '这一周还没有安排。' : '这三天还没有安排。'),
        )
      else
        for (final d in days)
          if (store.tasksOn(dayKey(d)).isNotEmpty)
            _DayGroup(
              store: store,
              date: dayKey(d),
              today: store.today,
              onFocus: widget.onFocus,
            ),
      const SizedBox(height: 8),
    ];
  }

  List<Widget> _monthBody(Store store, DateTime day) {
    final key = dayKey(day);
    final tasks = store.tasksOn(key);
    final mins = store.minutesOn(key);
    return [
      _MonthGrid(
        store: store,
        month: DateTime(day.year, day.month),
        selected: key,
        today: store.today,
        onPick: (k) => _pick(k),
        onOpenDay: (k) => _pick(k, openDay: true),
      ),
      SectionTitle(
        '${day.month}月${day.day}日 · 星期${weekCn[day.weekday % 7]}',
        trailing: '日视图 ›',
        onTrailing: () => setState(() => _view = _CalView.day),
      ),
      if (tasks.isEmpty)
        YCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: EmptyLine('这天还没有安排'),
        )
      else
        YCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(
            children: [
              for (var i = 0; i < tasks.length; i++)
                TaskRow(
                  store: store,
                  task: tasks[i],
                  showDivider: i != tasks.length - 1,
                  onTap: () => showTaskSheet(
                    context,
                    store,
                    tasks[i],
                    onFocus: widget.onFocus,
                  ),
                ),
            ],
          ),
        ),
      if (mins > 0) ...[
        const SizedBox(height: 10),
        YCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Icon(Icons.local_fire_department_rounded,
                  size: 16, color: YC.orange),
              const SizedBox(width: 6),
              Text(
                '这天专注 ${mDur(mins)}',
                style: TextStyle(fontSize: 12, color: YC.ink2),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 8),
    ];
  }
}

/* ---------------- 顶部小按钮 ---------------- */

class _IconBtn extends StatelessWidget {
  const _IconBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: YC.ghostBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: YC.line),
        ),
        child: Icon(icon, size: 20, color: YC.ink),
      ),
    );
  }
}

/* ---------------- 日 / 3 日 / 周 / 月 切换 ---------------- */

class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({required this.value, required this.onChanged});

  final _CalView value;
  final ValueChanged<_CalView> onChanged;

  static const _items = [
    (_CalView.day, '日'),
    (_CalView.three, '3 日'),
    (_CalView.week, '周'),
    (_CalView.month, '月'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: YC.oat,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final item in _items)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(item.$1),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: value == item.$1 ? YC.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: value == item.$1 ? YC.shadowSoft : null,
                  ),
                  child: Text(
                    item.$2,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          value == item.$1 ? FontWeight.w600 : FontWeight.w400,
                      color: value == item.$1 ? YC.ink : YC.ink3,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/* ---------------- 上一段 / 下一段 ---------------- */

class _CalNav extends StatelessWidget {
  const _CalNav({
    required this.label,
    required this.sub,
    required this.onPrev,
    required this.onNext,
    this.onToday,
  });

  final String label;
  final String sub;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StepBtn(icon: Icons.chevron_left_rounded, onTap: onPrev),
        Expanded(
          child: Column(
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: .2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                style: TextStyle(
                    fontSize: 10, color: YC.ink3, letterSpacing: .4),
              ),
            ],
          ),
        ),
        _StepBtn(icon: Icons.chevron_right_rounded, onTap: onNext),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: onToday,
          behavior: HitTestBehavior.opaque,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 160),
            opacity: onToday == null ? .35 : 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: YC.ghostBg,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: YC.line),
              ),
              child: Text(
                '今天',
                style: TextStyle(
                  fontSize: 11.5,
                  color: onToday == null ? YC.ink3 : YC.ink,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StepBtn extends StatelessWidget {
  const _StepBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 32,
        height: 32,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: YC.ghostBg,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: YC.line),
        ),
        child: Icon(icon, size: 19, color: YC.ink2),
      ),
    );
  }
}

/* ---------------- 3 日 / 周 时间网格 ---------------- */

class _MultiDayGrid extends StatelessWidget {
  const _MultiDayGrid({
    required this.store,
    required this.days,
    required this.selected,
    required this.today,
    required this.hourH,
    required this.fromHour,
    required this.toHour,
    required this.compact,
    required this.onPickDay,
    required this.onOpenTask,
  });

  final Store store;
  final List<DateTime> days;
  final String selected;
  final String today;
  final double hourH;
  final int fromHour;
  final int toHour;
  final bool compact;
  final void Function(String key) onPickDay;
  final void Function(Task task) onOpenTask;

  static const _gutter = 26.0;

  @override
  Widget build(BuildContext context) {
    final totalH = (toHour - fromHour) * hourH;
    return LayoutBuilder(builder: (context, box) {
      final colW = (box.maxWidth - _gutter) / days.length;
      return Column(
        children: [
          Row(
            children: [
              const SizedBox(width: _gutter),
              for (final d in days)
                Expanded(
                  child: _DayHead(
                    date: dayKey(d),
                    selected: dayKey(d) == selected,
                    today: dayKey(d) == today,
                    count: store.tasksOn(dayKey(d)).length,
                    onTap: () => onPickDay(dayKey(d)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: totalH,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var h = fromHour; h <= toHour; h++)
                  Positioned(
                    left: _gutter,
                    right: 0,
                    top: (h - fromHour) * hourH,
                    child: Container(height: 1, color: YC.line),
                  ),
                for (var h = fromHour; h <= toHour; h += 2)
                  Positioned(
                    left: 0,
                    top: (h - fromHour) * hourH - 5,
                    child: Text(
                      pad2(h),
                      style: TextStyle(
                        fontSize: 9,
                        color: YC.ink3,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                for (var i = 1; i < days.length; i++)
                  Positioned(
                    left: _gutter + colW * i - .5,
                    top: 0,
                    height: totalH,
                    child: Container(width: 1, color: YC.line),
                  ),
                for (var i = 0; i < days.length; i++)
                  Positioned(
                    left: _gutter + colW * i,
                    top: 0,
                    width: colW,
                    height: totalH,
                    child: _DayColumn(
                      store: store,
                      date: dayKey(days[i]),
                      hourH: hourH,
                      fromHour: fromHour,
                      toHour: toHour,
                      compact: compact,
                      onPick: () => onPickDay(dayKey(days[i])),
                      onOpenTask: onOpenTask,
                    ),
                  ),
                if (days.any((d) => dayKey(d) == today)) ..._nowLine(colW),
              ],
            ),
          ),
        ],
      );
    });
  }

  List<Widget> _nowLine(double colW) {
    final now = DateTime.now();
    final mins = now.hour * 60 + now.minute;
    if (mins < fromHour * 60 || mins > toHour * 60) return const [];
    final idx = days.indexWhere((d) => dayKey(d) == today);
    if (idx < 0) return const [];
    return [
      Positioned(
        left: _gutter + colW * idx + 2,
        width: colW - 4,
        top: (mins - fromHour * 60) * hourH / 60,
        child: Container(
          height: 1.5,
          color: YC.orange.withValues(alpha: .75),
        ),
      ),
    ];
  }
}

class _DayHead extends StatelessWidget {
  const _DayHead({
    required this.date,
    required this.selected,
    required this.today,
    required this.count,
    required this.onTap,
  });

  final String date;
  final bool selected;
  final bool today;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse(date) ?? DateTime.now();
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.only(right: 2),
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: selected ? YC.sageSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          children: [
            Text(
              weekCn[d.weekday % 7],
              style: TextStyle(
                fontSize: 9.5,
                color: selected ? YC.sageDeep : YC.ink3,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '${d.day}',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: (selected || today) ? FontWeight.w600 : FontWeight.w500,
                color: selected
                    ? YC.sageDeep
                    : (today ? YC.ink : YC.ink2),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: count > 0
                    ? (selected ? YC.sageDeep : YC.ink3)
                    : Colors.transparent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.store,
    required this.date,
    required this.hourH,
    required this.fromHour,
    required this.toHour,
    required this.compact,
    required this.onPick,
    required this.onOpenTask,
  });

  final Store store;
  final String date;
  final double hourH;
  final int fromHour;
  final int toHour;
  final bool compact;
  final VoidCallback onPick;
  final void Function(Task task) onOpenTask;

  int _startMin(Task t) {
    final p = t.time.split(':');
    final h = int.tryParse(p[0]) ?? 0;
    final m = int.tryParse(p.length > 1 ? p[1] : '0') ?? 0;
    return h * 60 + m;
  }

  double _top(Task t) {
    final s = _startMin(t).clamp(fromHour * 60, toHour * 60);
    return (s - fromHour * 60) * hourH / 60;
  }

  double _height(Task t) {
    final s = _startMin(t).clamp(fromHour * 60, toHour * 60);
    final e = (_startMin(t) + (t.dur < 10 ? 10 : t.dur))
        .clamp(fromHour * 60, toHour * 60);
    final h = (e - s) * hourH / 60;
    return h < 20 ? 20 : h;
  }

  bool _visible(Task t) {
    final s = _startMin(t);
    final e = s + (t.dur < 10 ? 10 : t.dur);
    return s < toHour * 60 && e > fromHour * 60;
  }

  @override
  Widget build(BuildContext context) {
    final tasks = store.tasksOn(date).where(_visible).toList();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onPick,
            behavior: HitTestBehavior.opaque,
            child: Container(color: Colors.transparent),
          ),
        ),
        for (final t in tasks) _block(t),
      ],
    );
  }

  Widget _block(Task t) {
    final h = _height(t);
    final total = (toHour - fromHour) * hourH;
    final maxTop = total - h < 0 ? 0.0 : total - h;
    final top = _top(t).clamp(0.0, maxTop).toDouble();
    return Positioned(
      left: 2,
      right: 2,
      top: top,
      child: _MiniBlock(
        task: t,
        height: h,
        compact: compact,
        onTap: () => onOpenTask(t),
      ),
    );
  }
}

class _MiniBlock extends StatelessWidget {
  const _MiniBlock({
    required this.task,
    required this.height,
    required this.compact,
    required this.onTap,
  });

  final Task task;
  final double height;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = kTagColor[task.tag] ?? YC.sage;
    final done = task.done;
    final stripe = done ? YC.doneStripe : color;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: done ? YC.cardDim : color.withValues(alpha: .16),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: done ? YC.line : color.withValues(alpha: .28),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3, color: stripe),
            if (!compact)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 3, 2),
                  child: height >= 34
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              task.title,
                              maxLines: height >= 50 ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9,
                                height: 1.15,
                                fontWeight: FontWeight.w600,
                                color: done ? YC.ink3 : YC.ink,
                                decoration: done ? TextDecoration.lineThrough : null,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              task.time,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 8,
                                height: 1.1,
                                color: YC.ink3,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        )
                      : Text(
                          task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 8.5,
                            height: 1.1,
                            fontWeight: FontWeight.w600,
                            color: done ? YC.ink3 : YC.ink,
                            decoration: done ? TextDecoration.lineThrough : null,
                          ),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/* ---------------- 一段日期的合计 ---------------- */

class _RangeSummary extends StatelessWidget {
  const _RangeSummary({
    required this.count,
    required this.done,
    required this.minutes,
  });

  final int count;
  final int done;
  final int minutes;

  @override
  Widget build(BuildContext context) {
    return YCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      child: Row(
        children: [
          _stat(label: '安排', value: '$count', unit: '件'),
          _divider(),
          _stat(label: '完成', value: '$done', unit: '件'),
          _divider(),
          _stat(label: '专注', value: '$minutes', unit: '分钟'),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 24, color: YC.line);

  Widget _stat({required String label, required String value, required String unit}) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w600, height: 1.1)),
              const SizedBox(width: 2),
              Text(unit, style: TextStyle(fontSize: 9.5, color: YC.ink3)),
            ],
          ),
          const SizedBox(height: 3),
          Text(label, style: TextStyle(fontSize: 10, color: YC.ink3)),
        ],
      ),
    );
  }
}

/* ---------------- 某一天的安排 ---------------- */

class _DayGroup extends StatelessWidget {
  const _DayGroup({
    required this.store,
    required this.date,
    required this.today,
    required this.onFocus,
  });

  final Store store;
  final String date;
  final String today;
  final void Function(Task? task) onFocus;

  @override
  Widget build(BuildContext context) {
    final tasks = store.tasksOn(date);
    final d = DateTime.tryParse(date) ?? DateTime.now();
    final label = date == today ? '今天' : '${d.month}/${d.day}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 12, 2, 6),
            child: Row(
              children: [
                Text(
                  '$label · 星期${weekCn[d.weekday % 7]}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: date == today ? YC.sageDeep : YC.ink3,
                    fontWeight: date == today ? FontWeight.w600 : FontWeight.w400,
                    letterSpacing: .4,
                  ),
                ),
                const Spacer(),
                Text(
                  '${tasks.where((t) => t.done).length}/${tasks.length}',
                  style: TextStyle(
                    fontSize: 10,
                    color: YC.ink3,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          YCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(
              children: [
                for (var i = 0; i < tasks.length; i++)
                  TaskRow(
                    store: store,
                    task: tasks[i],
                    showDivider: i != tasks.length - 1,
                    onTap: () => showTaskSheet(
                      context,
                      store,
                      tasks[i],
                      onFocus: onFocus,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* ---------------- 月历 ---------------- */

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.store,
    required this.month,
    required this.selected,
    required this.today,
    required this.onPick,
    required this.onOpenDay,
  });

  final Store store;
  final DateTime month;
  final String selected;
  final String today;
  final void Function(String key) onPick;
  final void Function(String key) onOpenDay;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final start = startOfWeek(first);
    final cells = [for (var i = 0; i < 42; i++) start.add(Duration(days: i))];
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    weekCn[(i + 1) % 7],
                    style: TextStyle(
                      fontSize: 10,
                      color: i >= 5 ? YC.apricot : YC.ink3,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          childAspectRatio: .84,
          children: [
            for (final d in cells)
              _MonthCell(
                store: store,
                date: dayKey(d),
                inMonth: d.month == month.month && d.year == month.year,
                selected: dayKey(d) == selected,
                today: dayKey(d) == today,
                onTap: () => onPick(dayKey(d)),
                onLongPress: () => onOpenDay(dayKey(d)),
              ),
          ],
        ),
      ],
    );
  }
}

class _MonthCell extends StatelessWidget {
  const _MonthCell({
    required this.store,
    required this.date,
    required this.inMonth,
    required this.selected,
    required this.today,
    required this.onTap,
    required this.onLongPress,
  });

  final Store store;
  final String date;
  final bool inMonth;
  final bool selected;
  final bool today;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse(date) ?? DateTime.now();
    final tasks = store.tasksOn(date);
    final dots = <Color>[];
    for (final t in tasks) {
      final c = kTagColor[t.tag] ?? YC.sage;
      if (!dots.contains(c)) dots.add(c);
      if (dots.length == 3) break;
    }
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: selected
              ? YC.sage
              : (today ? YC.sageSoft : Colors.transparent),
          borderRadius: BorderRadius.circular(11),
          border: !selected && today
              ? Border.all(color: YC.sage, width: 1.2)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${d.day}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: (selected || today) ? FontWeight.w600 : FontWeight.w400,
                color: selected
                    ? Colors.white
                    : inMonth
                        ? (today ? YC.sageDeep : YC.ink2)
                        : YC.faint,
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 5,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 3; i++)
                    Container(
                      width: 4,
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < dots.length
                            ? (selected ? Colors.white : dots[i])
                            : Colors.transparent,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ---------------- 一周小条 ---------------- */

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.weekStart,
    required this.selected,
    required this.today,
    required this.marked,
    required this.onPick,
  });

  final DateTime weekStart;
  final String selected;
  final String today;
  final bool Function(String key) marked;
  final void Function(String key) onPick;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(builder: (context) {
              final d = weekStart.add(Duration(days: i));
              final k = dayKey(d);
              final on = k == selected;
              final isToday = k == today;
              return GestureDetector(
                onTap: () => onPick(k),
                behavior: HitTestBehavior.opaque,
                child: Column(
                  children: [
                    Text(weekCn[d.weekday % 7],
                        style: TextStyle(
                            fontSize: 10,
                            color: on ? YC.sageDeep : YC.ink3,
                            fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
                    const SizedBox(height: 6),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: on ? YC.sage : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        border: !on && isToday ? Border.all(color: YC.sageSoft, width: 1.5) : null,
                        boxShadow: on
                            ? [
                                BoxShadow(color: YC.accentShadow, blurRadius: 14, offset: const Offset(0, 6), spreadRadius: -8)
                              ]
                            : null,
                      ),
                      child: Text('${d.day}',
                          style: TextStyle(
                              fontSize: 13.5,
                              color: on ? Colors.white : YC.ink2,
                              fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: marked(k) ? (on ? YC.sageDeep : YC.ink3) : Colors.transparent,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
      ],
    );
  }
}

/* ---------------- 时间轴 ---------------- */

class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.store,
    required this.date,
    required this.hourH,
    required this.fromHour,
    required this.toHour,
    required this.onFocus,
  });

  final Store store;
  final String date;
  final double hourH;
  final int fromHour;
  final int toHour;
  final void Function(Task? task) onFocus;

  @override
  Widget build(BuildContext context) {
    final tasks = store.tasksOn(date);
    final sessions = store.sessionsOn(date);
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    final showNow = date == store.today && nowMin >= fromHour * 60 && nowMin <= toHour * 60;

    // 这条任务在那段时间真的专注过：只留专注块，不再叠一张计划卡
    var shown = tasks;
    if (sessions.isNotEmpty) {
      shown = tasks.where((t) => !_covered(t, sessions)).toList();
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var h = fromHour; h <= toHour; h++) ...[
          Positioned(
            left: 0,
            top: (h - fromHour) * hourH - 5,
            child: Text('${h.toString().padLeft(2, '0')}:00',
                style: TextStyle(
                    fontSize: 9.5,
                    color: YC.ink3,
                    fontFeatures: [FontFeature.tabularFigures()])),
          ),
          Positioned(
            left: 44,
            right: 0,
            top: (h - fromHour) * hourH,
            child: Container(height: 1, color: YC.line),
          ),
        ],
        for (final t in shown)
          Positioned(
            left: 48,
            right: 0,
            top: _top(t),
            child: _Block(
              task: t,
              height: _height(t),
              onTap: () => showTaskSheet(context, store, t, onFocus: onFocus),
            ),
          ),
        // 真正专注过的时间段：按开始～结束摆，停过的地方是断开的
        for (final s in sessions) ..._focusBlocks(context, s, shown),
        if (showNow)
          Positioned(
            left: 44,
            right: 0,
            top: (nowMin - fromHour * 60) * hourH / 60,
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: YC.orange,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Color(0x2EEFA45E), blurRadius: 0, spreadRadius: 3)],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 1.5,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xBFEFA45E), Color(0x14EFA45E)],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// 这条任务的计划时段里，真的有一段专注：那块地方交给专注块画
  bool _covered(Task t, List<FocusSession> sessions) {
    final p = t.time.split(':');
    final ts = (int.tryParse(p[0]) ?? 0) * 60 +
        (int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
    final te = ts + (t.dur < 41 ? 41 : t.dur);
    for (final s in sessions) {
      if (s.taskId != t.id) continue;
      final from = DateTime.fromMillisecondsSinceEpoch(s.startAt);
      final to = s.endAt != null
          ? DateTime.fromMillisecondsSinceEpoch(s.endAt!)
          : DateTime.now();
      final fs = from.hour * 60 + from.minute + from.second / 60;
      final fe = to.hour * 60 + to.minute + to.second / 60;
      if (ts < fe && te > fs) return true;
    }
    return false;
  }

  double _top(Task t) {
    final p = t.time.split(':');
    final h = int.tryParse(p[0]) ?? 0;
    final m = int.tryParse(p.length > 1 ? p[1] : '0') ?? 0;
    return ((h - fromHour) * 60 + m) * hourH / 60;
  }

  double _height(Task t) {
    final h = (t.dur.clamp(10, 240)) * hourH / 60;
    return h < 44 ? 44 : h;
  }

  List<Widget> _focusBlocks(
      BuildContext context, FocusSession s, List<Task> tasks) {
    final from = DateTime.fromMillisecondsSinceEpoch(s.startAt);
    final to = s.endAt != null
        ? DateTime.fromMillisecondsSinceEpoch(s.endAt!)
        : DateTime.now();
    final fromAbs = from.hour * 60 + from.minute + from.second / 60;
    final toAbs = to.hour * 60 + to.minute + to.second / 60;
    final fromMin = fromAbs - fromHour * 60;
    final toMin = toAbs - fromHour * 60;
    final span = toMin - fromMin;
    if (span < 0.5) return const [];
    if (toMin <= 0 || fromMin >= (toHour - fromHour) * 60) return const [];

    final top = (fromMin * hourH / 60).clamp(0.0, (toHour - fromHour) * hourH - 26);
    final h = (span * hourH / 60).clamp(26.0, (toHour - fromHour) * hourH - top);

    // 和计划任务撞上了就往右让一点，两块都看得见
    var clash = false;
    for (final t in tasks) {
      final p = t.time.split(':');
      final ts = (int.tryParse(p[0]) ?? 0) * 60 +
          (int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
      final te = ts + (t.dur < 41 ? 41 : t.dur);
      if (ts < toAbs && te > fromAbs) {
        clash = true;
        break;
      }
    }

    final task = s.taskId == null ? null : store.byId(s.taskId!);

    return [
      Positioned(
        left: clash ? 66 : 48,
        right: 0,
        top: top,
        child: _FocusBlock(
          s: s,
          height: h.toDouble(),
          fromMs: s.startAt,
          hourH: hourH,
          onTap: task == null
              ? null
              : () => showTaskSheet(context, store, task, onFocus: onFocus),
        ),
      ),
    ];
  }
}

/* ---------------- 专注段（时间轴上） ---------------- */

class _FocusBlock extends StatelessWidget {
  const _FocusBlock({
    required this.s,
    required this.height,
    required this.fromMs,
    required this.hourH,
    this.onTap,
  });

  final FocusSession s;
  final double height;
  final int fromMs;
  final double hourH;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final segs = s.renderSegs;
    final running = s.running;
    final sub = running
        ? '${s.start} 起 · 本猫在计时'
        : '${s.start} – ${s.end} · 专注 ${s.min} 分钟';

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: YC.focusBlockBg,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: YC.focusBlockBorder),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              // 左边这根条：专注的每一段都在，停过的中间是断开的
              for (var i = 0; i < segs.length; i++)
                Positioned(
                  left: 2,
                  top: ((segs[i][0] - fromMs) / 60000) * hourH / 60 + 3,
                  child: Container(
                    width: 4,
                    height: (((segs[i][1] - segs[i][0]) / 60000) * hourH / 60)
                        .clamp(3.0, height - 6)
                        .toDouble(),
                    decoration: BoxDecoration(
                      color: running && i == segs.length - 1 ? YC.orange : YC.sage,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 4, 10, 4),
                child: height >= 38
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.15,
                                fontWeight: FontWeight.w600,
                                color: YC.ink,
                              )),
                          const SizedBox(height: 1),
                          Text(sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 9.5,
                                  height: 1.15,
                                  color: YC.ink2)),
                        ],
                      )
                    // 块太矮只放得下一行：标题左边，时长挤到右边
                    : Row(
                        children: [
                          Expanded(
                            child: Text(s.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 1.15,
                                  fontWeight: FontWeight.w600,
                                  color: YC.ink,
                                )),
                          ),
                          const SizedBox(width: 8),
                          Text(running ? '进行中' : s.durText,
                              style: TextStyle(
                                  fontSize: 9.5,
                                  height: 1.15,
                                  color: YC.ink2)),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.task, required this.height, required this.onTap});

  final Task task;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = kTagColor[task.tag] ?? YC.sage;
    final done = task.done;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.fromLTRB(11, 6, 11, 6),
        decoration: BoxDecoration(
          color: done ? YC.cardDim : YC.card,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: YC.line),
          boxShadow: [
            BoxShadow(color: YC.blockShadow, blurRadius: 12, offset: const Offset(0, 4), spreadRadius: -10),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              decoration: BoxDecoration(
                color: done ? YC.doneStripe : color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Opacity(
                opacity: done ? .72 : 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(task.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.15,
                                fontWeight: FontWeight.w600,
                                color: done ? YC.ink3 : YC.ink,
                                decoration: done ? TextDecoration.lineThrough : null,
                              )),
                        ),
                        const SizedBox(width: 6),
                        Text(done ? '✓' : task.time,
                            style: TextStyle(
                                fontSize: 10.5,
                                height: 1.15,
                                color: YC.ink3,
                                fontFeatures: [FontFeature.tabularFigures()])),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text('${task.dur} 分钟 · ${task.tag}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, height: 1.15, color: YC.ink3)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ---------------- 专注记录行 ---------------- */

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.s, required this.today, required this.divider});

  final FocusSession s;
  final String today;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 3),
                    Text(
                      '${s.spanText} · ${s.durText}'
                      '${s.date != today ? ' · ${dateShort(s.date, today)}' : ''}',
                      style: TextStyle(
                          fontSize: 10.5,
                          color: YC.ink3,
                          fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ],
                ),
              ),
              Pill(
                s.running ? '进行中' : (s.done ? '完成' : '中断'),
                color: (s.running || s.done) ? YC.sageDeep : YC.ink2,
                background: (s.running || s.done) ? YC.sageSoft : YC.oat,
              ),
            ],
          ),
        ),
        if (divider) const DashedDivider(),
      ],
    );
  }
}

/* ---------------- 搜索 ---------------- */

Future<Task?> showScheduleSearch(BuildContext context, Store store) {
  return showModalBottomSheet<Task>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _ScheduleSearchSheet(store: store),
  );
}

class _ScheduleSearchSheet extends StatefulWidget {
  const _ScheduleSearchSheet({required this.store});

  final Store store;

  @override
  State<_ScheduleSearchSheet> createState() => _ScheduleSearchSheetState();
}

class _ScheduleSearchSheetState extends State<_ScheduleSearchSheet> {
  final _query = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _query.addListener(_onChanged);
  }

  @override
  void dispose() {
    _query.removeListener(_onChanged);
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final hits = <Task>[];
    if (tokens.isNotEmpty) {
      for (final t in widget.store.tasks) {
        if (t.isRepeatDef || t.dropped) continue;
        final hay = '${t.title} ${t.note} ${t.tag} ${t.review} ${t.date}'
            .toLowerCase();
        if (tokens.every(hay.contains)) hits.add(t);
      }
      hits.sort((a, b) {
        final c = b.date.compareTo(a.date);
        return c != 0 ? c : b.time.compareTo(a.time);
      });
    }
    final shown = hits.length > 60 ? hits.sublist(0, 60) : hits;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        height: MediaQuery.sizeOf(context).height * .82,
        decoration: BoxDecoration(
          color: YC.cream2,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: YC.handle,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                child: Row(
                  children: [
                    const Text(
                      '搜索日程',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.close_rounded,
                          size: 19,
                          color: YC.ink3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: YC.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: YC.line),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, size: 18, color: YC.ink3),
                      const SizedBox(width: 7),
                      Expanded(
                        child: TextField(
                          controller: _query,
                          focusNode: _focus,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          style: const TextStyle(fontSize: 13.5),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            hintText: '搜任务名、备注、标签或复盘…',
                            hintStyle: TextStyle(
                              fontSize: 12.5,
                              color: YC.muted,
                            ),
                          ),
                        ),
                      ),
                      if (_query.text.isNotEmpty)
                        GestureDetector(
                          onTap: () => _query.clear(),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.cancel_rounded,
                              size: 16,
                              color: YC.ink3,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: tokens.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 36),
                          child: Text(
                            '输入关键词，搜索所有日期里的任务。\n点一条结果会跳到那天并打开它的详情。',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: YC.ink3,
                              height: 1.8,
                            ),
                          ),
                        ),
                      )
                    : shown.isEmpty
                        ? Center(
                            child: Text(
                              '没有找到和「${_query.text.trim()}」有关的任务。',
                              style: TextStyle(
                                fontSize: 12,
                                color: YC.ink3,
                              ),
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
                                child: Text(
                                  hits.length > 60
                                      ? '找到 ${hits.length} 条，先显示前 60 条'
                                      : '找到 ${hits.length} 条',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: YC.ink3,
                                  ),
                                ),
                              ),
                              YCard(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 2,
                                ),
                                child: Column(
                                  children: [
                                    for (var i = 0; i < shown.length; i++)
                                      _SearchResultRow(
                                        task: shown[i],
                                        today: widget.store.today,
                                        divider: i != shown.length - 1,
                                        onTap: () => Navigator.of(context)
                                            .pop(shown[i]),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchResultRow extends StatelessWidget {
  const _SearchResultRow({
    required this.task,
    required this.today,
    required this.divider,
    required this.onTap,
  });

  final Task task;
  final String today;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final done = task.done;
    final date = DateTime.tryParse(task.date);
    final dateText = task.date == today
        ? '今天'
        : (date == null
            ? task.date
            : '${date.month} 月 ${date.day} 日');
    final meta = [
      dateText,
      if (task.time.isNotEmpty) task.time,
      task.tag,
      if (done) '已完成',
    ].join(' · ');
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 17,
                    color: done ? YC.sageDeep : YC.ink3,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: done ? YC.ink3 : YC.ink,
                          height: 1.4,
                          decoration:
                              done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: YC.ink3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: YC.ink3,
                ),
              ],
            ),
          ),
        ),
        if (divider) const DashedDivider(),
      ],
    );
  }
}