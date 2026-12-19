import 'package:flutter/material.dart';

import '../data/extras.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/lunar.dart';
import '../util/time.dart';
import 'growth_extra.dart';
import 'widgets.dart';

/* ------------------------------------------------------------------ *
 * 重要的日子：生日 / 纪念日 / 约定
 * ------------------------------------------------------------------ */

Future<void> openImportantDays(BuildContext context, Store store) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => ImportantDaysPage(store: store)),
  );
}

class ImportantDaysPage extends StatelessWidget {
  const ImportantDaysPage({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YC.cream,
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            final upcoming = store.upcomingImportantDays();
            final next = upcoming.isEmpty ? null : upcoming.first;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              children: [
                SubHeader(title: '重要的日子', kicker: '生日 / 纪念日 / 约定'),
                const SizedBox(height: 14),
                if (next != null)
                  _NextDayCard(store: store, entry: next)
                else
                  YCard(
                    padding: const EdgeInsets.fromLTRB(18, 24, 18, 24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.cake_outlined,
                          size: 30,
                          color: YC.sage,
                        ),
                        const SizedBox(height: 10),
                        EmptyLine('还没有记下重要的日子。生日、纪念日都可以先放进来。'),
                        const SizedBox(height: 10),
                        YButton(
                          text: '添加第一个日子',
                          icon: Icons.add_rounded,
                          onTap: () => showImportantDayEditor(context, store),
                        ),
                      ],
                    ),
                  ),
                SectionTitle('接下来', trailing: upcoming.isEmpty ? null : '${upcoming.length} 个'),
                YCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  child: upcoming.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: EmptyLine('添加后会按天数排在这里。'),
                        )
                      : Column(
                          children: [
                            for (var i = 0; i < upcoming.length; i++)
                              _DayRow(
                                entry: upcoming[i],
                                divider: i != upcoming.length - 1,
                                onTap: () => showImportantDayEditor(
                                  context,
                                  store,
                                  day: upcoming[i].day,
                                ),
                              ),
                          ],
                        ),
                ),
                SectionTitle(
                  '全部',
                  trailing: '＋ 添加',
                  onTrailing: () => showImportantDayEditor(context, store),
                ),
                YCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  child: store.importantDays.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: EmptyLine('点右上角「＋ 添加」记一个。'),
                        )
                      : Column(
                          children: [
                            for (var i = 0; i < store.importantDays.length; i++)
                              _EditRow(
                                day: store.importantDays[i],
                                divider: i != store.importantDays.length - 1,
                                onTap: () => showImportantDayEditor(
                                  context,
                                  store,
                                  day: store.importantDays[i],
                                ),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 14),
                Center(
                  child: Text(
                    '公历、农历自动换算；提前提醒天数可以自己改',
                    style: TextStyle(fontSize: 10, color: YC.ink3),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NextDayCard extends StatelessWidget {
  const _NextDayCard({required this.store, required this.entry});

  final Store store;
  final ({ImportantDay day, DateTime next, int days}) entry;

  @override
  Widget build(BuildContext context) {
    final day = entry.day;
    final next = entry.next;
    final lunar = lunarLabelOf(next);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(YC.rXl),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [YC.card, YC.apricotSoft.withValues(alpha: .7)],
        ),
        border: Border.all(color: YC.heroBorder),
        boxShadow: [
          BoxShadow(
            color: YC.accentShadow,
            blurRadius: 26,
            offset: const Offset(0, 12),
            spreadRadius: -22,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '下 一 个',
            style: TextStyle(
              fontSize: 10,
              color: YC.ink3,
              letterSpacing: 2.2,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            day.title,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${next.month} 月 ${next.day} 日${lunar.isEmpty ? '' : ' · $lunar'} · ${day.repeatLabel} · ${day.kindLabel}',
            style: TextStyle(fontSize: 11.5, color: YC.ink2),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                entry.days == 0 ? '就是' : '${entry.days}',
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w300,
                  letterSpacing: -1,
                  color: YC.ink,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                entry.days == 0 ? '今天' : '天后',
                style: TextStyle(fontSize: 12, color: YC.ink2),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            day.remindDays > 0
                ? '提前 ${day.remindDays} 天提醒 · ${day.remindDays == entry.days ? '就是今天开始留意' : '离提醒还有 ${(entry.days - day.remindDays).clamp(0, 999)} 天'}'
                : '当天提醒 · ${entry.days <= 0 ? '今天就是正日子' : '那天会在这里亮起来'}',
            style: TextStyle(fontSize: 10.5, color: YC.ink3),
          ),
          if (day.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              day.note,
              style: TextStyle(fontSize: 11.5, color: YC.ink2, height: 1.6),
            ),
          ],
        ],
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.entry,
    required this.divider,
    required this.onTap,
  });

  final ({ImportantDay day, DateTime next, int days}) entry;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final day = entry.day;
    final urgent = entry.days <= day.remindDays;
    final lunar = lunarLabelOf(entry.next);
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: YC.lifeDiaryBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    day.kind == 'birthday'
                        ? Icons.cake_outlined
                        : (day.kind == 'anniversary'
                            ? Icons.favorite_border_rounded
                            : Icons.event_available_outlined),
                    size: 19,
                    color: YC.lifeDateInk,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        day.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${entry.next.month} 月 ${entry.next.day} 日${lunar.isEmpty ? '' : ' · $lunar'} · ${day.repeatLabel}'
                        '${day.remindDays > 0 ? ' · 提前 ${day.remindDays} 天' : ''}',
                        style: TextStyle(fontSize: 10.5, color: YC.ink3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Pill(
                  entry.days == 0
                      ? '今天'
                      : (entry.days == 1 ? '明天' : '${entry.days} 天'),
                  color: urgent ? YC.toneApricotInk : YC.ink2,
                  background: urgent ? YC.orangeSoft : YC.oat,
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

class _EditRow extends StatelessWidget {
  const _EditRow({
    required this.day,
    required this.divider,
    required this.onTap,
  });

  final ImportantDay day;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final next = day.nextOccurrence(now);
    final past =
        next == null || (day.repeat == 'once' && next.isBefore(today));
    String mainDate;
    if (day.calendar == 'lunar') {
      final origin = DateTime.tryParse(day.date);
      final lunar = origin == null ? null : solarToLunar(origin);
      mainDate = lunar?.label ?? dayMonthCn(day.date);
    } else {
      mainDate = dayMonthCn(day.date);
    }
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        day.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '$mainDate · ${day.repeatLabel} · ${day.kindLabel}'
                        '${past ? ' · 已过去' : ''}',
                        style: TextStyle(fontSize: 10.5, color: YC.ink3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.edit_outlined, size: 16, color: YC.ink3),
              ],
            ),
          ),
        ),
        if (divider) const DashedDivider(),
      ],
    );
  }
}

