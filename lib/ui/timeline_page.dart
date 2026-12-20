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
    this.done = false,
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
  final bool done;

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
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '时间轴',
                    style: TextStyle(
                      fontFamily: YC.serif,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: YC.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${events.length} 条记录 · ${groups.length} 天',
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
                ],
              ),
            ),
            GestureDetector(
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
                  HapticFeedback.selectionClick();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('今天还没有记录，写点什么就会出现在这里'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                }
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: YC.oat,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.today_outlined, size: 13, color: YC.sageDeep),
                    const SizedBox(width: 5),
                    Text(
                      '今天',
                      style: TextStyle(fontSize: 10.5, color: YC.ink2),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _FilterBar(
          kinds: kinds.toList(),
          current: _filter,
          onPick: (k) => setState(() => _filter = k),
        ),
        const SizedBox(height: 6),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: Column(
              children: [
                Icon(Icons.notes_rounded, size: 38, color: YC.muted),
                const SizedBox(height: 10),
                Text('还没有记录', style: TextStyle(fontSize: 13.5, color: YC.ink2)),
                const SizedBox(height: 5),
                Text(
                  '日记、待办和日程会按时间出现在这里。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: YC.ink3, height: 1.5),
                ),
              ],
            ),
          )
        else
          for (final day in days) ..._daySection(context, day, groups[day]!),
      ],
    );
  }

  List<Widget> _daySection(
    BuildContext context,
    String day,
    List<_Event> events,
  ) {
    final parsed = DateTime.tryParse(day);
    final today = dayKey(DateTime.now());
    final yesterday = dayKey(DateTime.now().subtract(const Duration(days: 1)));
    final weekday = parsed == null ? '' : '周${weekCn[parsed.weekday % 7]}';
    final dateLabel = parsed == null
        ? day
        : day == today
        ? '今天 · ${parsed.month}/${parsed.day} $weekday'
        : day == yesterday
        ? '昨天 · ${parsed.month}/${parsed.day} $weekday'
        : '${parsed.month}/${parsed.day} $weekday';

    return [
      Padding(
        key: day == today ? widget.todayKey : null,
        padding: const EdgeInsets.only(top: 16),
        child: CustomPaint(
          painter: _LinePainter(color: YC.ink3.withValues(alpha: .38)),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                children: [
                  const SizedBox(height: 38),
                  for (var i = 0; i < events.length; i++)
                    _eventTile(context, events[i], i),
                ],
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: YC.oat2,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      dateLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: YC.ink2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
    ];
  }

  Widget _eventTile(BuildContext context, _Event e, int index) {
    final bodyOnLeft = index.isEven;
    final isTask = e.kind == '待办' || e.kind == '完成任务';
    final isNote = const {'日记', '碎碎念', '复盘'}.contains(e.kind);

    Widget body() {
      final alignment = bodyOnLeft
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end;
      final textAlign = bodyOnLeft ? TextAlign.left : TextAlign.right;
      return Column(
        crossAxisAlignment: alignment,
        children: [
          if (isTask)
            Row(
              mainAxisAlignment: bodyOnLeft
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (bodyOnLeft) _taskCheck(e.done),
                if (bodyOnLeft) const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    e.title,
                    textAlign: textAlign,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: e.done ? YC.ink3 : YC.ink,
                      decoration: e.done ? TextDecoration.lineThrough : null,
                      height: 1.45,
                    ),
                  ),
                ),
                if (!bodyOnLeft) const SizedBox(width: 6),
                if (!bodyOnLeft) _taskCheck(e.done),
              ],
            )
          else
            Text(
              e.title,
              textAlign: textAlign,
              maxLines: isNote ? 5 : 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: isNote ? 13 : 13.5,
                fontWeight: isNote ? FontWeight.w400 : FontWeight.w500,
                color: YC.ink,
                height: 1.45,
              ),
            ),
          if (e.detail.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              e.detail,
              textAlign: textAlign,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: YC.ink2, height: 1.4),
            ),
          ],
        ],
      );
    }

    Widget timeAndDate() {
      if (e.time.isEmpty) return const SizedBox.shrink();
      final parsed = DateTime.tryParse(e.date);
      final weekday = parsed == null ? '' : ' 周${weekCn[parsed.weekday % 7]}';
      return Column(
        crossAxisAlignment: bodyOnLeft
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Text(
            _clockLabel(e.time),
            style: TextStyle(
              fontSize: 11.5,
              color: YC.orange,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (parsed != null)
            Text(
              '${parsed.month}/${parsed.day}$weekday',
              style: TextStyle(fontSize: 10.5, color: YC.orange),
            ),
        ],
      );
    }

    Widget side({required bool left, required Widget child}) {
      return Expanded(
        child: Padding(
          padding: EdgeInsets.only(left: left ? 1 : 7, right: left ? 7 : 1),
          child: Align(
            alignment: left ? Alignment.topLeft : Alignment.topRight,
            child: child,
          ),
        ),
      );
    }

    final leftContent = bodyOnLeft ? body() : timeAndDate();
    final rightContent = bodyOnLeft ? timeAndDate() : body();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: e.onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                side(left: true, child: leftContent),
                SizedBox(
                  width: 46,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      width: 42,
                      height: 42,
                      margin: const EdgeInsets.only(top: 1),
                      decoration: BoxDecoration(
                        color: e.color,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(e.icon, size: 19, color: YC.card),
                    ),
                  ),
                ),
                side(left: false, child: rightContent),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _taskCheck(bool done) {
    return Padding(
      padding: const EdgeInsets.only(top: 1),
      child: Icon(
        done ? Icons.check_box_outlined : Icons.check_box_outline_blank,
        size: 16,
        color: done ? YC.sageDeep : YC.ink2,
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
      out.add(
        _Event(
          date: key,
          time: time,
          kind: done ? '完成任务' : '待办',
          title: t.title,
          detail: [
            if (!done && t.status == 'dropped') '已放下',
            if (t.note.trim().isNotEmpty) t.note.trim(),
            if (t.tag.isNotEmpty && t.tag != '工作') '#${t.tag}',
          ].join(' · '),
          icon: done
              ? Icons.check_circle_outline
              : Icons.radio_button_unchecked,
          color: done ? YC.sageDeep : YC.tabIdle,
          sort: sort,
          done: done,
          onTap: () => showTaskEditor(context, store, task: t),
        ),
      );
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
      final content = ((log['content'] ?? '') as String).trim();
      final mood = (log['mood'] ?? '') as String;
      out.add(
        _Event(
          date: date,
          time: time,
          kind: label,
          title: content.isEmpty ? '记录了一条$label' : content,
          detail: mood.isNotEmpty ? '心情 $mood' : '',
          icon: icon,
          color: color,
          sort: created?.millisecondsSinceEpoch ?? _daySort(date, time),
          onTap: () => openLifeRecords(context, store, kind: kind!, day: date),
        ),
      );
    }

    // 专注记录
    for (final s in store.sessions) {
      if (!s.done) continue;
      final date = s.date;
      if (date.isEmpty) continue;
      final start = DateTime.fromMillisecondsSinceEpoch(s.startAt);
      final time = hm(start);
      out.add(
        _Event(
          date: date,
          time: time,
          kind: '专注',
          title: s.title.isNotEmpty ? s.title : '专注了 ${s.min} 分钟',
          detail:
              '${s.min} 分钟${s.beat != null && s.beat! > 0 ? ' · 破纪录 ${s.beat} 次' : ''}',
          icon: Icons.center_focus_strong_outlined,
          color: YC.lifeFocusInk,
          sort: s.startAt,
          onTap: widget.onJumpFocus,
        ),
      );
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
      out.add(
        _Event(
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
        ),
      );
    }

    // 记账
    for (final tx in store.ledger.txs) {
      if (!tx.isActive) continue;
      final date = tx.date;
      if (date.isEmpty) continue;
      final sign = tx.type == 'income' || tx.type == 'refund' ? '+' : '';
      out.add(
        _Event(
          date: date,
          time: '',
          kind: tx.typeLabel,
          title: tx.description.isNotEmpty ? tx.description : tx.typeLabel,
          detail: '$sign${formatMinor(tx.amountMinor)}',
          icon: tx.type == 'expense'
              ? Icons.receipt_long_outlined
              : Icons.account_balance_wallet_outlined,
          color: tx.type == 'expense' ? YC.danger : YC.sageDeep,
          sort: _daySort(date, '') + (tx.createdAt > 0 ? 1 : 0),
          onTap: () =>
              showLedgerTxSheet(context, store, type: tx.type, existing: tx),
        ),
      );
    }

    // AI 记忆（按创建时间）
    for (final m in store.memories) {
      final created = DateTime.tryParse(m.createdAt);
      if (created == null) continue;
      out.add(
        _Event(
          date: dayKey(created),
          time: hm(created),
          kind: '记忆',
          title: m.content.length > 60
              ? '${m.content.substring(0, 60)}…'
              : m.content,
          detail: '${m.categoryLabel} · ${m.sourceLabel}',
          icon: Icons.psychology_outlined,
          color: YC.toneApricotInk,
          sort: created.millisecondsSinceEpoch,
          onTap: () => showMemoryEditor(context, store, memory: m),
        ),
      );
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

String _clockLabel(String value) {
  final parts = value.split(':');
  if (parts.length < 2) return value;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return value;
  final period = hour >= 12 ? 'PM' : 'AM';
  final hour12 = hour % 12 == 0 ? 12 : hour % 12;
  return '$hour12:${minute.toString().padLeft(2, '0')} $period';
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
    final x = size.width / 2;
    canvas.drawLine(Offset(x, 12), Offset(x, size.height - 4), paint);
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) => old.color != color;
}
