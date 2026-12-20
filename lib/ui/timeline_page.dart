import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'important_days_page.dart';
import 'life_records_page.dart';
import 'ledger_sheets.dart';
import 'memory_page.dart';
import 'task_editor_sheet.dart';
import 'widgets.dart';

/// 一条时间线上的事件。
class _Event {
  _Event({
    required this.date,
    required this.time,
    required this.kind,
    required this.title,
    required this.detail,
    required this.icon,
    required this.color,
    this.sort = 0,
    this.onTap,
  });

  /// YYYY-MM-DD
  final String date;

  /// HH:mm，可为空
  final String time;
  final String kind;
  final String title;
  final String detail;
  final IconData icon;
  final Color color;

  /// 同一天内排序用（毫秒），越大越靠前
  final int sort;

  /// 点击跳转到原始记录
  final VoidCallback? onTap;
}

/// 一条竖轴把日记、待办、日程、专注、日子、记账等全部串起来。
/// 参考 Pendo 的 Timeline：往下滚就是过去的日子。
class TimelinePage extends StatefulWidget {
  const TimelinePage({
    super.key,
    required this.store,
    required this.todayKey,
    required this.onJumpFocus,
  });

  final Store store;

  /// 挂在「今天」日期头上的 key，供「回到今天」滚动定位
  final GlobalKey todayKey;

  /// 跳到成长页「专注」标签的回调
  final VoidCallback onJumpFocus;

  @override
  State<TimelinePage> createState() => _TimelinePageState();
}

const _allKinds = '全部';

class _TimelinePageState extends State<TimelinePage> {
  String _filter = _allKinds;

  @override
  Widget build(BuildContext context) {
    final events = _collect(context, widget.store);
    final kinds = <String>{_allKinds};
    for (final e in events) {
      kinds.add(e.kind);
    }
    final shown = _filter == _allKinds
        ? events
        : events.where((e) => e.kind == _filter).toList();

    // 按日期分组
    final groups = <String, List<_Event>>{};
    for (final e in shown) {
      (groups[e.date] ??= []).add(e);
    }
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final key in days) {
      groups[key]!.sort((a, b) => b.sort.compareTo(a.sort));
    }

