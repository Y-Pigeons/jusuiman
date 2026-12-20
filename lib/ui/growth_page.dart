import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'cat.dart';
import 'growth_extra.dart';
import 'habit_sheet.dart';
import 'task_editor_sheet.dart';
import 'timeline_page.dart';
import 'weekly_review_page.dart';
import 'widgets.dart';

class GrowthPage extends StatefulWidget {
  const GrowthPage({
    super.key,
    required this.store,
    required this.onOpenAi,
    this.initialTabIndex = 0,
    this.growthRequest = 0,
  });

  final Store store;
  final VoidCallback onOpenAi;
  final int initialTabIndex;
  final int growthRequest;

  @override
  State<GrowthPage> createState() => _GrowthPageState();
}

enum _GTab { habit, goal, focus, data, timeline }

class _GrowthPageState extends State<GrowthPage> {
  _GTab _tab = _GTab.habit;
  final _timelineTodayKey = GlobalKey();

  _GTab _tabFromIndex(int index) => switch (index) {
    1 => _GTab.goal,
    2 => _GTab.focus,
    3 => _GTab.data,
    4 => _GTab.timeline,
    _ => _GTab.habit,
  };

  @override
  void initState() {
    super.initState();
    _tab = _tabFromIndex(widget.initialTabIndex);
  }

