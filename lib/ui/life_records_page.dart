import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/life_stats.dart';
import 'cat.dart';
import 'widgets.dart';

Future<void> openLifeRecords(
  BuildContext context,
  Store store, {
  String kind = 'all',
  bool startCompose = false,
  String? day,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => LifeRecordsPage(
        store: store,
        initialKind: kind,
        startCompose: startCompose,
        initialDay: day,
      ),
    ),
  );
}

class LifeRecordsPage extends StatefulWidget {
  const LifeRecordsPage({
    super.key,
    required this.store,
    this.initialKind = 'all',
    this.startCompose = false,
    this.initialDay,
  });

  final Store store;
  final String initialKind;

  /// 进入后直接弹出「写一条」，用于首页快捷入口
  final bool startCompose;

  /// 从时间线跳转时，定位到某一日（YYYY-MM-DD）
  final String? initialDay;

  @override
  State<LifeRecordsPage> createState() => _LifeRecordsPageState();
}

class _LifeRecordsPageState extends State<LifeRecordsPage> {
  late String _kind = widget.initialKind;
  String? _tagFilter;
  String? _dayFilter;
  bool _calendarMode = false;
  late DateTime _calMonth;
  int _statsYear = DateTime.now().year;
  final _quick = TextEditingController();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _calMonth = DateTime(now.year, now.month, 1);
    if (widget.initialDay != null && widget.initialDay!.length >= 10) {
      _dayFilter = widget.initialDay!.substring(0, 10);
      final d = DateTime.tryParse(_dayFilter!);
      if (d != null) _calMonth = DateTime(d.year, d.month, 1);
    }
    if (widget.startCompose) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _compose();
      });
    }
  }

  @override
  void dispose() {
    _quick.dispose();
    super.dispose();
  }

  String get _today => widget.store.today;

  Set<String> get _tags => widget.store.lifeRecords
      .where((entry) => entry['kind'] == 'memo')
      .expand(
        (entry) => RegExp(
          r'(?:^|\s)#([^\s#]+)',
        ).allMatches(entry['content'] as String? ?? ''),
      )
      .map((match) => match.group(1)!)
      .toSet();

  void _scheduleMemoReply(Map<String, dynamic>? record) {
    if (record == null) return;
    final id = record['id'] as String?;
    if (id == null) return;
    final content = record['content'] as String? ?? '';
    Future.delayed(const Duration(milliseconds: 650), () {
      // 记录已经被删掉的话，setLifeRecordReply 会自己忽略。
      widget.store.setLifeRecordReply(id, memoReplyFor(content));
    });
  }

  void _submitQuick() {
    final text = _quick.text.trim();
    if (text.isEmpty) return;
    final rec = widget.store.addLifeRecord(kind: 'memo', content: text);
    _quick.clear();
    HapticFeedback.lightImpact();
    _scheduleMemoReply(rec);
  }

  Future<void> _compose({
    Map<String, dynamic>? record,
    String? presetDate,
  }) async {
    final isEditing = record != null;
    final kind = record != null
        ? (record['kind'] as String? ?? 'diary')
        : (_kind == 'all' ? 'diary' : _kind);
    final initialDate = record != null
        ? recordDayKey(record)
        : (presetDate ?? _today);
    final draft = await showModalBottomSheet<_RecordDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RecordEditorSheet(
        kind: kind,
        editing: isEditing,
        initialContent: record?['content'] as String? ?? '',
        initialMood: record == null ? '' : (recordMood(record) ?? ''),
        initialDate: initialDate,
      ),
    );
    if (draft == null || draft.content.isEmpty || !mounted) return;
    if (record != null) {
      widget.store.updateLifeRecord(
        record['id'] as String,
        draft.content,
        mood: draft.mood,
        date: draft.date,
      );
    } else {
      final rec = widget.store.addLifeRecord(
        kind: kind,
        content: draft.content,
        mood: draft.mood,
        date: draft.date,
      );
      if (kind == 'memo') _scheduleMemoReply(rec);
    }
    HapticFeedback.lightImpact();
    showToast(context, isEditing ? '改好了，已经存下。' : '记下来了。');
  }

  Future<void> _delete(Map<String, dynamic> record) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: YC.cream2,
        title: const Text('删掉这条记录？', style: TextStyle(fontSize: 16)),
        content: Text(
          '删掉后就找不回来了。',
          style: TextStyle(fontSize: 12, color: YC.ink2),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('保留', style: TextStyle(color: YC.ink3)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('删除', style: TextStyle(color: YC.danger)),
          ),
        ],
      ),
    );
    if (ok == true) {
      widget.store.deleteLifeRecord(record['id'] as String);
      if (mounted) showToast(context, '删掉了。');
    }
  }

  String _label(String kind) => switch (kind) {
    'memo' => '碎碎念',
    'review' => '复盘',
    _ => '日记',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YC.cream,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            final all = widget.store.lifeRecords;
            final kindRecords = all
                .where((entry) => _kind == 'all' || entry['kind'] == _kind)
                .toList();
            final markedDays = <String>{
              for (final entry in kindRecords)
                if (recordDayKey(entry).isNotEmpty) recordDayKey(entry),
            };
            final records = kindRecords
                .where((entry) {
                  if (_dayFilter != null &&
                      recordDayKey(entry) != _dayFilter) {
                    return false;
                  }
                  if (_tagFilter == null) return true;
                  return entry['kind'] == 'memo' &&
                      RegExp(
                        r'(?:^|\s)#${RegExp.escape(_tagFilter!)}(?:\s|$)',
                      ).hasMatch(entry['content'] as String? ?? '');
                })
                .toList()
              ..sort((a, b) {
                final c = recordDayKey(b).compareTo(recordDayKey(a));
                if (c != 0) return c;
                return (b['createdAt'] as String? ?? '').compareTo(
                  a['createdAt'] as String? ?? '',
                );
              });
            final stats = computeLifeYearStats(
              all,
              _statsYear,
              kind: _kind,
            );
            final now = DateTime.now();
            final canNextMonth =
                _calMonth.year < now.year ||
                (_calMonth.year == now.year &&
                    _calMonth.month < now.month);
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
              children: [
                SubHeader(
                  kicker: '我的 › 生活记录',
                  title: _kind == 'all'
                      ? '日子'
                      : (_kind == 'memo'
                            ? '碎碎念'
                            : (_kind == 'review' ? '复盘' : '日记')),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: YC.oat,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      _KindTab(
                        label: '全部',
                        selected: _kind == 'all',
                        onTap: () => setState(() {
                          _kind = 'all';
                          _tagFilter = null;
                          _dayFilter = null;
                        }),
                      ),
                      _KindTab(
                        label: '日记',
                        selected: _kind == 'diary',
                        onTap: () => setState(() {
                          _kind = 'diary';
                          _tagFilter = null;
                          _dayFilter = null;
                        }),
                      ),
                      _KindTab(
                        label: '碎碎念',
                        selected: _kind == 'memo',
                        onTap: () => setState(() {
                          _kind = 'memo';
                          _tagFilter = null;
                          _dayFilter = null;
                        }),
                      ),
                      _KindTab(
                        label: '复盘',
                        selected: _kind == 'review',
                        onTap: () => setState(() {
                          _kind = 'review';
                          _tagFilter = null;
                          _dayFilter = null;
                        }),
                      ),
                    ],
                  ),
                ),
                if ((_kind == 'all' || _kind == 'memo') &&
                    _tags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      _TagChip(
                        label: '全部标签',
                        selected: _tagFilter == null,
                        onTap: () => setState(() => _tagFilter = null),
                      ),
                      for (final tag in _tags)
                        _TagChip(
                          label: '#$tag',
                          selected: _tagFilter == tag,
                          onTap: () => setState(() => _tagFilter = tag),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    _ToolChip(
                      icon: Icons.calendar_month_outlined,
                      label: _calendarMode ? '收起日历' : '日历视图',
                      selected: _calendarMode,
                      onTap: () => setState(() {
                        _calendarMode = !_calendarMode;
                      }),
                    ),
                    if (_dayFilter != null) ...[
                      const SizedBox(width: 7),
                      _ToolChip(
                        icon: Icons.event_available_rounded,
                        label: '${_dayTitle(_dayFilter!)} ×',
                        selected: true,
                        onTap: () => setState(() => _dayFilter = null),
                      ),
                    ],
                  ],
                ),
                if (_calendarMode) ...[
                  const SizedBox(height: 10),
                  _MonthCalendarCard(
                    month: _calMonth,
                    today: _today,
                    markedDays: markedDays,
                    selectedDay: _dayFilter,
                    onPrev: () => setState(() {
                      _calMonth = DateTime(
                        _calMonth.year,
                        _calMonth.month - 1,
                        1,
                      );
                    }),
                    onNext: canNextMonth
                        ? () => setState(() {
                            _calMonth = DateTime(
                              _calMonth.year,
                              _calMonth.month + 1,
                              1,
                            );
                          })
                        : null,
                    onToday: () => setState(() {
                      final d = DateTime.tryParse(_today) ?? DateTime.now();
                      _calMonth = DateTime(d.year, d.month, 1);
                      _dayFilter = _today;
                    }),
                    onPick: (key) => setState(() {
                      _dayFilter = _dayFilter == key ? null : key;
                    }),
                  ),
                ],
                if (_kind == 'memo') ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 3, 4, 3),
                    decoration: BoxDecoration(
                      color: YC.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: YC.line),
                      boxShadow: YC.shadowSoft,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _quick,
                            minLines: 1,
                            maxLines: 3,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _submitQuick(),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 11,
                              ),
                              hintText: '说一句，不用完整；#标签 也行',
                              hintStyle: TextStyle(
                                fontSize: 12.5,
                                color: YC.ink3,
                              ),
                            ),
                            style: const TextStyle(fontSize: 13, height: 1.5),
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: _submitQuick,
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            width: 34,
                            height: 34,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: YC.sageDeep,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: const Icon(
                              Icons.arrow_upward_rounded,
                              size: 18,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                _YearStatsCard(
                  stats: stats,
                  kind: _kind,
                  year: _statsYear,
                  canNext: _statsYear < now.year,
                  onPrev: _statsYear > 2000
                      ? () => setState(() => _statsYear--)
                      : null,
                  onNext: _statsYear < now.year
                      ? () => setState(() => _statsYear++)
                      : null,
                ),
                if (records.isEmpty) ...[
                  const SizedBox(height: 14),
                  YCard(
                    padding: const EdgeInsets.fromLTRB(20, 26, 20, 26),
                    child: Column(
                      children: [
                        Icon(
                          _kind == 'memo'
                              ? Icons.chat_bubble_outline_rounded
                              : Icons.auto_stories_outlined,
                          size: 30,
                          color: YC.sage,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _dayFilter != null
                              ? '${_dayTitle(_dayFilter!)}还没有记录，可以补写一条。'
                              : (_tagFilter != null
                                    ? '这个标签下还没有记录。'
                                    : (_kind == 'all'
                                          ? '这里还空着，写下第一条吧。'
                                          : '还没有${_label(_kind)}，想到什么就记下来。')),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: YC.ink2,
                            height: 1.6,
                          ),
                        ),
                        const SizedBox(height: 13),
                        YButton(
                          text: _dayFilter != null
                              ? '补写这一天'
                              : (_kind == 'memo'
                                    ? '记一条碎碎念'
                                    : (_kind == 'review' ? '写复盘' : '写日记')),
                          icon: Icons.edit_outlined,
                          onTap: () =>
                              _compose(presetDate: _dayFilter),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  SectionTitle(
                    _dayFilter != null
                        ? '${_dayTitle(_dayFilter!)} · 共 ${records.length} 条'
                        : '共 ${records.length} 条',
                    trailing: _dayFilter != null ? '补写这一天 ›' : null,
                    onTrailing: _dayFilter != null
                        ? () => _compose(presetDate: _dayFilter)
                        : null,
                  ),
                  for (final record in records) ...[
                    const SizedBox(height: 8),
                    _RecordCard(
                      record: record,
                      onTap: () => _compose(record: record),
                      onDelete: () => _delete(record),
                    ),
                  ],
                ],
                if (_kind == 'memo') ...[
                  const SizedBox(height: 14),
                  Center(
                    child: Text(
                      '这些不进待办，不计入任务统计。\n想让我记住的，说「记一下」。',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: YC.ink3,
                        height: 1.65,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 90),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _compose(presetDate: _dayFilter),
        backgroundColor: YC.sageDeep,
        foregroundColor: Colors.white,
        child: const Icon(Icons.edit_rounded),
      ),
    );
  }
}

String _fmtDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _dayTitle(String key) {
  final parts = key.split('-');
  if (parts.length != 3) return key;
  final m = int.tryParse(parts[1]) ?? 0;
  final d = int.tryParse(parts[2]) ?? 0;
  final date = DateTime.tryParse(key);
  final week = date == null
      ? ''
      : ' ${const ['周一', '周二', '周三', '周四', '周五', '周六', '周日'][date.weekday - 1]}';
  return '$m月$d日$week';
}

(Color, Color) _moodColors(String mood) => switch (mood) {
  '挺好' => (YC.sageSoft, YC.sageDeep),
  '平静' => (YC.toneBlueBg, YC.toneBlueInk),
  '有点累' => (YC.apricotSoft, YC.toneApricotInk),
  '不想说话' => (YC.orangeSoft, YC.lifeMemoInk),
  _ => (YC.oat, YC.ink2),
};

class _RecordDraft {
  const _RecordDraft({
    required this.content,
    required this.mood,
    required this.date,
  });

  final String content;
  final String mood;
  final String date;
}

class _RecordEditorSheet extends StatefulWidget {
  const _RecordEditorSheet({
    required this.kind,
    required this.editing,
    required this.initialContent,
    required this.initialMood,
    required this.initialDate,
  });

  final String kind;
  final bool editing;
  final String initialContent;
  final String initialMood;
  final String initialDate;

  @override
  State<_RecordEditorSheet> createState() => _RecordEditorSheetState();
}

class _RecordEditorSheetState extends State<_RecordEditorSheet> {
  late final TextEditingController _controller;
  late String _mood;
  late String _date;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialContent);
    _mood = widget.kind == 'diary' ? widget.initialMood : '';
    _date = widget.initialDate.isEmpty
        ? _fmtDate(DateTime.now())
        : widget.initialDate;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = DateTime.tryParse(_date) ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(today) ? today : initial,
      firstDate: DateTime(2000, 1, 1),
      lastDate: today,
    );
    if (picked != null && mounted) {
      setState(() => _date = _fmtDate(picked));
    }
  }

  void _save() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      showToast(context, '写一句也行，不用完整。');
      return;
    }
    Navigator.pop(
      context,
      _RecordDraft(
        content: text,
        mood: widget.kind == 'diary' ? _mood : '',
        date: _date,
      ),
    );
  }

  String get _label => switch (widget.kind) {
    'memo' => '碎碎念',
    'review' => '复盘',
    _ => '日记',
  };

  @override
  Widget build(BuildContext context) {
    final diary = widget.kind == 'diary';
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .9,
        ),
        decoration: BoxDecoration(
          color: YC.cream2,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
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
                  widget.editing ? '修改$_label' : '写一条$_label',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  switch (widget.kind) {
                    'diary' => '把今天发生的事和感受留在这里，也可以选一个此刻的心情。',
                    'review' => '记下今天完成了什么、哪里不容易，以及明天想怎么照顾自己。',
                    _ => '记下念头、灵感或片刻心情；也可以用 #标签 开头。',
                  },
                  style: TextStyle(
                    fontSize: 11,
                    color: YC.ink3,
                    height: 1.6,
                  ),
                ),
                if (diary) ...[
                  const SizedBox(height: 13),
                  Text(
                    '此刻的心情（可选）',
                    style: TextStyle(
                      fontSize: 11,
                      color: YC.ink3,
                      letterSpacing: .3,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final mood in moodOptions)
                        GestureDetector(
                          onTap: () => setState(
                            () => _mood = _mood == mood ? '' : mood,
                          ),
                          behavior: HitTestBehavior.opaque,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: _mood == mood
                                  ? _moodColors(mood).$1
                                  : YC.oat,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: _mood == mood
                                    ? _moodColors(mood).$2
                                    : Colors.transparent,
                              ),
                            ),
                            child: Text(
                              mood,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: _mood == mood
                                    ? _moodColors(mood).$2
                                    : YC.ink2,
                                fontWeight: _mood == mood
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  '记在哪一天',
                  style: TextStyle(
                    fontSize: 11,
                    color: YC.ink3,
                    letterSpacing: .3,
                  ),
                ),
                const SizedBox(height: 7),
                GestureDetector(
                  onTap: _pickDate,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: YC.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: YC.line),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.event_outlined,
                          size: 16,
                          color: YC.ink3,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _dayTitle(_date),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: YC.ink,
                            ),
                          ),
                        ),
                        Text(
                          _date,
                          style: TextStyle(fontSize: 10.5, color: YC.ink3),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.edit_calendar_outlined,
                          size: 15,
                          color: YC.ink3,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: YC.card,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: YC.line),
                  ),
                  child: TextField(
                    controller: _controller,
                    autofocus: !widget.editing,
                    minLines: 5,
                    maxLines: 10,
                    maxLength: 3000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: switch (widget.kind) {
                        'diary' => '今天发生了什么？此刻有什么感受……',
                        'review' =>
                          '今天我完成了……\n有一件不容易的事是……\n明天我想先……',
                        _ =>
                          '碎碎念：窗外的桂花开花了。\n#生活 今天终于开始行动了。',
                      },
                      hintStyle: TextStyle(
                        color: YC.muted,
                        fontSize: 13,
                      ),
                      counterStyle: TextStyle(
                        fontSize: 10,
                        color: YC.ink3,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: YButton(
                        text: '先不写了',
                        ghost: true,
                        onTap: () => Navigator.pop(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: YButton(
                        text: widget.editing ? '保存修改' : '存下来',
                        icon: Icons.check_rounded,
                        onTap: _save,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthCalendarCard extends StatelessWidget {
  const _MonthCalendarCard({
    required this.month,
    required this.today,
    required this.markedDays,
    required this.selectedDay,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    required this.onPick,
  });

  final DateTime month;
  final String today;
  final Set<String> markedDays;
  final String? selectedDay;
  final VoidCallback onPrev;
  final VoidCallback? onNext;
  final VoidCallback onToday;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = first.weekday - 1;
    final monthPrefix =
        '${month.year}-${month.month.toString().padLeft(2, '0')}-';
    final monthCount = markedDays
        .where((d) => d.startsWith(monthPrefix))
        .length;
    final cells = <Widget>[
      for (var i = 0; i < leading; i++) const SizedBox.shrink(),
      for (var day = 1; day <= daysInMonth; day++)
        _CalendarDay(
          key: ValueKey('$monthPrefix${day.toString().padLeft(2, '0')}'),
          day: day,
          dateKey: '$monthPrefix${day.toString().padLeft(2, '0')}',
          isToday:
              '$monthPrefix${day.toString().padLeft(2, '0')}' == today,
          hasRecord: markedDays.contains(
            '$monthPrefix${day.toString().padLeft(2, '0')}',
          ),
          selected:
              '$monthPrefix${day.toString().padLeft(2, '0')}' ==
              selectedDay,
          onTap: () => onPick(
            '$monthPrefix${day.toString().padLeft(2, '0')}',
          ),
        ),
    ];
    return YCard(
      padding: const EdgeInsets.fromLTRB(13, 10, 13, 12),
      child: Column(
        children: [
          Row(
            children: [
              _CalNavButton(
                icon: Icons.chevron_left_rounded,
                onTap: onPrev,
              ),
              const SizedBox(width: 4),
              Text(
                '${month.year} 年 ${month.month} 月',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              _CalNavButton(
                icon: Icons.chevron_right_rounded,
                onTap: onNext,
              ),
              const Spacer(),
              if (monthCount > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    '本月 $monthCount 天有记录',
                    style: TextStyle(fontSize: 10, color: YC.ink3),
                  ),
                ),
              GestureDetector(
                onTap: onToday,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: YC.sageSoft,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '今天',
                    style: TextStyle(
                      fontSize: 10,
                      color: YC.sageDeep,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final w in const ['一', '二', '三', '四', '五', '六', '日'])
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: TextStyle(fontSize: 9.5, color: YC.ink3),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.05,
            children: cells,
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: YC.apricot,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '有记录的日子 · 点一天只看那天',
                style: TextStyle(fontSize: 9.5, color: YC.ink3),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CalNavButton extends StatelessWidget {
  const _CalNavButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Icon(
        icon,
        size: 20,
        color: onTap == null ? YC.faint : YC.ink2,
      ),
    ),
  );
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay({
    super.key,
    required this.day,
    required this.dateKey,
    required this.isToday,
    required this.hasRecord,
    required this.selected,
    required this.onTap,
  });

  final int day;
  final String dateKey;
  final bool isToday;
  final bool hasRecord;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: selected
              ? YC.sageDeep
              : (isToday ? YC.sageSoft : Colors.transparent),
          borderRadius: BorderRadius.circular(10),
          border: isToday && !selected
              ? Border.all(color: YC.sage)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$day',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected || isToday
                    ? FontWeight.w600
                    : FontWeight.w400,
                color: selected
                    ? Colors.white
                    : (isToday ? YC.sageDeep : YC.ink2),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 4.5,
              height: 4.5,
              decoration: BoxDecoration(
                color: hasRecord
                    ? (selected ? Colors.white : YC.apricot)
                    : Colors.transparent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _YearStatsCard extends StatelessWidget {
  const _YearStatsCard({
    required this.stats,
    required this.kind,
    required this.year,
    required this.canNext,
    required this.onPrev,
    required this.onNext,
  });

  final LifeYearStats stats;
  final String kind;
  final int year;
  final bool canNext;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final maxMonth = stats.maxMonthCount;
    return YCard(
      padding: const EdgeInsets.fromLTRB(15, 12, 15, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 25,
                height: 25,
                decoration: BoxDecoration(
                  color: YC.sageSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome_outlined,
                  size: 13,
                  color: YC.sageDeep,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '橘岁满读到的 · 只在你说可以时，我才会读',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: YC.sageDeep,
                    letterSpacing: .2,
                  ),
                ),
              ),
              _CalNavButton(icon: Icons.chevron_left_rounded, onTap: onPrev),
              GestureDetector(
                onTap: canNext ? onNext : null,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: YC.oat,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$year 年',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: YC.ink2,
                    ),
                  ),
                ),
              ),
              _CalNavButton(icon: Icons.chevron_right_rounded, onTap: onNext),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _StatNumber(value: '${stats.total}', unit: '条记录'),
              const SizedBox(width: 16),
              _StatNumber(value: '${stats.activeDays}', unit: '天有落笔'),
              const SizedBox(width: 16),
              _StatNumber(value: '${stats.totalChars}', unit: '字'),
            ],
          ),
          if (kind == 'all' && stats.total > 0) ...[
            const SizedBox(height: 6),
            Text(
              '日记 ${stats.kindCounts['diary'] ?? 0} 篇 · '
              '碎碎念 ${stats.kindCounts['memo'] ?? 0} 条 · '
              '复盘 ${stats.kindCounts['review'] ?? 0} 篇',
              style: TextStyle(fontSize: 10.5, color: YC.ink2),
            ),
          ],
          if (maxMonth > 0) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 43,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 12; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              height: stats.monthCounts[i] == 0
                                  ? 3
                                  : (28 * stats.monthCounts[i] / maxMonth)
                                        .clamp(4, 28)
                                        .toDouble(),
                              decoration: BoxDecoration(
                                color: stats.monthCounts[i] == 0
                                    ? YC.progressTrack
                                    : YC.sage,
                                borderRadius: BorderRadius.circular(2.5),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontSize: 7.5,
                                color: YC.ink3,
                                height: 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (stats.moodCounts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in stats.moodCounts.entries)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _moodColors(entry.key).$1,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '${entry.key} ${entry.value} 次',
                      style: TextStyle(
                        fontSize: 9.5,
                        color: _moodColors(entry.key).$2,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 9),
          Text(
            lifeYearInsight(stats),
            style: TextStyle(
              fontSize: 11.5,
              color: YC.ink2,
              height: 1.75,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatNumber extends StatelessWidget {
  const _StatNumber({required this.value, required this.unit});

  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(
        value,
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w600,
          color: YC.ink,
        ),
      ),
      const SizedBox(width: 3),
      Text(unit, style: TextStyle(fontSize: 10, color: YC.ink3)),
    ],
  );
}

class _ToolChip extends StatelessWidget {
  const _ToolChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: selected ? YC.sageSoft : YC.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: selected ? YC.sage : YC.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: selected ? YC.sageDeep : YC.ink2),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: selected ? YC.sageDeep : YC.ink2,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    ),
  );
}

class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: selected ? YC.sageSoft : YC.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: selected ? YC.sage : YC.line),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          color: selected ? YC.sageDeep : YC.ink2,
        ),
      ),
    ),
  );
}