    return ListView(
      // 嵌在成长页的 ListView 里：自身不滚动，跟随外层，避免嵌套滚动冲突
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
      children: [
        _Intro(count: events.length, dayCount: groups.length),
        const SizedBox(height: 10),
        _BackToTodayBar(
          onTap: () {
            final ctx = widget.todayKey.currentContext;
            if (ctx != null) {
              Scrollable.ensureVisible(
                ctx,
                alignment: 0.12,
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
              );
            } else {
              // 今天还没有记录，提示一下
              HapticFeedback.selectionClick();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('今天还是空的，写点什么就会出现在这里'),
                  duration: Duration(seconds: 2),
                ),
              );
            }
          },
        ),
        const SizedBox(height: 10),
        _FilterBar(
          kinds: kinds.toList(),
          current: _filter,
          onPick: (k) => setState(() => _filter = k),
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 60),
            child: Column(
              children: [
                Icon(Icons.timeline_rounded, size: 44, color: YC.muted),
                const SizedBox(height: 12),
                Text('时间线还是空的', style: TextStyle(fontSize: 14, color: YC.ink2)),
                const SizedBox(height: 6),
                Text(
                  '写下日记、完成任务或记一笔账，\n它们会自动出现在这一天里。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: YC.ink3, height: 1.6),
                ),
              ],
            ),
          )
        else
          for (final day in days) ..._daySection(context, day, groups[day]!),
      ],
    );
  }

  List<Widget> _daySection(BuildContext context, String day, List<_Event> events) {
    final parsed = DateTime.tryParse(day);
    final today = dayKey(DateTime.now());
    final yesterday = dayKey(DateTime.now().subtract(const Duration(days: 1)));
    final label = parsed == null
        ? day
        : day == today
            ? '今天'
            : day == yesterday
                ? '昨天'
                : '${parsed.month}月${parsed.day}日 · 星期${weekCn[parsed.weekday % 7]}';

    return [
      Padding(
        key: day == today ? widget.todayKey : null,
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: YC.serif,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: YC.ink,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${events.length} 件',
              style: TextStyle(fontSize: 11, color: YC.ink3),
            ),
          ],
        ),
      ),
      // 竖线 + 事件
      CustomPaint(
        painter: _LinePainter(color: YC.line),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final e in events) _eventTile(context, e),
          ],
        ),
      ),
    ];
  }

  Widget _eventTile(BuildContext context, _Event e) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(30, 0, 0, 10),
      child: Stack(
        children: [
          // 轴上的圆点
          Positioned(
            left: -34.5,
            top: 18,
            child: Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: e.color,
                shape: BoxShape.circle,
                border: Border.all(color: YC.cream, width: 2.5),
              ),
            ),
          ),
          YCard(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
            radius: YC.rMd,
            onTap: e.onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(e.icon, size: 14, color: e.color),
                    const SizedBox(width: 6),
                    Text(
                      e.kind,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: e.color,
                      ),
                    ),
                    const Spacer(),
                    if (e.time.isNotEmpty)
                      Text(
                        e.time,
                        style: TextStyle(
                          fontSize: 11,
                          color: YC.ink3,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  e.title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: YC.ink,
                    height: 1.35,
                  ),
                ),
                if (e.detail.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    e.detail,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: YC.ink2,
                      height: 1.5,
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

  List<_Event> _collect(BuildContext context, Store store) {
    final out = <_Event>[];

    // 任务（完成 / 放下 也算，按完成时间或日期）
    for (final t in store.tasks) {
      if (t.isRepeatDef) continue;
      String? key;
      String time = t.time;
      int sort = 0;
      if (t.done && t.doneAt != null) {
        final dt = DateTime.tryParse(t.doneAt!);
        if (dt != null) {
          key = dayKey(dt);
          time = hm(dt);
          sort = dt.millisecondsSinceEpoch;
        }
      }
      key ??= t.date;
      if (key.isEmpty) continue;
      sort = sort == 0 ? _daySort(key, time) : sort;
      final done = t.done;
      out.add(_Event(
        date: key,
        time: time,
        kind: done ? '完成任务' : '待办',
        title: t.title,
        detail: [
          if (!done && t.status == 'dropped') '已放下',
          if (t.note.trim().isNotEmpty) t.note.trim(),
          if (t.tag.isNotEmpty && t.tag != '工作') '#${t.tag}',
        ].join(' · '),
        icon: done ? Icons.check_circle_outline : Icons.radio_button_unchecked,
        color: done ? YC.sageDeep : YC.tabIdle,
        sort: sort,
        onTap: () => showTaskEditor(context, store, task: t),
      ));
    }

    // 生活记录：日记 / 碎碎念 / 复盘
    for (final log in store.logs) {
      final kind = log['kind'] as String?;
      if (kind != 'diary' && kind != 'memo' && kind != 'review') continue;
      final date = (log['date'] ?? '') as String;
      if (date.isEmpty) continue;
      final created = DateTime.tryParse((log['createdAt'] ?? '') as String);
      final time = created != null ? hm(created) : '';
      final label = switch (kind) {
        'diary' => '日记',
        'memo' => '碎碎念',
        _ => '复盘',
      };
      final color = switch (kind) {
        'diary' => YC.amber,
        'memo' => YC.lifeMemoInk,
        _ => YC.toneBlueInk,
      };
      final icon = switch (kind) {
        'diary' => Icons.book_outlined,
        'memo' => Icons.auto_stories_outlined,
        _ => Icons.insights_outlined,
      };
      final content = (log['content'] ?? '') as String;
      final mood = (log['mood'] ?? '') as String;
      out.add(_Event(
        date: date,
        time: time,
        kind: label,
        title: content.length > 60 ? '${content.substring(0, 60)}…' : content,
        detail: [
          if (mood.isNotEmpty) '心情 $mood',
          if (content.length > 60) content,
        ].join(' · '),
        icon: icon,
        color: color,
        sort: created?.millisecondsSinceEpoch ?? _daySort(date, time),
        onTap: () => openLifeRecords(context, store, kind: kind!, day: date),
      ));
    }

    // 专注记录
    for (final s in store.sessions) {
      if (!s.done) continue;
      final date = s.date;
      if (date.isEmpty) continue;
      final start = DateTime.fromMillisecondsSinceEpoch(s.startAt);
      final time = hm(start);
      out.add(_Event(
        date: date,
        time: time,
        kind: '专注',
        title: s.title.isNotEmpty ? s.title : '专注了 ${s.min} 分钟',
        detail: '${s.min} 分钟${s.beat != null && s.beat! > 0 ? ' · 破纪录 ${s.beat} 次' : ''}',
        icon: Icons.center_focus_strong_outlined,
        color: YC.lifeFocusInk,
        sort: s.startAt,
        onTap: widget.onJumpFocus,
      ));
    }

    // 重要的日子（按原始日期放在时间线上）
    for (final d in store.importantDays) {
      final date = d.date;
      if (date.isEmpty) continue;
      final label = switch (d.kind) {
        'birthday' => '生日',
        'anniversary' => '纪念日',
        _ => '重要日子',
      };
      out.add(_Event(
        date: date,
        time: '',
        kind: label,
        title: d.title,
        detail: [
          d.calendarLabel,
          d.repeatLabel,
          if (d.note.trim().isNotEmpty) d.note.trim(),
        ].join(' · '),
        icon: Icons.cake_outlined,
        color: YC.apricot,
        sort: _daySort(date, '00:00'),
        onTap: () => showImportantDayEditor(context, store, day: d),
      ));
    }

    // 记账
    for (final tx in store.ledger.txs) {
      if (!tx.isActive) continue;
      final date = tx.date;
      if (date.isEmpty) continue;
      final sign = tx.type == 'income' || tx.type == 'refund' ? '+' : '';
      out.add(_Event(
        date: date,
        time: '',
        kind: tx.typeLabel,
        title: tx.description.isNotEmpty ? tx.description : tx.typeLabel,
        detail: '$sign${formatMinor(tx.amountMinor)}',
        icon: tx.type == 'expense' ? Icons.receipt_long_outlined : Icons.account_balance_wallet_outlined,
        color: tx.type == 'expense' ? YC.danger : YC.sageDeep,
        sort: _daySort(date, '') + (tx.createdAt > 0 ? 1 : 0),
        onTap: () => showLedgerTxSheet(context, store, type: tx.type, existing: tx),
      ));
    }

    // AI 记忆（按创建时间）
    for (final m in store.memories) {
      final created = DateTime.tryParse(m.createdAt);
      if (created == null) continue;
      out.add(_Event(
        date: dayKey(created),
        time: hm(created),
        kind: '记忆',
        title: m.content.length > 60 ? '${m.content.substring(0, 60)}…' : m.content,
        detail: '${m.categoryLabel} · ${m.sourceLabel}',
        icon: Icons.psychology_outlined,
        color: YC.toneApricotInk,
        sort: created.millisecondsSinceEpoch,
        onTap: () => showMemoryEditor(context, store, memory: m),
      ));
    }

    return out;
  }
}

