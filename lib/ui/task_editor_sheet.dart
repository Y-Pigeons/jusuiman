import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/steps.dart';
import '../util/time.dart';
import 'widgets.dart';

/// 新建或编辑一件事。传 [task] 就是编辑，不传就是新建。
Future<bool?> showTaskEditor(
  BuildContext context,
  Store store, {
  Task? task,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _TaskEditorSheet(store: store, task: task),
  );
}

class _TaskEditorSheet extends StatefulWidget {
  const _TaskEditorSheet({required this.store, this.task});

  final Store store;
  final Task? task;

  @override
  State<_TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends State<_TaskEditorSheet> {
  late final TextEditingController _title;
  late String _date;
  TimeOfDay? _time;
  late int _dur;
  late String _tag;
  late bool _remind;
  late bool _nag;
  late int _nagEvery;
  late String _repeat;
  late List<int> _repeatDays;
  late int _repeatEvery;
  late String _repeatUntil;
  late bool _weeklySummary;
  late List<String> _steps;

  Task? get _editing => widget.task;
  bool get _isEdit => _editing != null;
  bool get _isInstance => _editing?.isRepeatInstance ?? false;

  @override
  void initState() {
    super.initState();
    final t = _editing;
    _title = TextEditingController(text: t?.title ?? '');
    _date = t?.date.isNotEmpty == true ? t!.date : widget.store.today;
    _time = _parseTime(t?.time ?? '');
    _dur = (t?.dur ?? widget.store.defaultDur).clamp(5, 90).toInt();
    _tag = t?.tag ?? '工作';
    _remind = t?.remind ?? true;
    _nag = t?.nag ?? false;
    _nagEvery = (t?.nagEvery ?? 5).clamp(5, 60).toInt();
    _repeat = t?.repeat ?? 'none';
    _repeatDays = [...(t?.repeatDays ?? const [])];
    _repeatEvery = (t?.repeatEvery ?? 2).clamp(1, 30).toInt();
    _repeatUntil = t?.repeatUntil ?? '';
    _weeklySummary = t?.weeklySummary ?? false;
    _steps = [...(t?.steps ?? const [])];
    if (!_isEdit) {
      // 新建时默认下一个整半点，省得每次都要选
      final now = DateTime.now().add(const Duration(minutes: 30));
      _time = now.minute >= 30
          ? TimeOfDay(hour: (now.hour + 1) % 24, minute: 0)
          : TimeOfDay(hour: now.hour, minute: 30);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  static TimeOfDay? _parseTime(String raw) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim());
    if (m == null) return null;
    return TimeOfDay(
      hour: int.parse(m.group(1)!),
      minute: int.parse(m.group(2)!),
    );
  }

  String get _timeText =>
      _time == null ? '不设时间' : '${pad2(_time!.hour)}:${pad2(_time!.minute)}';

  String get _dateText {
    final now = DateTime.now();
    if (_date == dayKey(now)) return '今天';
    if (_date == dayKey(now.add(const Duration(days: 1)))) return '明天';
    if (_date == dayKey(now.add(const Duration(days: 2)))) return '后天';
    final d = DateTime.tryParse(_date);
    return d == null ? '选日期' : '${d.month}月${d.day}日';
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_date) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: '哪天做',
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
    if (picked != null) setState(() => _date = dayKey(picked));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? TimeOfDay.now(),
      helpText: '几点做',
      cancelText: '算了',
      confirmText: '就这个点',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          timePickerTheme: TimePickerThemeData(
            backgroundColor: YC.cream2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _time = picked);
  }

  String get _repeatUntilText {
    final d = DateTime.tryParse(_repeatUntil);
    if (d == null) return _repeatUntil;
    return '${d.month}月${d.day}日';
  }

  Future<void> _pickRepeatUntil() async {
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    var initial = DateTime.tryParse(_repeatUntil) ??
        DateTime(todayDate.year, todayDate.month, todayDate.day + 30);
    if (initial.isBefore(todayDate)) initial = todayDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: todayDate,
      lastDate: DateTime(now.year + 5, 12, 31),
      helpText: '重复到哪一天（含这天）',
      cancelText: '算了',
      confirmText: '到这天',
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
    if (picked != null) setState(() => _repeatUntil = dayKey(picked));
  }