/// 今天页的小提示：只有到了提前提醒范围内才出现。
class ImportantDayBanner extends StatelessWidget {
  const ImportantDayBanner({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    final list = store.upcomingImportantDays(withinDays: 30);
    final hit = list.where((e) => e.days <= e.day.remindDays).toList();
    if (hit.isEmpty) return const SizedBox.shrink();
    final first = hit.first;
    final text = first.days == 0
        ? '今天就是「${first.day.title}」，别忘了说一句。'
        : (first.days == 1
            ? '明天是「${first.day.title}」，今天可以先准备一下。'
            : '还有 ${first.days} 天是「${first.day.title}」，提前记一下。');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: YCard(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        onTap: () => openImportantDays(context, store),
        child: Row(
          children: [
            Icon(Icons.cake_outlined, size: 17, color: YC.lifeDateInk),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 11.5, color: YC.ink2, height: 1.5),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '看看 ›',
              style: TextStyle(fontSize: 10.5, color: YC.sageDeep),
            ),
          ],
        ),
      ),
    );
  }
}

/* ---------------- 新建 / 编辑弹层 ---------------- */

Future<void> showImportantDayEditor(
  BuildContext context,
  Store store, {
  ImportantDay? day,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _ImportantDaySheet(store: store, day: day),
  );
}

class _ImportantDaySheet extends StatefulWidget {
  const _ImportantDaySheet({required this.store, this.day});

  final Store store;
  final ImportantDay? day;

  @override
  State<_ImportantDaySheet> createState() => _ImportantDaySheetState();
}

class _ImportantDaySheetState extends State<_ImportantDaySheet> {
  late final TextEditingController _title;
  late final TextEditingController _note;
  late String _date;
  late String _kind;
  late String _calendar;
  late String _repeat;
  late int _remindDays;

  bool get _editing => widget.day != null;

