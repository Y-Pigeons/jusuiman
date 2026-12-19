import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'all_tasks_page.dart';
import 'cat.dart';
import 'habit_sheet.dart';
import 'important_days_page.dart';
import 'ledger_page.dart';
import 'life_records_page.dart';
import 'migrate_sheet.dart';
import 'task_editor_sheet.dart';
import 'task_row.dart';
import 'task_sheet.dart';
import 'weekly_summary.dart';
import 'widgets.dart';

class TodayPage extends StatelessWidget {
  const TodayPage({
    super.key,
    required this.store,
    required this.onFocus,
    required this.onOpenAi,
    required this.onGoSchedule,
    required this.onGoGrowth,
  });

  final Store store;
  final void Function(Task? task) onFocus;
  final VoidCallback onOpenAi;
  final VoidCallback onGoSchedule;
  final VoidCallback onGoGrowth;

  @override
  Widget build(BuildContext context) {
    final open = store.openTasks;
    final scope = store.scopeTasks;
    final done = scope.where((t) => t.done).length;
    final total = scope.length;
    final pct = total == 0 ? 0 : (done / total * 100).round();
    final todaySessions = store.sessionsOn(store.today);
    final todayMin = todaySessions.fold(0, (a, s) => a + s.min);
    final carried = store.carriedTasks;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          _TopBar(onOpenAi: onOpenAi),
          const SizedBox(height: 14),
          _Hero(
            task: open.isEmpty ? null : open.first,
            onStart: () => onFocus(open.isEmpty ? null : open.first),
            onTalk: onOpenAi,
          ),
          const SizedBox(height: 16),
          _ProgressCard(
            done: done,
            total: total,
            pct: pct,
            focusMin: todayMin,
            sessions: todaySessions,
          ),
          const SizedBox(height: 12),
          ImportantDayBanner(store: store),
          WeeklySummaryCard(store: store),
          SectionTitle(
            '今天要做',
            trailing: '$total 件 · 全部 ›',
            onTrailing: () => _openAllTasks(context, store),
          ),
          _TaskList(
            store: store,
            open: open,
            carried: carried,
            onFocus: onFocus,
          ),
          if (store.habitsForToday.isNotEmpty) ...[
            SectionTitle('今日习惯', trailing: '去打卡 ›', onTrailing: onGoGrowth),
            _HabitMini(store: store),
          ],
          SectionTitle('快捷'),
          _QuickGrid(
            onNewTask: () => showTaskEditor(context, store),
            onFocus: () => onFocus(null),
            onLedger: () => startLedgerEntry(context, store),
            onMemo: () => openLifeRecords(
              context,
              store,
              kind: 'memo',
              startCompose: true,
            ),
          ),
          SectionTitle('今日专注', trailing: '成长 ›', onTrailing: onGoGrowth),
          _DayFocusMini(store: store, sessions: todaySessions),
          Padding(
            padding: EdgeInsets.only(top: 18),
            child: Center(
              child: Text('橘岁满 · 数据仅存于本机',
                  style: TextStyle(fontSize: 10, color: YC.ink3, letterSpacing: .4)),
            ),
          ),
        ],
      ),
    );
  }

  void _openAllTasks(BuildContext context, Store store) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AllTasksPage(store: store, onFocus: onFocus),
      ),
    );
  }
}

/* ---------------- 顶部 ---------------- */

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onOpenAi});

  final VoidCallback onOpenAi;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(cnDate(DateTime.now()),
                  style: TextStyle(
                      fontSize: 11.5, color: YC.ink3, letterSpacing: .9)),
              const SizedBox(height: 6),
              const Text('今天也慢慢来',
                  style: TextStyle(
                      fontFamily: YC.serif,
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                      letterSpacing: -.2)),
            ],
          ),
        ),
        GestureDetector(
          onTap: onOpenAi,
          behavior: HitTestBehavior.opaque,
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
    );
  }
}

/* ---------------- 橘岁满的今日一句 ---------------- */