int _daySort(String date, String time) {
  final d = DateTime.tryParse(date);
  if (d == null) return 0;
  final parts = time.split(':');
  final h = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return DateTime(d.year, d.month, d.day, h, m).millisecondsSinceEpoch;
}

/* ---------------- 顶部说明 ---------------- */

class _Intro extends StatelessWidget {
  const _Intro({required this.count, required this.dayCount});

  final int count;
  final int dayCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: YC.heroGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(YC.rXl),
        border: Border.all(color: YC.heroBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '时间线',
                  style: TextStyle(
                    fontFamily: YC.serif,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: YC.heroInk,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '所有做过的事，都留在这条轴上。',
                  style: TextStyle(fontSize: 11.5, color: YC.ink2, height: 1.5),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$count',
                style: TextStyle(
                  fontFamily: YC.serif,
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  color: YC.sageDeep,
                  height: 1,
                ),
              ),
              const SizedBox(height: 4),
              Text('件事 · $dayCount 天', style: TextStyle(fontSize: 10.5, color: YC.ink3)),
            ],
          ),
        ],
      ),
    );
  }
}

/* ---------------- 回到今天 ---------------- */

class _BackToTodayBar extends StatelessWidget {
  const _BackToTodayBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: YC.card,
          borderRadius: BorderRadius.circular(YC.rMd),
          border: Border.all(color: YC.line),
        ),
        child: Row(
          children: [
            Icon(Icons.today_outlined, size: 15, color: YC.sageDeep),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '回到今天',
                style: TextStyle(fontSize: 12.5, color: YC.ink2),
              ),
            ),
            Text('跳到最近的一天', style: TextStyle(fontSize: 10.5, color: YC.ink3)),
            const SizedBox(width: 2),
            Icon(Icons.arrow_forward_ios, size: 12, color: YC.ink3),
          ],
        ),
      ),
    );
  }
}

/* ---------------- 筛选条 ---------------- */

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.kinds,
    required this.current,
    required this.onPick,
  });

  final List<String> kinds;
  final String current;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: kinds.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final k = kinds[i];
          final on = k == current;
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onPick(k);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              decoration: BoxDecoration(
                color: on ? YC.sageDeep : YC.card,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: on ? YC.sageDeep : YC.line),
              ),
              child: Text(
                k,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: on ? FontWeight.w600 : FontWeight.normal,
                  color: on ? Colors.white : YC.ink2,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/* ---------------- 时间轴竖线 ---------------- */

class _LinePainter extends CustomPainter {
  const _LinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(9, 0),
      Offset(9, size.height - 8),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) => old.color != color;
}