  Future<void> _suggestSteps() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showToast(context, '先写一句要做什么，本猫才知道怎么拆。');
      return;
    }
    if (_steps.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: YC.cream2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('重新拆这三步？', style: TextStyle(fontSize: 16)),
          content: Text(
            '会把现在的 ${_steps.length} 步换成按任务名拆出来的三步。',
            style: TextStyle(fontSize: 13, height: 1.7, color: YC.ink2),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('先留着', style: TextStyle(color: YC.ink3)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                '重新拆',
                style: TextStyle(
                  color: YC.sageDeep,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _steps = suggestSteps(title));
    HapticFeedback.selectionClick();
    showToast(context, '拆成 ${_steps.length} 步了，可以再改。');
  }

  Future<void> _editStep({int? index}) async {
    if (index == null && _steps.length >= 12) {
      showToast(context, '最多拆 12 步，够用啦。');
      return;
    }
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => _StepDialog(
        title: index == null ? '加一步' : '改这一步',
        initial: index == null ? '' : _steps[index],
      ),
    );
    final text = result?.trim() ?? '';
    if (text.isEmpty || !mounted) return;
    setState(() {
      if (index == null) {
        _steps.add(text.length > 60 ? text.substring(0, 60) : text);
      } else {
        _steps[index] = text.length > 60 ? text.substring(0, 60) : text;
      }
    });
  }

  void _removeStep(int index) {
    HapticFeedback.selectionClick();
    setState(() => _steps.removeAt(index));
  }

  void _save() {
    final text = _title.text.trim();
    if (text.isEmpty) {
      showToast(context, '写一句就好，比如「整理房间」。');
      return;
    }
    if (!_isInstance &&
        _repeat != 'none' &&
        _repeatUntil.isNotEmpty &&
        _repeatUntil.compareTo(_date) < 0) {
      showToast(context, '重复结束日不能早于开始那天。');
      return;
    }
    HapticFeedback.mediumImpact();
    final timeText = _time == null ? '' : _timeText;
    final rep = _isInstance ? null : _repeat;
    final repDays = _isInstance ? null : _repeatDays;
    final repEvery = _isInstance ? null : _repeatEvery;
    final repUntil =
        _isInstance ? null : (_repeat == 'none' ? '' : _repeatUntil);
    final weekly =
        _isInstance ? null : (_repeat != 'none' && _weeklySummary);
    if (_isEdit) {
      widget.store.updateTask(
        _editing!,
        title: text,
        date: _date,
        time: timeText,
        dur: _dur,
        tag: _tag,
        remind: _remind,
        nag: _nag && _remind,
        nagEvery: _nagEvery,
        repeat: rep,
        repeatDays: repDays,
        repeatEvery: repEvery,
        repeatUntil: repUntil,
        weeklySummary: weekly,
        steps: _steps,
      );
    } else {
      widget.store.addTask(
        title: text,
        date: _date,
        time: timeText.isEmpty ? null : timeText,
        dur: _dur,
        tag: _tag,
        remind: _remind,
        nag: _nag && _remind,
        nagEvery: _nagEvery,
        repeat: _repeat,
        repeatDays: _repeatDays,
        repeatEvery: _repeatEvery,
        repeatUntil: _repeat == 'none' ? '' : _repeatUntil,
        weeklySummary: _repeat != 'none' && _weeklySummary,
        steps: _steps,
      );
    }
    Navigator.of(context).pop(true);
    if (_isEdit) {
      showToast(context, '改好了。');
    } else {
      final repeatHint = _repeat == 'none' ? '' : '（${_repeatSummary()}）';
      showToast(
        context,
        _time == null ? '记下了。$repeatHint' : '记下了。$_dateText $_timeText 本猫来叫你。$repeatHint',
      );
    }
  }

  String _repeatSummary() {
    final base = switch (_repeat) {
      'daily' => '每天',
      'weekdays' => '工作日',
      'weekly' => '每周${_repeatDays.map((d) => weekCn[d % 7]).join('')}',
      'monthly' => '每月',
      'every' => '每 $_repeatEvery 天',
      _ => '',
    };
    if (base.isEmpty) return '';
    if (_repeatUntil.isNotEmpty) return '$base · 到 $_repeatUntilText';
    return base;
  }

  Widget _buildStepsCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 10, 9),
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: YC.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '拆成几步',
                style: TextStyle(
                  fontSize: 11,
                  color: YC.ink3,
                  letterSpacing: .6,
                ),
              ),
              if (_steps.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  '${_steps.length} 步',
                  style: TextStyle(fontSize: 10.5, color: YC.sageDeep),
                ),
              ],
              const Spacer(),
              GestureDetector(
                onTap: _suggestSteps,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 13,
                        color: YC.sageDeep,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '帮我拆',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: YC.sageDeep,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_steps.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5, bottom: 3, right: 4),
              child: Text(
                '可以先不写。本猫能按任务名拆三步，也可以自己加。',
                style: TextStyle(fontSize: 11, color: YC.ink3, height: 1.6),
              ),
            )
          else ...[
            const SizedBox(height: 6),
            for (var i = 0; i < _steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Container(
                      width: 19,
                      height: 19,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: YC.sageSoft,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: YC.sageDeep,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _steps[i],
                        style: TextStyle(
                          fontSize: 12.5,
                          color: YC.ink,
                          height: 1.45,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _editStep(index: i),
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Icon(
                          Icons.edit_outlined,
                          size: 15,
                          color: YC.ink3,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _removeStep(i),
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Icon(
                          Icons.close_rounded,
                          size: 15,
                          color: YC.ink3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 2),
          GestureDetector(
            onTap: () => _editStep(),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Icon(Icons.add_rounded, size: 15, color: YC.sageDeep),
                  const SizedBox(width: 4),
                  Text(
                    '加一步',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: YC.sageDeep,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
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
              Text(
                _isEdit ? '编辑任务' : '新建任务',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                _isEdit ? '改名字、时间、时长，都在这里。' : '用一句话说清楚就行，剩下的我来拆。',
                style: TextStyle(fontSize: 11.5, color: YC.ink3, height: 1.7),
              ),
              const SizedBox(height: 16),

              Container(
                padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
                decoration: BoxDecoration(
                  color: YC.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: YC.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '说 一 句',
                      style: TextStyle(
                        fontSize: 9.5,
                        letterSpacing: 1.2,
                        color: YC.ink3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _title,
                      autofocus: !_isEdit,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _save(),
                      style: TextStyle(fontSize: 14, color: YC.ink),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: '整理房间',
                        hintStyle: TextStyle(
                          fontSize: 14,
                          color: YC.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _PickChip(
                    text: _dateText,
                    tone: _Tone.sage,
                    onTap: _pickDate,
                    icon: Icons.event_rounded,
                  ),
                  _PickChip(
                    text: _timeText,
                    tone: _time == null ? _Tone.plain : _Tone.sage,
                    onTap: _pickTime,
                    icon: Icons.schedule_rounded,
                  ),
                  if (_time != null)
                    _PickChip(
                      text: '不设时间',
                      tone: _Tone.plain,
                      onTap: () => setState(() => _time = null),
                    ),
                  _PickChip(
                    text: '$_dur 分钟',
                    tone: _Tone.plain,
                    onTap: () =>
                        setState(() => _dur = _dur >= 90 ? 5 : _dur + 5),
                  ),
                  for (final tag in ['工作', '学习', '生活'])
                    _PickChip(
                      text: tag,
                      tone: tag == _tag
                          ? (tag == '工作'
                                ? _Tone.sage
                                : (tag == '学习' ? _Tone.blue : _Tone.apricot))
                          : _Tone.plain,
                      onTap: () => setState(() => _tag = tag),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _buildStepsCard(),
              const SizedBox(height: 6),

              if (_isInstance)
                _OptRow(
                  title: '重复任务',
                  sub: '${_editing!.repeatLabel} · 这一条只是其中一次',
                  trailing: const SizedBox.shrink(),
                )
              else ...[
                _RepeatPicker(
                  repeat: _repeat,
                  days: _repeatDays,
                  every: _repeatEvery,
                  onRepeat: (v) => setState(() {
                    _repeat = v;
                    if (v == 'weekly' && _repeatDays.isEmpty) {
                      final wd = DateTime.tryParse(_date)?.weekday ??
                          DateTime.now().weekday;
                      _repeatDays = [wd];
                    }
                  }),
                  onToggleDay: (d) => setState(() {
                    final next = [..._repeatDays];
                    if (next.contains(d)) {
                      if (next.length > 1) next.remove(d);
                    } else {
                      next.add(d);
                    }
                    next.sort();
                    _repeatDays = next;
                  }),
                  onEvery: (n) =>
                      setState(() => _repeatEvery = n.clamp(1, 30)),
                ),
                if (_repeat != 'none') ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 2),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Text(
                          '重复到哪天',
                          style: TextStyle(fontSize: 12, color: YC.ink2),
                        ),
                        _PickChip(
                          text: '一直',
                          tone: _repeatUntil.isEmpty
                              ? _Tone.sage
                              : _Tone.plain,
                          onTap: () => setState(() => _repeatUntil = ''),
                        ),
                        _PickChip(
                          text: _repeatUntil.isEmpty
                              ? '选结束日期'
                              : '到 $_repeatUntilText',
                          tone: _repeatUntil.isEmpty
                              ? _Tone.plain
                              : _Tone.sage,
                          icon: Icons.event_rounded,
                          onTap: _pickRepeatUntil,
                        ),
                      ],
                    ),
                  ),
                  _OptRow(
                    title: '周日汇总',
                    sub: '周日晚上 8 点，把这周做了几次一句话告诉你',
                    trailing: Switch.adaptive(
                      value: _weeklySummary,
                      activeThumbColor: YC.sage,
                      onChanged: (v) => setState(() => _weeklySummary = v),
                    ),
                  ),
                ],
              ],

              _OptRow(
                title: '到点提醒',
                sub: '只有写了具体时间的任务才会提醒',
                trailing: Switch.adaptive(
                  value: _remind,
                  activeThumbColor: YC.sage,
                  onChanged: (v) => setState(() => _remind = v),
                ),
              ),
              _OptRow(
                title: '督促模式',
                sub: '不动就一直催，动了立刻停',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextViewStepper(
                      text: '$_nagEvery 分钟',
                      onMinus: () => setState(
                        () => _nagEvery = (_nagEvery - 5).clamp(5, 60),
                      ),
                      onPlus: () => setState(
                        () => _nagEvery = (_nagEvery + 5).clamp(5, 60),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch.adaptive(
                      value: _nag,
                      activeThumbColor: YC.sage,
                      onChanged: (v) => setState(() => _nag = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: _SheetButton(
                      text: '再看看',
                      ghost: true,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _SheetButton(
                      text: _isEdit ? '保存' : '加入日程',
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

/* ---------------- 重复选择 ---------------- */

class _RepeatPicker extends StatelessWidget {
  const _RepeatPicker({
    required this.repeat,
    required this.days,
    required this.every,
    required this.onRepeat,
    required this.onToggleDay,
    required this.onEvery,
  });

  final String repeat;
  final List<int> days;
  final int every;
  final ValueChanged<String> onRepeat;
  final ValueChanged<int> onToggleDay;
  final ValueChanged<int> onEvery;

  static const _options = <(String, String)>[
    ('none', '不重复'),
    ('daily', '每天'),
    ('weekdays', '工作日'),
    ('weekly', '每周'),
    ('monthly', '每月'),
    ('every', '每 N 天'),
  ];

  String get _summary {
    switch (repeat) {
      case 'daily':
        return '每天';
      case 'weekdays':
        return '工作日';
      case 'weekly':
        return days.isEmpty ? '每周' : '每周${days.map((d) => weekCn[d % 7]).join('')}';
      case 'monthly':
        return '每月';
      case 'every':
        return '每 $every 天';
      default:
        return '不重复';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Row(
            children: [
              const Text('重复', style: TextStyle(fontSize: 13)),
              const SizedBox(width: 8),
              Text(
                _summary,
                style: TextStyle(fontSize: 11, color: YC.ink3),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final o in _options)
              _PickChip(
                text: o.$2,
                tone: repeat == o.$1 ? _Tone.sage : _Tone.plain,
                onTap: () => onRepeat(o.$1),
              ),
          ],
        ),
        if (repeat == 'weekly') ...[
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 1; i <= 7; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: GestureDetector(
                    onTap: () => onToggleDay(i),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: days.contains(i) ? YC.sage : YC.card,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: days.contains(i)
                              ? Colors.transparent
                              : YC.line,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        weekCn[i % 7],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: days.contains(i)
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: days.contains(i) ? Colors.white : YC.ink2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (repeat == 'every') ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Text('每', style: TextStyle(fontSize: 12, color: YC.ink2)),
              const SizedBox(width: 8),
              TextViewStepper(
                text: '$every 天',
                onMinus: () => onEvery(every - 1),
                onPlus: () => onEvery(every + 1),
              ),
              const SizedBox(width: 8),
              Text('做一次', style: TextStyle(fontSize: 12, color: YC.ink2)),
            ],
          ),
        ],
      ],
    );
  }
}

/* ---------------- 小零件 ---------------- */

enum _Tone { plain, sage, blue, apricot }

class _PickChip extends StatelessWidget {
  const _PickChip({
    required this.text,
    required this.tone,
    required this.onTap,
    this.icon,
  });

  final String text;
  final _Tone tone;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final bg = switch (tone) {
      _Tone.sage => YC.sageSoft,
      _Tone.blue => YC.toneBlueBg,
      _Tone.apricot => YC.apricotSoft,
      _Tone.plain => YC.card,
    };
    final fg = switch (tone) {
      _Tone.sage => YC.sageDeep,
      _Tone.blue => YC.toneBlueInk,
      _Tone.apricot => YC.toneApricotInk,
      _Tone.plain => YC.ink2,
    };
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: tone == _Tone.plain ? YC.line : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: fg),
              const SizedBox(width: 4),
            ],
            Text(text, style: TextStyle(fontSize: 11.5, color: fg)),
          ],
        ),
      ),
    );
  }
}

class _OptRow extends StatelessWidget {
  const _OptRow({
    required this.title,
    required this.sub,
    required this.trailing,
  });

  final String title;
  final String sub;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: YC.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 3),
                Text(
                  sub,
                  style: TextStyle(fontSize: 10.5, color: YC.ink3),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

class TextViewStepper extends StatelessWidget {
  const TextViewStepper({
    super.key,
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: YC.oat,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepBtn(icon: Icons.remove_rounded, onTap: onMinus),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9),
            child: Text(
              text,
              style: TextStyle(fontSize: 11.5, color: YC.ink2),
            ),
          ),
          _StepBtn(icon: Icons.add_rounded, onTap: onPlus),
        ],
      ),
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
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: YC.card,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, size: 13, color: YC.ink2),
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.text,
    required this.onTap,
    this.ghost = false,
  });

  final String text;
  final VoidCallback onTap;
  final bool ghost;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ghost ? YC.ghostBg : YC.sage,
          borderRadius: BorderRadius.circular(14),
          border: ghost ? Border.all(color: YC.line) : null,
          boxShadow: ghost
              ? null
              : [
                  BoxShadow(
                    color: YC.accentShadow,
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                    spreadRadius: -10,
                  ),
                ],
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: ghost ? FontWeight.w500 : FontWeight.w600,
            color: ghost ? YC.ink2 : Colors.white,
          ),
        ),
      ),
    );
  }
}

class _StepDialog extends StatefulWidget {
  const _StepDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_StepDialog> createState() => _StepDialogState();
}

class _StepDialogState extends State<_StepDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done() {
    Navigator.of(context).pop(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: YC.cream2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(widget.title, style: const TextStyle(fontSize: 16)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        minLines: 1,
        maxLines: 3,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _done(),
        style: TextStyle(fontSize: 13.5, color: YC.ink),
        decoration: InputDecoration(
          hintText: '比如：打开文档，写一句开头',
          hintStyle: TextStyle(fontSize: 13, color: YC.muted),
          counterStyle: TextStyle(fontSize: 10, color: YC.ink3),
          filled: true,
          fillColor: YC.card,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: YC.line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: YC.line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: YC.sage),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('算了', style: TextStyle(color: YC.ink3)),
        ),
        TextButton(
          onPressed: _done,
          child: Text(
            '好了',
            style: TextStyle(color: YC.sageDeep, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
