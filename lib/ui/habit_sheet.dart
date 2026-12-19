import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'widgets.dart';

/// 习惯配色：sage / apricot / blue
(Color, Color) habitTone(String tone) {
  switch (tone) {
    case 'apricot':
      return (YC.apricotSoft, YC.toneApricotInk);
    case 'blue':
      return (YC.toneBlueBg, YC.toneBlueInk);
    default:
      return (YC.sageSoft, YC.sageDeep);
  }
}

const habitEmojis = ['💧', '🍃', '📖', '🏃', '🧘', '✍️', '🥗', '💪', '🌙', '☀️', '🧹', '💊', '🎧', '✅'];

/* ---------------- 打卡面板 ---------------- */

Future<void> showHabitSheet(BuildContext context, Store store, Habit habit) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _HabitSheet(store: store, habit: habit),
  );
}

class _HabitSheet extends StatelessWidget {
  const _HabitSheet({required this.store, required this.habit});

  final Store store;
  final Habit habit;

  Future<void> _edit(BuildContext context) async {
    await showHabitEditor(context, store, habit: habit);
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: YC.cream2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('删掉这个习惯？', style: TextStyle(fontSize: 16)),
        content: Text(
          '「${habit.title}」和它的打卡记录都会清掉。',
          style: TextStyle(fontSize: 13, height: 1.7, color: YC.ink2),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('先留着', style: TextStyle(color: YC.ink2)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('删除',
                style: TextStyle(color: YC.danger, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    HapticFeedback.mediumImpact();
    store.deleteHabit(habit);
    Navigator.of(context).pop();
    showToast(context, '删掉「${habit.title}」了。');
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = habitTone(habit.tone);
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final today = store.today;
        final count = habit.countOn(today);
        final ratio = habit.target <= 0 ? 0.0 : count / habit.target;
        final done = count >= habit.target;
        final streak = store.habitStreak(habit);
        final longest = store.habitLongest(habit);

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
            22 + MediaQuery.paddingOf(context).bottom,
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
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      alignment: Alignment.center,
                      child: Text(habit.emoji, style: const TextStyle(fontSize: 24)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            habit.title,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${habit.repeatLabel} · 连续 $streak 天 · 最长 $longest 天',
                            style: TextStyle(fontSize: 11.5, color: YC.ink3),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Center(
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      store.checkIn(habit);
                      if (count + 1 >= habit.target) {
                        showToast(context, '「${habit.title}」今天成了，连着 $streak 天啦。');
                      }
                    },
                    child: RingProgress(
                      size: 128,
                      progress: ratio.clamp(0.0, 1.0),
                      stroke: 10,
                      color: fg,
                      track: bg,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            habit.isCount ? '$count/${habit.target}' : (done ? '✓' : '0/1'),
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              color: done ? fg : YC.ink,
                            ),
                          ),
                          Text(
                            habit.unit.isEmpty ? '点一下打卡' : habit.unit,
                            style: TextStyle(fontSize: 11, color: YC.ink3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _Act(
                        text: '− 一次',
                        onTap: count > 0
                            ? () {
                                HapticFeedback.selectionClick();
                                store.checkIn(habit, delta: -1);
                              }
                            : null,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: _Act(
                        text: done ? '今天已完成' : '＋ 一次',
                        main: !done,
                        onTap: done
                            ? null
                            : () {
                                HapticFeedback.lightImpact();
                                store.checkIn(habit);
                              },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('最近 7 天',
                    style: TextStyle(
                        fontSize: 11.5, color: YC.ink3, letterSpacing: .6)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = 6; i >= 0; i--)
                      Expanded(
                        child: _MiniDay(
                          day: DateTime.now().subtract(Duration(days: i)),
                          count: habit.countOn(dayKey(
                              DateTime.now().subtract(Duration(days: i)))),
                          target: habit.target,
                          bg: bg,
                          fg: fg,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _Act(
                        text: '编辑习惯',
                        icon: Icons.edit_outlined,
                        onTap: () => _edit(context),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: _Act(
                        text: '删除',
                        icon: Icons.delete_outline_rounded,
                        danger: true,
                        onTap: () => _delete(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MiniDay extends StatelessWidget {
  const _MiniDay({
    required this.day,
    required this.count,
    required this.target,
    required this.bg,
    required this.fg,
  });

  final DateTime day;
  final int count;
  final int target;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final on = count > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        children: [
          Container(
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? fg : YC.oat,
              borderRadius: BorderRadius.circular(10),
            ),
            child: on
                ? Text(
                    target > 1 ? '$count' : '✓',
                    style: const TextStyle(
                        fontSize: 13,
                        color: Colors.white,
                        fontWeight: FontWeight.w600),
                  )
                : null,
          ),
          const SizedBox(height: 5),
          Text(weekCn[day.weekday % 7],
              style: TextStyle(fontSize: 9.5, color: YC.ink3)),
        ],
      ),
    );
  }
}

class _Act extends StatelessWidget {
  const _Act({
    required this.text,
    this.onTap,
    this.main = false,
    this.danger = false,
    this.icon,
  });

  final String text;
  final VoidCallback? onTap;
  final bool main;
  final bool danger;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = main ? Colors.white : (danger ? YC.danger : YC.ink2);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: enabled ? 1 : .45,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: main ? YC.sage : (danger ? YC.dangerBg : YC.ghostBg),
            borderRadius: BorderRadius.circular(14),
            border: main
                ? null
                : Border.all(color: danger ? YC.dangerBorder : YC.line),
            boxShadow: main
                ? [
                    BoxShadow(
                      color: YC.accentShadow,
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                      spreadRadius: -10,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: main ? FontWeight.w600 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ---------------- 新建 / 编辑习惯 ---------------- */

Future<void> showHabitEditor(
  BuildContext context,
  Store store, {
  Habit? habit,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _HabitEditor(store: store, habit: habit),
  );
}

class _HabitEditor extends StatefulWidget {
  const _HabitEditor({required this.store, this.habit});

  final Store store;
  final Habit? habit;

  @override
  State<_HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends State<_HabitEditor> {
  late final TextEditingController _title;
  late final TextEditingController _unit;
  late String _emoji;
  late int _target;
  late String _repeat;
  late List<int> _days;
  late String _tone;

  bool get _isEdit => widget.habit != null;

  @override
  void initState() {
    super.initState();
    final h = widget.habit;
    _title = TextEditingController(text: h?.title ?? '');
    _unit = TextEditingController(text: h?.unit ?? '');
    _emoji = h?.emoji ?? '💧';
    _target = h?.target ?? 1;
    _repeat = h?.repeat ?? 'daily';
    _days = [...(h?.days ?? const [])];
    _tone = h?.tone ?? 'sage';
  }

  @override
  void dispose() {
    _title.dispose();
    _unit.dispose();
    super.dispose();
  }

  void _save() {
    final text = _title.text.trim();
    if (text.isEmpty) {
      showToast(context, '给习惯起个名字，比如「喝水」。');
      return;
    }
    if (_repeat == 'weekly' && _days.isEmpty) {
      _days = [DateTime.now().weekday];
    }
    HapticFeedback.mediumImpact();
    if (_isEdit) {
      widget.store.updateHabit(
        widget.habit!,
        title: text,
        emoji: _emoji,
        target: _target,
        unit: _unit.text.trim(),
        repeat: _repeat,
        days: _days,
        tone: _tone,
      );
    } else {
      widget.store.addHabit(
        title: text,
        emoji: _emoji,
        target: _target,
        unit: _unit.text.trim(),
        repeat: _repeat,
        days: _days,
        tone: _tone,
      );
    }
    Navigator.of(context).pop();
    showToast(context, _isEdit ? '改好了。' : '新习惯记下了，今天就开始吧。');
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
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
          22 + MediaQuery.paddingOf(context).bottom,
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
              Text(_isEdit ? '编辑习惯' : '新习惯',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('想养成什么，猫陪你一天一天来。',
                  style: TextStyle(fontSize: 11.5, color: YC.ink3, height: 1.7)),
              const SizedBox(height: 16),

              _FieldBox(
                label: '名 字',
                child: TextField(
                  controller: _title,
                  autofocus: !_isEdit,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  style: TextStyle(fontSize: 14, color: YC.ink),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: '喝水 / 冥想 / 阅读',
                    hintStyle: TextStyle(fontSize: 14, color: YC.muted),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              _Label('图 标'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in habitEmojis)
                    GestureDetector(
                      onTap: () => setState(() => _emoji = e),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: _emoji == e ? YC.sageSoft : YC.card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: _emoji == e ? YC.sage : YC.line),
                        ),
                        alignment: Alignment.center,
                        child: Text(e, style: const TextStyle(fontSize: 19)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),

              _Label('每 天 目 标'),
              const SizedBox(height: 8),
              Row(
                children: [
                  _Stepper(
                    text: _target <= 1 ? '完成就行' : '$_target 次',
                    onMinus: () => setState(() => _target = (_target - 1).clamp(1, 99)),
                    onPlus: () => setState(() => _target = (_target + 1).clamp(1, 99)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _FieldBox(
                      label: '单 位',
                      child: TextField(
                        controller: _unit,
                        textInputAction: TextInputAction.done,
                        style: TextStyle(fontSize: 14, color: YC.ink),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: '杯 / 分钟（可留空）',
                          hintStyle: TextStyle(fontSize: 13, color: YC.muted),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              _Label('重 复'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final o in const [
                    ('daily', '每天'),
                    ('weekdays', '工作日'),
                    ('weekly', '每周'),
                  ])
                    _Chip(
                      text: o.$2,
                      on: _repeat == o.$1,
                      onTap: () => setState(() => _repeat = o.$1),
                    ),
                ],
              ),
              if (_repeat == 'weekly') ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = 1; i <= 7; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: GestureDetector(
                          onTap: () => setState(() {
                            final next = [..._days];
                            if (next.contains(i)) {
                              if (next.length > 1) next.remove(i);
                            } else {
                              next.add(i);
                            }
                            next.sort();
                            _days = next;
                          }),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: _days.contains(i) ? YC.sage : YC.card,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _days.contains(i)
                                    ? Colors.transparent
                                    : YC.line,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              weekCn[i % 7],
                              style: TextStyle(
                                fontSize: 12,
                                color: _days.contains(i)
                                    ? Colors.white
                                    : YC.ink2,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),

              _Label('颜 色'),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final o in const [
                    ('sage', '叶子'),
                    ('apricot', '杏子'),
                    ('blue', '湖水'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _tone = o.$1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: habitTone(o.$1).$1,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: _tone == o.$1
                                  ? habitTone(o.$1).$2
                                  : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            o.$2,
                            style: TextStyle(
                                fontSize: 11.5, color: habitTone(o.$1).$2),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: _Act(
                      text: '再看看',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _Act(
                      text: _isEdit ? '保存' : '开始',
                      main: true,
                      onTap: _save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(fontSize: 9.5, letterSpacing: 1.2, color: YC.ink3),
    );
  }
}

class _FieldBox extends StatelessWidget {
  const _FieldBox({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: YC.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Label(label),
          const SizedBox(height: 5),
          child,
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.on, required this.onTap});
  final String text;
  final bool on;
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
          color: on ? YC.sage : YC.card,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: on ? Colors.transparent : YC.line),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: on ? FontWeight.w600 : FontWeight.w400,
            color: on ? Colors.white : YC.ink2,
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.text,
    required this.onMinus,
    required this.onPlus,
  });

  final String text;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: YC.oat,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _RoundBtn(icon: Icons.remove_rounded, onTap: onMinus),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(text,
                style: TextStyle(fontSize: 12.5, color: YC.ink2)),
          ),
          _RoundBtn(icon: Icons.add_rounded, onTap: onPlus),
        ],
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: YC.card,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Icon(icon, size: 14, color: YC.ink2),
      ),
    );
  }
}
