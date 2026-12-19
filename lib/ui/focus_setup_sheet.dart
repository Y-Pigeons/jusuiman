import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'focus_page.dart';

/// 开始专注前先问一句：做哪件、做多久，顺手看一眼今天的统计。
Future<void> showFocusSetup(
  BuildContext context,
  Store store, {
  Task? task,
  VoidCallback? onOpenStats,
}) async {
  final picked = await showModalBottomSheet<_FocusPick>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _FocusSetupSheet(
      store: store,
      task: task,
      onOpenStats: onOpenStats,
    ),
  );
  if (picked == null || !context.mounted) return;
  await openFocus(context, store, picked.task, minutes: picked.minutes);
}

class _FocusPick {
  const _FocusPick(this.task, this.minutes);

  final Task? task;
  final int minutes;
}

class _FocusSetupSheet extends StatefulWidget {
  const _FocusSetupSheet({
    required this.store,
    this.task,
    this.onOpenStats,
  });

  final Store store;
  final Task? task;
  final VoidCallback? onOpenStats;

  @override
  State<_FocusSetupSheet> createState() => _FocusSetupSheetState();
}

class _FocusSetupSheetState extends State<_FocusSetupSheet> {
  late Task? _task;
  late int _minutes;

  @override
  void initState() {
    super.initState();
    _task = widget.task;
    _minutes = _defaultMinutes(_task);
  }

  int _defaultMinutes(Task? task) {
    final base = task != null && task.dur > 0
        ? task.dur
        : widget.store.defaultDur;
    return base.clamp(5, 90).toInt();
  }

  List<int> get _presets {
    const base = [15, 25, 45, 60, 90];
    if (base.contains(_minutes)) return base;
    final list = [...base, _minutes]..sort();
    return list;
  }

  void _pickTask(Task? task) {
    HapticFeedback.selectionClick();
    setState(() {
      _task = task;
      _minutes = _defaultMinutes(task);
    });
  }

  void _openStats() {
    Navigator.of(context).pop();
    widget.onOpenStats?.call();
  }

  void _start() {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(_FocusPick(_task, _minutes));
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final todaySessions = store.sessionsOn(store.today);
    final todayMin = todaySessions.fold(0, (a, s) => a + s.min);
    final weekMin = _weekMinutes(store);

    final open = store.openTasks;
    final current = _task;
    final candidates = <Task>[
      ...open,
      if (current != null && !open.any((t) => t.id == current.id)) current,
    ];

    return Container(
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
      child: SingleChildScrollView(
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
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '开始专注',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                GestureDetector(
                  onTap: _openStats,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                    child: Text(
                      '专注统计 ›',
                      style: TextStyle(fontSize: 11.5, color: YC.sageDeep),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: YC.statTint,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: YC.statTintBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      value: mDur(todayMin),
                      label: '今日专注',
                    ),
                  ),
                  Container(width: 1, height: 26, color: YC.statTintLine),
                  Expanded(
                    child: _MiniStat(
                      value: '${todaySessions.length}',
                      label: '今天的段数',
                    ),
                  ),
                  Container(width: 1, height: 26, color: YC.statTintLine),
                  Expanded(
                    child: _MiniStat(value: mDur(weekMin), label: '本周专注'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '做 哪 件',
              style: TextStyle(fontSize: 9.5, letterSpacing: 1.2, color: YC.ink3),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _ChoiceChip(
                  text: '自由专注',
                  selected: _task == null,
                  onTap: () => _pickTask(null),
                ),
                for (final t in candidates)
                  _ChoiceChip(
                    text: _shortTitle(t.title),
                    selected: _task?.id == t.id,
                    onTap: () => _pickTask(t),
                  ),
              ],
            ),
            if (candidates.isEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '今天没有待办，也可以直接自由专注。',
                style: TextStyle(fontSize: 10.5, color: YC.ink3),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              '专 注 多 久',
              style: TextStyle(fontSize: 9.5, letterSpacing: 1.2, color: YC.ink3),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final m in _presets)
                  _ChoiceChip(
                    text: '$m 分钟',
                    selected: m == _minutes,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _minutes = m);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 18),
            GestureDetector(
              onTap: _start,
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 15),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: YC.sage,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: YC.accentShadow,
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                      spreadRadius: -10,
                    ),
                  ],
                ),
                child: Text(
                  '开始 $_minutes 分钟',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                '这段专注会记到「成长」里。',
                style: TextStyle(fontSize: 10, color: YC.ink3),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _shortTitle(String title) {
    final clean = title.trim();
    return clean.length > 12 ? '${clean.substring(0, 12)}…' : clean;
  }

  int _weekMinutes(Store store) {
    final start = startOfWeek(DateTime.now());
    var sum = 0;
    for (var i = 0; i < 7; i++) {
      sum += store.minutesOn(dayKey(start.add(Duration(days: i))));
    }
    return sum;
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: YC.sageDeep,
            letterSpacing: -.2,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 9, color: YC.ink3)),
      ],
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? YC.sage : YC.card,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: selected ? Colors.transparent : YC.line,
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? Colors.white : YC.ink2,
          ),
        ),
      ),
    );
  }
}