  @override
  void initState() {
    super.initState();
    final d = widget.day;
    _title = TextEditingController(text: d?.title ?? '');
    _note = TextEditingController(text: d?.note ?? '');
    _date = d?.date ?? dayKeyOffset(7);
    _kind = d?.kind ?? 'birthday';
    _calendar = d?.calendar ?? 'solar';
    _repeat = d?.repeat ?? 'yearly';
    _remindDays = d?.remindDays ?? 3;
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_date) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year + 50),
      helpText: '选哪一天',
    );
    if (picked != null) {
      setState(() => _date = dayKey(picked));
    }
  }

  String get _datePreview {
    final d = DateTime.tryParse(_date);
    if (d == null) return '';
    final lunar = lunarLabelOf(d);
    final solarText = '公历 ${d.year} 年 ${d.month} 月 ${d.day} 日';
    return lunar.isEmpty ? solarText : '$solarText · $lunar';
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showToast(context, '写一下是谁的什么日子，比如「外婆生日」。');
      return;
    }
    if (_editing) {
      widget.store.updateImportantDay(
        widget.day!,
        title: title,
        date: _date,
        kind: _kind,
        calendar: _calendar,
        repeat: _repeat,
        remindDays: _remindDays,
        note: _note.text,
      );
      Navigator.of(context).pop();
      showToast(context, '日子改好了。');
    } else {
      widget.store.addImportantDay(
        title: title,
        date: _date,
        kind: _kind,
        calendar: _calendar,
        repeat: _repeat,
        remindDays: _remindDays,
        note: _note.text,
      );
      Navigator.of(context).pop();
      showToast(context, '记下了，到日子前会在这里亮起来。');
    }
  }

  Future<void> _delete() async {
    final d = widget.day;
    if (d == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: YC.cream2,
        title: const Text('删掉这个日子？', style: TextStyle(fontSize: 16)),
        content: Text(
          '「${d.title}」会从重要日子里去掉，删了就找不回来了。',
          style: TextStyle(fontSize: 12, color: YC.ink2, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('先留着', style: TextStyle(color: YC.ink3)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('删除', style: TextStyle(color: YC.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    widget.store.deleteImportantDay(d);
    Navigator.of(context).pop();
    showToast(context, '删掉了。');
  }

  @override
  Widget build(BuildContext context) {
    return ExtraSheetFrame(
      title: _editing ? '编辑重要的日子' : '添加重要的日子',
      subtitle: '公历 / 农历都行，每年、每月或只这一次；提前几天开始提醒也能自己定',
      children: [
        const ExtraFieldLabel('是什么日子'),
        ExtraBoxedField(
          controller: _title,
          hint: '例如 外婆生日 / 在一起纪念日',
          maxLength: 30,
          autofocus: !_editing,
        ),
        const ExtraFieldLabel('哪一天'),
        ExtraDateBox(date: _date, hint: '选一天', onTap: _pickDate),
        if (_datePreview.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text(
              _datePreview,
              style: TextStyle(fontSize: 10.5, color: YC.ink3),
            ),
          ),
        const ExtraFieldLabel('按哪种历法'),
        ExtraWarp(
          children: [
            for (final entry in const [
              ('solar', '公历'),
              ('lunar', '农历'),
            ])
              ExtraPickChip(
                label: entry.$2,
                selected: _calendar == entry.$1,
                onTap: () => setState(() => _calendar = entry.$1),
              ),
          ],
        ),
        if (_calendar == 'lunar')
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text(
              '按农历的月日记，每年自动换算成公历；闰月生日在平年按同月过。',
              style: TextStyle(fontSize: 10.5, color: YC.ink3, height: 1.5),
            ),
          ),
        const ExtraFieldLabel('类型'),
        ExtraWarp(
          children: [
            for (final entry in const [
              ('birthday', '生日'),
              ('anniversary', '纪念日'),
              ('once', '约定'),
            ])
              ExtraPickChip(
                label: entry.$2,
                selected: _kind == entry.$1,
                onTap: () => setState(() => _kind = entry.$1),
              ),
          ],
        ),
        const ExtraFieldLabel('重复'),
        ExtraWarp(
          children: [
            for (final entry in const [
              ('yearly', '每年重复'),
              ('monthly', '每月重复'),
              ('once', '只这一次'),
            ])
              ExtraPickChip(
                label: entry.$2,
                selected: _repeat == entry.$1,
                onTap: () => setState(() => _repeat = entry.$1),
              ),
          ],
        ),
        const ExtraFieldLabel('提前多久开始提示'),
        ExtraWarp(
          children: [
            for (final n in const [0, 1, 3, 7, 14])
              ExtraPickChip(
                label: n == 0 ? '当天' : '提前 $n 天',
                selected: _remindDays == n,
                onTap: () => setState(() => _remindDays = n),
              ),
          ],
        ),
        const ExtraFieldLabel('备注（可选）'),
        ExtraBoxedField(
          controller: _note,
          hint: '想准备什么、想说什么……',
          maxLength: 100,
          maxLines: 2,
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: YButton(
            text: _editing ? '保存修改' : '记下来',
            icon: Icons.check_rounded,
            onTap: _save,
          ),
        ),
        if (_editing) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: YButton(
              text: '删掉这个日子',
              ghost: true,
              danger: true,
              onTap: _delete,
            ),
          ),
        ],
      ],
    );
  }
}
