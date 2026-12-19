import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'widgets.dart';

/// 之前没做完的任务：今天 / 改期 / 不做了，或者先放着。
Future<void> showMigrateSheet(BuildContext context, Store store) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _MigrateSheet(store: store),
  );
}

class _MigrateChoice {
  const _MigrateChoice(this.kind, {this.date});

  /// today / reschedule / drop
  final String kind;
  final String? date;
}

class _MigrateSheet extends StatefulWidget {
  const _MigrateSheet({required this.store});

  final Store store;

  @override
  State<_MigrateSheet> createState() => _MigrateSheetState();
}

class _MigrateSheetState extends State<_MigrateSheet> {
  late final List<Task> _tasks = widget.store.carriedTasks;
  final Map<String, _MigrateChoice> _choices = {};

  String _meta(Task t, String yesterday) {
    final day = t.date == yesterday
        ? '昨天'
        : dateShort(t.date, widget.store.today);
    final timePart = t.time.isEmpty ? '' : ' ${t.time}';
    final tail = t.carry > 0 ? '已顺延 ${t.carry} 次' : '${t.dur} 分钟';
    return '$day$timePart · $tail';
  }

  Future<void> _pickDate(Task t) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: today.add(const Duration(days: 1)),
      firstDate: today,
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: '改到哪天',
      cancelText: '算了',
      confirmText: '就这天',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          datePickerTheme: DatePickerThemeData(
            backgroundColor: YC.cream2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _choices[t.id] = _MigrateChoice(
        'reschedule',
        date: dayKey(picked),
      );
    });
  }

  void _apply() {
    final tasks = List<Task>.from(_tasks);
    var changed = 0;
    for (final t in tasks) {
      final choice = _choices[t.id];
      if (choice == null) continue;
      changed++;
      switch (choice.kind) {
        case 'today':
          widget.store.carryTaskToToday(t);
          break;
        case 'reschedule':
          final date = choice.date;
          if (date == null) break;
          if (date == widget.store.today) {
            widget.store.carryTaskToToday(t);
          } else {
            widget.store.rescheduleTask(t, date);
          }
          break;
        case 'drop':
          widget.store.dropTask(t);
          break;
      }
    }
    Navigator.of(context).pop();
    if (changed > 0) {
      HapticFeedback.mediumImpact();
      showToast(context, '好了。今天只剩你真正想做的。');
    }
  }

  Widget _option(Task t, String kind, String label) {
    final current = _choices[t.id];
    final on = current?.kind == kind;
    final drop = kind == 'drop';
    final bg = on
        ? (drop ? const Color(0xFFB4A99B) : YC.sageDeep)
        : YC.card;
    final fg = on ? Colors.white : YC.ink2;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          if (kind == 'reschedule') {
            _pickDate(t);
            return;
          }
          setState(() => _choices[t.id] = _MigrateChoice(kind));
        },
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: on ? Colors.transparent : YC.line,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: fg,
              fontWeight: on ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(Task t, String yesterday) {
    final rescheduleLabel = _choices[t.id]?.kind == 'reschedule' &&
            _choices[t.id]?.date != null
        ? '改期 ${dateShort(_choices[t.id]!.date!, widget.store.today)}'
        : '改期';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 11),
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: YC.line),
        boxShadow: YC.shadowSoft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: YC.ink,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _meta(t, yesterday),
            style: TextStyle(fontSize: 10.5, color: YC.ink3),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              _option(t, 'today', '今天'),
              const SizedBox(width: 6),
              _option(t, 'reschedule', rescheduleLabel),
              const SizedBox(width: 6),
              _option(t, 'drop', '不做了'),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final yesterday = dayKey(now.subtract(const Duration(days: 1)));
    final allYesterday = _tasks.isNotEmpty &&
        _tasks.every((t) => t.date == yesterday);
    final title = _tasks.isEmpty
        ? '没有留下的任务'
        : (allYesterday
            ? '昨天还有 ${_tasks.length} 件没做完'
            : '之前还有 ${_tasks.length} 件没做完');
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: YC.cream2,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          boxShadow: [
            BoxShadow(
              color: YC.sheetShadow,
              blurRadius: 40,
              offset: const Offset(0, -18),
            ),
          ],
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          20 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: YC.handle,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '不催你。想留的留下，不想做的就放下 —— 放下不用理由。',
              style: TextStyle(fontSize: 11.5, color: YC.ink3, height: 1.65),
            ),
            const SizedBox(height: 14),
            if (_tasks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: EmptyLine('之前留下的都处理完了，今天只剩你真正想做的。'),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final t in _tasks) _row(t, yesterday),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: YButton(
                    text: '先放着',
                    ghost: true,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  flex: 2,
                  child: YButton(
                    text: '就这样',
                    icon: Icons.check_rounded,
                    onTap: _apply,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '改期只改日期，不会在列表里标红，也不会累积「欠了多少」。',
              style: TextStyle(fontSize: 10.5, color: YC.ink3, height: 1.7),
            ),
          ],
        ),
      ),
    );
  }
}