class _KindTab extends StatelessWidget {
  const _KindTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? YC.card : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          boxShadow: selected ? YC.shadowSoft : null,
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: selected ? YC.sageDeep : YC.ink2,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    ),
  );
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.record,
    required this.onTap,
    required this.onDelete,
  });

  final Map<String, dynamic> record;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final kind = record['kind'] as String? ?? 'diary';
    final memo = kind == 'memo';
    final label = switch (kind) {
      'memo' => '碎碎念',
      'review' => '复盘',
      _ => '日记',
    };
    final content = record['content'] as String? ?? '';
    final created = DateTime.tryParse(record['createdAt'] as String? ?? '');
    final time = created == null
        ? ''
        : '  ${created.hour.toString().padLeft(2, '0')}:${created.minute.toString().padLeft(2, '0')}';
    final day = recordDayKey(record);
    final when = '$day$time'.trim();
    final mood = recordMood(record);
    final reply = recordReply(record);
    return YCard(
      padding: const EdgeInsets.fromLTRB(15, 13, 9, 12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: memo ? YC.orangeSoft : YC.sageSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    color: memo ? YC.lifeMemoInk : YC.sageDeep,
                  ),
                ),
              ),
              if (mood != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _moodColors(mood).$1,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    mood,
                    style: TextStyle(
                      fontSize: 10,
                      color: _moodColors(mood).$2,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  when,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: YC.ink3),
                ),
              ),
              IconButton(
                onPressed: onDelete,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: YC.ink3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              content,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: YC.ink, height: 1.7),
            ),
          ),
          if (reply != null) ...[
            const SizedBox(height: 9),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipOval(
                    child: Image.asset(
                      catFace,
                      width: 20,
                      height: 20,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => Container(
                        width: 20,
                        height: 20,
                        color: YC.sageSoft,
                        child: Icon(
                          Icons.pets_rounded,
                          size: 12,
                          color: YC.sageDeep,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: YC.sageTint,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: YC.line),
                      ),
                      child: Text(
                        reply,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: YC.ink2,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text('点开修改', style: TextStyle(fontSize: 9.5, color: YC.ink3)),
        ],
      ),
    );
  }
}