class _Hero extends StatelessWidget {
  const _Hero({required this.task, required this.onStart, required this.onTalk});

  final Task? task;
  final VoidCallback onStart;
  final VoidCallback onTalk;

  @override
  Widget build(BuildContext context) {
    final t = task;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(YC.rXl),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: YC.heroGradient,
          stops: const [0, .55, 1],
        ),
        border: Border.all(color: YC.heroBorder),
        boxShadow: [
          BoxShadow(color: YC.accentShadow, blurRadius: 30, offset: const Offset(0, 14), spreadRadius: -24),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(YC.rXl),
        child: Stack(
          children: [
            // 右上角那团暖光
            Positioned(
              right: -52,
              top: -78,
              child: Container(
                width: 170,
                height: 170,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0x29EFA45E), Color(0x00EFA45E)],
                    stops: [0, .68],
                  ),
                ),
              ),
            ),
            // 右下角的猫
            Positioned(
              right: -8,
              bottom: -10,
              child: Transform.rotate(
                angle: -4 * 3.1415926 / 180,
                child: Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: YC.catBorder, width: 3),
                    boxShadow: [
                      BoxShadow(
                          color: YC.photoShadow, blurRadius: 24, offset: const Offset(0, 12)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(27),
                    child: Image.asset(catIcon, fit: BoxFit.cover, gaplessPlayback: true),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(17, 15, 16, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFF8FB884),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Color(0x2E8FB884), blurRadius: 0, spreadRadius: 3),
                          ],
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text('橘岁满',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: .5,
                              color: YC.sageDeep)),
                      const SizedBox(width: 7),
                      Text('在线 · 正在看你今天',
                          style: TextStyle(fontSize: 10.5, color: YC.ink3)),
                    ],
                  ),
                  const SizedBox(height: 9),
                  SizedBox(
                    width: 206,
                    child: t == null
                        ? Text.rich(
                            TextSpan(
                              style: TextStyle(
                                  fontSize: 14.5, height: 1.8, color: YC.heroInk),
                              children: [
                                TextSpan(text: '今天清空了。\n'),
                                TextSpan(
                                    text: '剩下的时间',
                                    style: TextStyle(fontWeight: FontWeight.w600)),
                                TextSpan(text: '是你自己的。'),
                              ],
                            ),
                          )
                        : Text.rich(
                            TextSpan(
                              style: TextStyle(
                                  fontSize: 14.5, height: 1.8, color: YC.heroInk),
                              children: [
                                TextSpan(
                                  text: t.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.underline,
                                    decorationColor: Color(0xFFD8C9A8),
                                    decorationThickness: 2,
                                  ),
                                ),
                                TextSpan(
                                  text: t.time.isNotEmpty ? ' · ${t.time}' : ' · 今天',
                                ),
                                const TextSpan(text: '\n先做最小的那一步。\n本猫陪你 '),
                                TextSpan(
                                  text: '${t.dur}',
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                                const TextSpan(text: ' 分钟。'),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 11),
                  Row(
                    children: [
                      _HeroChip(
                        text: t == null ? '歇一会儿' : '开始 ${t.dur} 分钟',
                        onTap: onStart,
                      ),
                      const SizedBox(width: 8),
                      _HeroChip(text: '和我说说', onTap: onTalk),
                    ],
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

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: YC.heroChipBg,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: YC.heroChipBorder),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 11.5, fontWeight: FontWeight.w500, color: YC.sageDeep)),
      ),
    );
  }
}