  @override
  void didUpdateWidget(covariant GrowthPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.growthRequest != widget.growthRequest) {
      _tab = _tabFromIndex(widget.initialTabIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final now = DateTime.now();
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          _Header(
            store: store,
            now: now,
            onOpenAi: widget.onOpenAi,
            onReview: () => openWeeklyReview(context, store),
          ),
          const SizedBox(height: 16),
          _Tabs(tab: _tab, onPick: (t) => setState(() => _tab = t)),
          const SizedBox(height: 4),
          if (_tab == _GTab.habit)
            ..._habitTab(context, store, now)
          else if (_tab == _GTab.goal)
            GrowthGoalsView(store: store)
          else if (_tab == _GTab.focus)
            ..._focusTab(context, store, now)
          else if (_tab == _GTab.data)
            GrowthDataView(store: store)
          else
            TimelinePage(
              store: store,
              todayKey: _timelineTodayKey,
              onJumpFocus: () => setState(() => _tab = _GTab.focus),
            ),
        ],
      ),
    );
  }

  /* ---------------- 习惯 ---------------- */

  List<Widget> _habitTab(BuildContext context, Store store, DateTime now) {
    final habits = store.habits.where((h) => !h.archived).toList();
    final defs = store.tasks.where((t) => t.isRepeatDef).toList();
    return [
      SectionTitle(
        '我的习惯',
        trailing: habits.isEmpty ? null : '＋ 新习惯',
        onTrailing: () => showHabitEditor(context, store),
      ),
      YCard(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
        child: habits.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const EmptyLine('还没有习惯。从喝水、早睡这种小事开始也行。'),
                    const SizedBox(height: 6),
                    YButton(
                      text: '加第一个习惯',
                      icon: Icons.add_rounded,
                      onTap: () => showHabitEditor(context, store),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  for (var i = 0; i < habits.length; i++)
                    _HabitRow(
                      store: store,
                      habit: habits[i],
                      divider: i != habits.length - 1,
                    ),
                ],
              ),
      ),
      _MonthHeatCard(store: store, now: now),
      if (defs.isNotEmpty) ...[
        const SectionTitle('重复任务', trailing: '在重复里管理 ›'),
        YCard(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
          child: Column(
            children: [
              for (var i = 0; i < defs.length; i++)
                _RepeatRow(
                  store: store,
                  def: defs[i],
                  divider: i != defs.length - 1,
                ),
            ],
          ),
        ),
      ],
    ];
  }

  /* ---------------- 专注 ---------------- */

  List<Widget> _focusTab(BuildContext context, Store store, DateTime now) {
    final today = store.today;
    final todaySessions = store.sessionsOn(today);
    final todayMin = todaySessions.fold(0, (a, s) => a + s.min);

    final weekStart = startOfWeek(now);
    final weekVals = <int>[];
    final weekLabels = <String>[];
    for (var i = 0; i < 7; i++) {
      final d = weekStart.add(Duration(days: i));
      weekVals.add(store.minutesOn(dayKey(d)));
      weekLabels.add(weekCn[d.weekday % 7]);
    }
    final weekMin = weekVals.fold(0, (a, b) => a + b);
    final recent = [...store.sessions]
      ..sort((a, b) => b.startAt.compareTo(a.startAt));

    return [
      const SectionTitle('专注'),
      Row(
        children: [
          Expanded(
            child: _Stat(
              value: todayMin >= 60
                  ? '${todayMin ~/ 60}:${pad2(todayMin % 60)}'
                  : '$todayMin 分',
              label: '今日专注',
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Stat(value: '${todaySessions.length}', label: '番茄'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Stat(
              value: weekMin >= 60
                  ? '${(weekMin / 60).toStringAsFixed(1).replaceAll('.0', '')}h'
                  : '$weekMin 分',
              label: '本周',
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      YCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          children: [
            Row(
              children: [
                Text('本周每天专注', style: TextStyle(fontSize: 11, color: YC.ink3)),
                const Spacer(),
                Text(
                  '目标 2h / 天',
                  style: TextStyle(fontSize: 11, color: YC.ink3),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 92,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i == 6 ? 0 : 7),
                        child: Column(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: _factor(
                                    weekVals[i],
                                    weekVals.reduce((a, b) => a > b ? a : b),
                                  ),
                                  child: Container(
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      color: weekVals[i] >= 60
                                          ? YC.sage
                                          : YC.sageSoft,
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(6),
                                        bottom: Radius.circular(3),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              weekLabels[i],
                              style: TextStyle(fontSize: 8.5, color: YC.ink3),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      SectionTitle('最近记录', trailing: '共 ${recent.length} 段'),
      YCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: recent.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: EmptyLine('还没有记录。开始一段专注就记上了。'),
              )
            : Column(
                children: [
                  for (var i = 0; i < recent.length && i < 12; i++)
                    _RecentRow(
                      s: recent[i],
                      today: today,
                      divider: i != recent.length - 1 && i != 11,
                    ),
                ],
              ),
      ),
    ];
  }

  double _factor(int v, int top) {
    if (v <= 0) return 0.02;
    final f = v / (top < 60 ? 60 : top);
    return f < .08 ? .08 : f;
  }
}

/* ---------------- 顶部 ---------------- */

class _Header extends StatelessWidget {
  const _Header({
    required this.store,
    required this.now,
    required this.onOpenAi,
    required this.onReview,
  });

  final Store store;
  final DateTime now;
  final VoidCallback onOpenAi;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${monCn[now.month - 1]}月 · 第 ${isoWeek(now)} 周',
                style: TextStyle(
                  fontSize: 11.5,
                  color: YC.ink3,
                  letterSpacing: .9,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '成长',
                style: TextStyle(
                  fontFamily: YC.serif,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: GestureDetector(
            onTap: onReview,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: YC.card,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: YC.line),
                boxShadow: YC.shadowSoft,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.rate_review_outlined,
                    size: 13,
                    color: YC.sageDeep,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '周复盘',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: YC.sageDeep,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: onOpenAi,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: YC.cream,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: YC.catBorder, width: 2),
              boxShadow: [
                BoxShadow(
                  color: YC.avatarShadow,
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                catFace,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/* ---------------- 分段标签 ---------------- */

class _Tabs extends StatelessWidget {
  const _Tabs({required this.tab, required this.onPick});

  final _GTab tab;
  final ValueChanged<_GTab> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: YC.oat,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          _TabBtn(
            text: '习惯',
            on: tab == _GTab.habit,
            onTap: () => onPick(_GTab.habit),
          ),
          _TabBtn(
            text: '目标',
            on: tab == _GTab.goal,
            onTap: () => onPick(_GTab.goal),
          ),
          _TabBtn(
            text: '专注',
            on: tab == _GTab.focus,
            onTap: () => onPick(_GTab.focus),
          ),
          _TabBtn(
            text: '数据',
            on: tab == _GTab.data,
            onTap: () => onPick(_GTab.data),
          ),
          _TabBtn(
            text: '时间线',
            on: tab == _GTab.timeline,
            onTap: () => onPick(_GTab.timeline),
          ),
        ],
      ),
    );
  }
}

class _TabBtn extends StatelessWidget {
  const _TabBtn({required this.text, required this.on, required this.onTap});

  final String text;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? YC.card : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: on ? YC.shadowSoft : null,
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: on ? FontWeight.w600 : FontWeight.w400,
              color: on ? YC.ink : YC.ink3,
            ),
          ),
        ),
      ),
    );
  }
}

/* ---------------- 习惯一行 ---------------- */

class _HabitRow extends StatelessWidget {
  const _HabitRow({
    required this.store,
    required this.habit,
    required this.divider,
  });

  final Store store;
  final Habit habit;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = habitTone(habit.tone);
    final count = habit.countOn(store.today);
    final done = count >= habit.target;
    final streak = store.habitStreak(habit);
    final longest = store.habitLongest(habit);
    final sub = done
        ? '连续 $streak 天 · 今天已完成'
        : (streak > 0
              ? '连续 $streak 天 · 最长 $longest 天'
              : '今天还没开始 · 最长 $longest 天');

    return Column(
      children: [
        InkWell(
          onTap: () => showHabitSheet(context, store, habit),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    habit.emoji,
                    style: const TextStyle(fontSize: 21),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        habit.isCount
                            ? '${habit.title} ${habit.target}${habit.unit}'
                            : habit.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: YC.ink3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    if (done) {
                      showHabitSheet(context, store, habit);
                    } else {
                      store.checkIn(habit);
                      if (count + 1 >= habit.target) {
                        showToast(
                          context,
                          '「${habit.title}」今天成了，连着 $streak 天。',
                        );
                      }
                    }
                  },
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: done ? fg : bg,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      done
                          ? '✓'
                          : (habit.isCount ? '$count/${habit.target}' : '打卡'),
                      style: TextStyle(
                        fontSize: done ? 18 : (habit.isCount ? 11.5 : 10.5),
                        fontWeight: FontWeight.w600,
                        color: done ? Colors.white : fg,
                      ),
                    ),
                  ),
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

/* ---------------- 本月打卡热力 ---------------- */

class _MonthHeatCard extends StatelessWidget {
  const _MonthHeatCard({required this.store, required this.now});

  final Store store;
  final DateTime now;

  static const _buckets = [0.0, .28, .52, .76, 1.0];

  @override
  Widget build(BuildContext context) {
    final habits = store.habits.where((h) => !h.archived).toList();
    final today = store.today;
    final first = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final lead = (first.weekday + 6) % 7; // 周一 = 0
    final activeDays = <int>{};
    final perDay = <int, int>{};
    var peak = 1;
    for (var d = 1; d <= daysInMonth; d++) {
      final date = DateTime(now.year, now.month, d);
      if (dayKey(date).compareTo(today) > 0) continue;
      var sum = 0;
      for (final h in habits) {
        if (!h.matchesDate(date)) continue;
        sum += h.countOn(dayKey(date));
      }
      perDay[d] = sum;
      if (sum > 0) activeDays.add(d);
      if (sum > peak) peak = sum;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle('本月打卡', trailing: '${activeDays.length} 天'),
        YCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            children: [
              Row(
                children: [
                  for (var w = 0; w < 7; w++)
                    Expanded(
                      child: Center(
                        child: Text(
                          weekCn[(w + 1) % 7],
                          style: TextStyle(fontSize: 9.5, color: YC.ink3),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 7),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var w = 0; w < 7; w++)
                    Expanded(
                      child: Column(
                        children: [
                          for (var d = 1; d <= daysInMonth; d++)
                            if ((d - 1 + lead) % 7 == w)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 5),
                                child: _HeatCell(
                                  day: d,
                                  level: _level(perDay[d] ?? 0, peak),
                                  future:
                                      dayKey(
                                        DateTime(now.year, now.month, d),
                                      ).compareTo(today) >
                                      0,
                                  today: d == now.day,
                                ),
                              ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text('少', style: TextStyle(fontSize: 9.5, color: YC.ink3)),
                  const SizedBox(width: 6),
                  for (var i = 0; i < _buckets.length; i++) ...[
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: _heatColor(i),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  const SizedBox(width: 2),
                  Text('多', style: TextStyle(fontSize: 9.5, color: YC.ink3)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  int _level(int sum, int peak) {
    if (sum <= 0) return 0;
    final r = sum / peak;
    if (r <= .28) return 1;
    if (r <= .52) return 2;
    if (r <= .76) return 3;
    return 4;
  }

  Color _heatColor(int level) => Color.lerp(YC.oat, YC.sageDeep, level / 4)!;
}

class _HeatCell extends StatelessWidget {
  const _HeatCell({
    required this.day,
    required this.level,
    required this.future,
    required this.today,
  });

  final int day;
  final int level;
  final bool future;
  final bool today;

  @override
  Widget build(BuildContext context) {
    // 设计稿：接近正方形的圆角方块，块里带日期数字；
    // 打卡越多底色越深，深底用浅字、浅底用深字。
    final base = future
        ? YC.oat.withValues(alpha: .38)
        : Color.lerp(YC.oat, YC.sageDeep, level / 4)!;
    final deep = !future && level >= 3;
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(10),
          border: today ? Border.all(color: YC.sageDeep, width: 1.6) : null,
        ),
        alignment: Alignment.center,
        child: Text(
          '$day',
          style: TextStyle(
            fontSize: 11,
            fontWeight: today ? FontWeight.w700 : FontWeight.w500,
            color: future
                ? YC.ink3.withValues(alpha: .5)
                : (deep ? YC.card : YC.ink2),
          ),
        ),
      ),
    );
  }
}

/* ---------------- 重复任务一行 ---------------- */

class _RepeatRow extends StatelessWidget {
  const _RepeatRow({
    required this.store,
    required this.def,
    required this.divider,
  });

  final Store store;
  final Task def;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final next = store.nextRepeatDate(def);
    final label = next == null ? '' : dateShort(dayKey(next), store.today);
    return Column(
      children: [
        InkWell(
          onTap: () => showTaskEditor(context, store, task: def),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: YC.toneBlueBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.repeat_rounded,
                    size: 19,
                    color: YC.toneBlueInk,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        def.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${def.repeatLabel}'
                        '${def.time.isEmpty ? '' : ' · ${def.time}'}',
                        style: TextStyle(fontSize: 11, color: YC.ink3),
                      ),
                    ],
                  ),
                ),
                if (label.isNotEmpty)
                  Pill(label, color: YC.toneBlueInk, background: YC.toneBlueBg),
              ],
            ),
          ),
        ),
        if (divider) const DashedDivider(),
      ],
    );
  }
}

/* ---------------- 专注小件 ---------------- */

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return YCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      radius: 15,
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              letterSpacing: -.3,
            ),
          ),
          const SizedBox(height: 3),
          Text(label, style: TextStyle(fontSize: 9.5, color: YC.ink3)),
        ],
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({
    required this.s,
    required this.today,
    required this.divider,
  });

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
                    Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${s.spanText} · ${s.durText}'
                      '${s.date != today ? ' · ${dateShort(s.date, today)}' : ''}',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: YC.ink3,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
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