/* ---------------- 完成进度 ---------------- */

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.done,
    required this.total,
    required this.pct,
    required this.focusMin,
    required this.sessions,
  });

  final int done;
  final int total;
  final int pct;
  final int focusMin;
  final List<FocusSession> sessions;

  String get _focusLine {
    if (sessions.isEmpty) return '今天还没专注 · 现在开始也行';
    final best = sessions.reduce((a, b) => a.min >= b.min ? a : b);
    final h = int.tryParse(best.start.split(':').first) ?? 9;
    final when = h < 12 ? '上午' : (h < 18 ? '下午' : '晚上');
    return '专注 ${mDur(focusMin)} · 最长的一段在$when';
  }

  @override
  Widget build(BuildContext context) {
    return YCard(
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 16),
      child: Row(
        children: [
          RingProgress(
            size: 72,
            progress: pct / 100,
            stroke: 6.5,
            color: YC.sage,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$pct%',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -.3)),
                Text('今日',
                    style: TextStyle(fontSize: 8.5, color: YC.ink3, letterSpacing: .6)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('已完成 $done / $total 件',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 5),
                Text(_focusLine,
                    style: TextStyle(fontSize: 11.5, color: YC.ink3, height: 1.7)),
                const SizedBox(height: 9),
                Row(
                  children: [
                    for (var i = 0; i < total; i++)
                      Expanded(
                        child: Container(
                          height: 5,
                          margin: EdgeInsets.only(right: i == total - 1 ? 0 : 4),
                          decoration: BoxDecoration(
                            color: i < done ? YC.sage : YC.oat,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* ---------------- 任务列表 ---------------- */

class _TaskList extends StatelessWidget {
  const _TaskList({
    required this.store,
    required this.open,
    required this.carried,
    required this.onFocus,
  });

  final Store store;
  final List<Task> open;
  final List<Task> carried;
  final void Function(Task? task) onFocus;

  @override
  Widget build(BuildContext context) {
    final doneAll = store.doneTasks;
    final rows = [...open.take(4), ...doneAll.where((t) => t.review.isNotEmpty)]
      ..sort((a, b) => (a.time.isEmpty ? '99:99' : a.time)
          .compareTo(b.time.isEmpty ? '99:99' : b.time));

    // 和网页版 renderHome 一样：一行汇总已完成，一行提示之前留下的
    final names = doneAll.where((t) => !rows.contains(t)).map((t) => t.title).toList();
    final doneHint = doneAll.isEmpty
        ? '还没开始，慢慢来'
        : '已完成 ${doneAll.length} 件${names.isEmpty ? '' : ' · ${names.join('、')}'}';

    return YCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
      child: Column(
        children: [
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: EmptyLine('今天的都做完了。剩下的时间是你的。'),
            ),
          for (var i = 0; i < rows.length; i++)
            TaskRow(
              store: store,
              task: rows[i],
              showDivider: i != rows.length - 1,
              onTap: () => showTaskSheet(
                context,
                store,
                rows[i],
                onFocus: onFocus,
              ),
            ),
          GestureDetector(
            onTap: () => showTaskEditor(context, store),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.add_rounded, size: 15, color: YC.sageDeep),
                  SizedBox(width: 5),
                  Text(
                    '添加一件事',
                    style: TextStyle(fontSize: 12, color: YC.sageDeep),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Column(
              children: [
                const DashedDivider(),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        doneHint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: YC.ink3),
                      ),
                    ),
                  ],
                ),
                if (carried.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: () => showMigrateSheet(context, store),
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '有 ${carried.length} 件是之前留下的',
                            style: TextStyle(fontSize: 10.5, color: YC.ink3),
                          ),
                        ),
                        Text('去看看 ›',
                            style: TextStyle(fontSize: 10.5, color: YC.sageDeep)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* ---------------- 快捷 ---------------- */

class _QuickGrid extends StatelessWidget {
  const _QuickGrid({
    required this.onNewTask,
    required this.onFocus,
    required this.onLedger,
    required this.onMemo,
  });

  final VoidCallback onNewTask;
  final VoidCallback onFocus;
  final VoidCallback onLedger;
  final VoidCallback onMemo;

  @override
  Widget build(BuildContext context) {
    final items = <_QuickItem>[
      _QuickItem('新建任务', Icons.add_rounded, null, onNewTask),
      _QuickItem('开始专注', Icons.timer_outlined, YC.sageSoft, onFocus),
      _QuickItem('记一笔', Icons.receipt_long_outlined, YC.apricotSoft, onLedger),
      _QuickItem('碎碎念', Icons.chat_bubble_outline_rounded, null, onMemo),
    ];
    return Row(
      children: [
        for (final it in items)
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                it.onTap();
              },
              behavior: HitTestBehavior.opaque,
              child: Column(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: it.background ?? YC.card,
                      borderRadius: BorderRadius.circular(17),
                      border: it.background == null
                          ? Border.all(color: YC.line)
                          : null,
                      boxShadow: YC.shadowSoft,
                    ),
                    child: Icon(it.icon,
                        size: 22,
                        color: it.background == YC.apricotSoft
                            ? YC.toneApricotInk
                            : YC.sageDeep),
                  ),
                  const SizedBox(height: 7),
                  Text(it.label,
                      style: TextStyle(fontSize: 10.5, color: YC.ink2)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _QuickItem {
  _QuickItem(this.label, this.icon, this.background, this.onTap);
  final String label;
  final IconData icon;
  final Color? background;
  final VoidCallback onTap;
}

/* ---------------- 今日习惯 ---------------- */

class _HabitMini extends StatelessWidget {
  const _HabitMini({required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    final habits = store.habitsForToday;
    return SizedBox(
      height: 120,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: habits.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) =>
            _HabitMiniCard(store: store, habit: habits[i]),
      ),
    );
  }
}

class _HabitMiniCard extends StatelessWidget {
  const _HabitMiniCard({required this.store, required this.habit});

  final Store store;
  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = habitTone(habit.tone);
    final count = habit.countOn(store.today);
    final done = count >= habit.target;
    final ratio = habit.target <= 0 ? 0.0 : count / habit.target;
    final streak = store.habitStreak(habit);

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        if (done) {
          showHabitSheet(context, store, habit);
        } else {
          store.checkIn(habit);
          if (count + 1 >= habit.target) {
            showToast(context, '「${habit.title}」今天成了。');
          }
        }
      },
      child: Container(
        width: 132,
        padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
        decoration: BoxDecoration(
          color: YC.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: YC.line),
          boxShadow: YC.shadowSoft,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(habit.emoji, style: const TextStyle(fontSize: 20)),
                const Spacer(),
                Text(
                  done ? '✓' : (habit.isCount ? '$count/${habit.target}' : '打卡'),
                  style: TextStyle(
                    fontSize: done ? 15 : 11.5,
                    fontWeight: FontWeight.w600,
                    color: done ? fg : YC.ink3,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              habit.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Container(
                height: 5,
                color: bg,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: ratio.clamp(0.0, 1.0),
                  child: Container(color: fg),
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              done ? '今天成了' : (streak > 0 ? '连续 $streak 天' : '今天还没打'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, color: YC.ink3),
            ),
          ],
        ),
      ),
    );
  }
}

/* ---------------- 今日专注小卡 ---------------- */

class _DayFocusMini extends StatelessWidget {
  const _DayFocusMini({required this.store, required this.sessions});

  final Store store;
  final List<FocusSession> sessions;

  @override
  Widget build(BuildContext context) {
    if (sessions.isEmpty) {
      return const YCard(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: EmptyLine('还没开始。点「开始 25 分钟」，本猫给你记着。'),
      );
    }
    return YCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < sessions.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sessions[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                        const SizedBox(height: 3),
                        Text('${sessions[i].spanText} · ${sessions[i].durText}',
                            style: TextStyle(fontSize: 10.5, color: YC.ink3)),
                      ],
                    ),
                  ),
                  Pill(
                    sessions[i].running ? '进行中' : (sessions[i].done ? '完成' : '中断'),
                    color: (sessions[i].running || sessions[i].done) ? YC.sageDeep : YC.ink2,
                    background: (sessions[i].running || sessions[i].done) ? YC.sageSoft : YC.oat,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
