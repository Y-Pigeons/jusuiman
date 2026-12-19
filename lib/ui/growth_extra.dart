import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/extras.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/goal_pace.dart';
import '../util/time.dart';
import 'widgets.dart';

/* ------------------------------------------------------------------ *
 * 成长 · 目标 / 数据
 * ------------------------------------------------------------------ */

/* ---------------- 目标 ---------------- */

class GrowthGoalsView extends StatelessWidget {
  const GrowthGoalsView({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    final goals = store.goals;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          '我的目标',
          trailing: goals.isEmpty ? null : '＋ 新建',
          onTrailing: () => showGoalEditor(context, store),
        ),
        if (goals.isEmpty)
          YCard(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const EmptyLine('还没有目标。想推进的事，可以放一个在这里。'),
                const SizedBox(height: 8),
                YButton(
                  text: '新建一个目标追踪',
                  icon: Icons.add_rounded,
                  onTap: () => showGoalEditor(context, store),
                ),
              ],
            ),
          )
        else
          for (final goal in goals)
            Padding(
              key: ValueKey('goal-wrap-${goal.id}'),
              padding: const EdgeInsets.only(bottom: 10),
              child: _GoalCard(
                key: ValueKey('goal-${goal.id}'),
                store: store,
                goal: goal,
              ),
            ),
        if (goals.isNotEmpty) ...[
          const SizedBox(height: 2),
          YButton(
            text: '新建一个目标追踪',
            ghost: true,
            icon: Icons.add_rounded,
            onTap: () => showGoalEditor(context, store),
          ),
        ],
      ],
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({super.key, required this.store, required this.goal});

  final Store store;
  final GoalItem goal;

  @override
  Widget build(BuildContext context) {
    final lastLog = goal.logs.isEmpty ? null : goal.logs.last;
    final subtitle = goalSubtitle(goal);
    return YCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: YC.ink3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Pill(
                goal.structured
                    ? (goal.finished ? '完成' : '${goal.percent}%')
                    : '进行中',
                color: goal.finished ? Colors.white : YC.sageDeep,
                background: goal.finished ? YC.sageDeep : YC.sageSoft,
              ),
            ],
          ),
          if (goal.structured) ...[
            const SizedBox(height: 11),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: goal.ratio,
                minHeight: 7,
                backgroundColor: YC.progressTrack,
                valueColor: AlwaysStoppedAnimation(
                  goal.finished ? YC.sageDeep : YC.sage,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              goal.finished
                  ? '这一程走完了，可以给自己留一句。'
                  : goalPaceText(goal),
              style: TextStyle(
                fontSize: 10.5,
                color: YC.ink3,
                height: 1.6,
              ),
            ),
          ],
          if (lastLog != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: YC.sageTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: YC.line),
              ),
              clipBehavior: Clip.antiAlias,
              // 这行日志块在 ListView 的无限高度约束下布局；
              // IntrinsicHeight 给 stretch 的色条一个确定高度，避免
              // "BoxConstraints forces an infinite height" 导致整张卡渲染失败。
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(width: 3, color: YC.sage),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(9, 8, 10, 8),
                        child: Text(
                          '「${lastLog['content'] as String? ?? ''}」',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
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
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              _MiniButton(
                text: '记一笔',
                onTap: () => showGoalLogSheet(context, store, goal),
              ),
              const SizedBox(width: 7),
              _MiniButton(
                text: goal.logs.isEmpty ? '看日志' : '日志 ${goal.logs.length}',
                onTap: () => showGoalLogsSheet(context, store, goal),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => showGoalEditor(context, store, goal: goal),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Icon(
                    Icons.edit_outlined,
                    size: 16,
                    color: YC.ink3,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: YC.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: YC.line),
        ),
        child: Text(
          text,
          style: TextStyle(fontSize: 10.5, color: YC.ink2),
        ),
      ),
    );
  }
}

/* ---------------- 目标：新建 / 编辑 ---------------- */

Future<void> showGoalEditor(
  BuildContext context,
  Store store, {
  GoalItem? goal,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _GoalEditorSheet(store: store, goal: goal),
  );
}

class _GoalEditorSheet extends StatefulWidget {
  const _GoalEditorSheet({required this.store, this.goal});

  final Store store;
  final GoalItem? goal;

  @override
  State<_GoalEditorSheet> createState() => _GoalEditorSheetState();
}

class _GoalEditorSheetState extends State<_GoalEditorSheet> {
  late final TextEditingController _title;
  late final TextEditingController _target;
  late final TextEditingController _progress;
  late final TextEditingController _unit;
  late final TextEditingController _note;
  late String _kind;
  late String _deadline;

  bool get _editing => widget.goal != null;

  @override
  void initState() {
    super.initState();
    final g = widget.goal;
    _title = TextEditingController(text: g?.title ?? '');
    _kind = g?.kind == 'structured' ? 'structured' : 'free';
    _target = TextEditingController(
      text: g == null || g.target <= 0 ? '' : '${g.target}',
    );
    _progress = TextEditingController(
      text: g == null || g.progress <= 0 ? '0' : '${g.progress}',
    );
    _unit = TextEditingController(text: g?.unit ?? '节');
    _note = TextEditingController(text: g?.note ?? '');
    _deadline = g?.deadline ?? '';
  }

  @override
  void dispose() {
    _title.dispose();
    _target.dispose();
    _progress.dispose();
    _unit.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_deadline) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
      helpText: '选一个截止日（可以不选）',
    );
    if (picked != null) {
      setState(() => _deadline = dayKey(picked));
    }
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showToast(context, '给目标起个名字吧，比如「毕业论文」。');
      return;
    }
    int target = 0;
    int progress = 0;
    if (_kind == 'structured') {
      target = int.tryParse(_target.text.trim()) ?? 0;
      if (target <= 0) {
        showToast(context, '结构式目标要填总共有多少节 / 次。');
        return;
      }
      progress = int.tryParse(_progress.text.trim()) ?? 0;
      if (progress < 0) progress = 0;
      if (progress > target) progress = target;
    }
    final unit = _unit.text.trim().isEmpty ? '节' : _unit.text.trim();
    if (_editing) {
      widget.store.updateGoal(
        widget.goal!,
        title: title,
        kind: _kind,
        target: target,
        progress: progress,
        unit: unit,
        note: _note.text,
        deadline: _deadline,
      );
      Navigator.of(context).pop();
      showToast(context, '目标改好了。');
    } else {
      widget.store.addGoal(
        title: title,
        kind: _kind,
        target: target,
        unit: unit,
        note: _note.text,
        deadline: _deadline,
      );
      Navigator.of(context).pop();
      showToast(context, '目标建好了，先走一小步。');
    }
  }

  Future<void> _delete() async {
    final goal = widget.goal;
    if (goal == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: YC.cream2,
        title: const Text('删除这个目标？', style: TextStyle(fontSize: 16)),
        content: Text(
          '「${goal.title}」和它的 ${goal.logs.length} 条进展日志都会删掉，删了就找不回来了。',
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
    widget.store.deleteGoal(goal);
    Navigator.of(context).pop();
    showToast(context, '目标删掉了。');
  }

  @override
  Widget build(BuildContext context) {
    return ExtraSheetFrame(
      title: _editing ? '编辑目标' : '新建目标',
      subtitle: _editing ? '改改方向、进度或截止日都行' : '想推进什么？不用一次说得很完整',
      children: [
        const ExtraFieldLabel('目标叫什么'),
        ExtraBoxedField(controller: _title, hint: '例如 毕业论文 / 《原则》共读', maxLength: 40),
        const ExtraFieldLabel('想怎么推进'),
        ExtraWarp(
          children: [
            ExtraPickChip(
              label: '自由式',
              selected: _kind == 'free',
              onTap: () => setState(() => _kind = 'free'),
            ),
            ExtraPickChip(
              label: '结构式',
              selected: _kind == 'structured',
              onTap: () => setState(() => _kind = 'structured'),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 7, 2, 0),
          child: Text(
            _kind == 'structured'
                ? '分成固定的节 / 章 / 次，能看到百分比。'
                : '不拆章节，每次记一笔进展，适合写论文这种。',
            style: TextStyle(fontSize: 11, color: YC.ink3, height: 1.5),
          ),
        ),
        if (_kind == 'structured') ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ExtraFieldLabel('一共多少'),
                    ExtraBoxedField(
                      controller: _target,
                      hint: '28',
                      keyboardType: TextInputType.number,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ExtraFieldLabel('单位'),
                    ExtraBoxedField(controller: _unit, hint: '节', maxLength: 4),
                  ],
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ExtraFieldLabel('已完成'),
                    ExtraBoxedField(
                      controller: _progress,
                      hint: '0',
                      keyboardType: TextInputType.number,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        const ExtraFieldLabel('截止日（可以不选）'),
        ExtraDateBox(
          date: _deadline,
          hint: '没有截止日',
          onTap: _pickDeadline,
          onClear: _deadline.isEmpty
              ? null
              : () => setState(() => _deadline = ''),
        ),
        const ExtraFieldLabel('给自己的一句话（可选）'),
        ExtraBoxedField(controller: _note, hint: '为什么想推进它？', maxLength: 60),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: YButton(
            text: _editing ? '保存修改' : '建好了',
            icon: Icons.check_rounded,
            onTap: _save,
          ),
        ),
        if (_editing) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: YButton(
              text: '删除这个目标',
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

/* ---------------- 目标：记进展 / 日志 ---------------- */

Future<void> showGoalLogSheet(
  BuildContext context,
  Store store,
  GoalItem goal,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _GoalLogSheet(store: store, goal: goal),
  );
}

class _GoalLogSheet extends StatefulWidget {
  const _GoalLogSheet({required this.store, required this.goal});

  final Store store;
  final GoalItem goal;

  @override
  State<_GoalLogSheet> createState() => _GoalLogSheetState();
}

class _GoalLogSheetState extends State<_GoalLogSheet> {
  late final TextEditingController _content = TextEditingController();
  int _delta = 0;

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  void _save() {
    final text = _content.text.trim();
    if (text.isEmpty && _delta == 0) {
      showToast(context, '写一句进展，或者选「推进一点」。');
      return;
    }
    widget.store.addGoalLog(widget.goal, text, delta: _delta);
    Navigator.of(context).pop();
    showToast(
      context,
      _delta > 0 ? '记下了，往前走了 $_delta ${widget.goal.unit}。' : '记下了这一笔。',
    );
  }

  @override
  Widget build(BuildContext context) {
    final goal = widget.goal;
    return ExtraSheetFrame(
      title: '记一笔进展',
      subtitle: goal.title,
      children: [
        if (goal.structured) ...[
          const ExtraFieldLabel('这次推进了多少'),
          ExtraWarp(
            children: [
              ExtraPickChip(
                label: '只记一笔',
                selected: _delta == 0,
                onTap: () => setState(() => _delta = 0),
              ),
              for (final n in [1, 2, 3])
                ExtraPickChip(
                  label: '+$n ${goal.unit}',
                  selected: _delta == n,
                  onTap: () => setState(() => _delta = n),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        const ExtraFieldLabel('发生了什么'),
        ExtraBoxedField(
          controller: _content,
          hint: goal.structured ? '例如：读完第 3 章，做了两页笔记。' : '例如：写完文献综述，还剩两段。',
          maxLines: 4,
          maxLength: 300,
          autofocus: true,
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: YButton(text: '存下来', icon: Icons.check_rounded, onTap: _save),
        ),
      ],
    );
  }
}

Future<void> showGoalLogsSheet(
  BuildContext context,
  Store store,
  GoalItem goal,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _GoalLogsSheet(store: store, goal: goal),
  );
}

class _GoalLogsSheet extends StatelessWidget {
  const _GoalLogsSheet({required this.store, required this.goal});

  final Store store;
  final GoalItem goal;

  Future<void> _delete(BuildContext context, Map<String, dynamic> log) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: YC.cream2,
        title: const Text('删掉这条进展？', style: TextStyle(fontSize: 16)),
        content: Text(
          '只删这条记录，已经推进的进度不会退回去。',
          style: TextStyle(fontSize: 12, color: YC.ink2, height: 1.6),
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
    if (ok == true) store.deleteGoalLog(goal, log['id'] as String);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final logs = goal.logs.reversed.toList();
        return ExtraSheetFrame(
          title: '${goal.title} · 进展',
          subtitle: goal.structured
              ? '已完成 ${goal.progress} / ${goal.target} ${goal.unit}'
              : '自由式 · 记下每次推进',
          children: [
            if (logs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: EmptyLine('还没有进展记录，记一笔试试。'),
              )
            else
              for (final log in logs)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  decoration: BoxDecoration(
                    color: YC.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: YC.line),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  (log['date'] as String? ?? '').length >= 10
                                      ? (log['date'] as String).substring(5)
                                      : (log['date'] as String? ?? ''),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: YC.ink3,
                                  ),
                                ),
                                if ((log['delta'] as num?)?.toInt() != null &&
                                    (log['delta'] as num).toInt() != 0) ...[
                                  const SizedBox(width: 6),
                                  Pill(
                                    '+${(log['delta'] as num).toInt()} ${goal.unit}',
                                    color: YC.sageDeep,
                                    background: YC.sageSoft,
                                  ),
                                ],
                              ],
                            ),
                            if ((log['content'] as String? ?? '').isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                log['content'] as String,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: YC.ink2,
                                  height: 1.6,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _delete(context, log),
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
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: YButton(
                text: '再记一笔',
                ghost: true,
                icon: Icons.add_rounded,
                onTap: () {
                  Navigator.of(context).pop();
                  showGoalLogSheet(context, store, goal);
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/* ---------------- 数据 ---------------- */

class GrowthDataView extends StatelessWidget {
  const GrowthDataView({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    final today = store.today;
    final now = DateTime.now();
    final weekStart = startOfWeek(now);
    final weekStartKey = dayKey(weekStart);
    final doneToday = store.tasks
        .where((t) => !t.isRepeatDef && t.date == today && t.done)
        .length;
    final focusToday = store.minutesOn(today);
    final openCount = store.openTasks.length;

    final weekSessions = store.sessions
        .where((s) => s.date.compareTo(weekStartKey) >= 0 && s.date.compareTo(today) <= 0)
        .toList();
    final weekFocus = weekSessions.fold<int>(0, (a, s) => a + s.min);
    final tagMinutes = <String, int>{};
    for (final s in weekSessions) {
      final tag = store.byId(s.taskId)?.tag ?? '自由专注';
      tagMinutes[tag] = (tagMinutes[tag] ?? 0) + s.min;
    }
    final tags = tagMinutes.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final weekTasks = store.visibleTasks
        .where(
          (t) =>
              t.date.compareTo(weekStartKey) >= 0 &&
              t.date.compareTo(today) <= 0,
        )
        .toList();
    final weekDone = weekTasks.where((t) => t.done).length;
    final weekRate = weekTasks.isEmpty ? 0 : (weekDone / weekTasks.length * 100).round();

    final habitRate = _habitRate(store, now);
    final monthStats = store.ledger.monthStats(today.substring(0, 7));
    final diaries = store.lifeRecords.where((r) => r['kind'] == 'diary').length;
    final memos = store.lifeRecords.where((r) => r['kind'] == 'memo').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YCard(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '今天 · 实时',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  Text(
                    '和任务 / 专注 / 习惯读同一份数据',
                    style: TextStyle(fontSize: 9.5, color: YC.ink3),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  _LiveNumber(value: '$doneToday', label: '件完成'),
                  const SizedBox(width: 22),
                  _LiveNumber(value: '$focusToday', label: '分钟专注'),
                  const SizedBox(width: 22),
                  _LiveNumber(value: '$openCount', label: '件待做'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        YCard(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '本周时间分配',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  Text(
                    weekFocus >= 60
                        ? '共 ${(weekFocus / 60).toStringAsFixed(1).replaceAll('.0', '')} 小时'
                        : '共 $weekFocus 分钟',
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              if (weekFocus <= 0)
                const EmptyLine('这周还没有专注记录，开始一段就长出来了。')
              else ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: SizedBox(
                    height: 9,
                    child: Row(
                      children: [
                        for (var i = 0; i < tags.length && i < 5; i++)
                          Expanded(
                            flex: tags[i].value,
                            child: Container(color: _tagColor(i)),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < tags.length && i < 5; i++)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: _tagColor(i),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${tags[i].key} ${(tags[i].value / weekFocus * 100).round()}%',
                            style: TextStyle(fontSize: 10, color: YC.ink2),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 9),
        Row(
          children: [
            Expanded(
              child: _StatBox(
                value: weekTasks.isEmpty ? '—' : '$weekRate%',
                label: '本周完成率',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatBox(value: '$weekDone', label: '本周完成'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatBox(
                value: '${store.carriedTasks.length}',
                label: '件顺延',
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        YCard(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '本周时间去哪了',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              _WeekBars(store: store, now: now),
            ],
          ),
        ),
        const SizedBox(height: 9),
        YCard(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '最近 4 周完成率',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              _FourWeekBars(store: store, now: now),
            ],
          ),
        ),
        const SizedBox(height: 9),
        YCard(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '生活的一角',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  Text(
                    '只在本机',
                    style: TextStyle(fontSize: 9.5, color: YC.ink3),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _TinyStat(
                    label: '习惯完成率',
                    value: habitRate < 0 ? '还没习惯' : '$habitRate%',
                  ),
                  _TinyStat(
                    label: '本月支出',
                    value: monthStats.expenseCount == 0
                        ? '还没记'
                        : '¥${(monthStats.expenseMinor / 100).toStringAsFixed(0)}',
                  ),
                  _TinyStat(label: '日记', value: '$diaries 篇'),
                  _TinyStat(label: '碎碎念', value: '$memos 条'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        YCard(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '橘岁满看见的',
                style: TextStyle(
                  fontSize: 10.5,
                  color: YC.sageDeep,
                  letterSpacing: .5,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                _insight(
                  store: store,
                  now: now,
                  weekTasks: weekTasks.length,
                  weekDone: weekDone,
                  weekFocus: weekFocus,
                  habitRate: habitRate,
                ),
                style: TextStyle(
                  fontSize: 12,
                  color: YC.ink2,
                  height: 1.85,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            '所有统计只在本机计算，不上传',
            style: TextStyle(fontSize: 10, color: YC.ink3),
          ),
        ),
      ],
    );
  }

  Color _tagColor(int i) {
    final colors = [
      YC.sage,
      kTagColor['学习'] ?? YC.sage,
      YC.apricot,
      const Color(0xFFC5B7A0),
      YC.orange,
    ];
    return colors[i % colors.length];
  }

  static int _habitRate(Store store, DateTime now) {
    final habits = store.habits.where((h) => !h.archived).toList();
    if (habits.isEmpty) return -1;
    var expected = 0;
    var done = 0;
    for (var i = 0; i < 7; i++) {
      final d = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: i));
      for (final h in habits) {
        if (!h.matchesDate(d)) continue;
        expected++;
        if (h.countOn(dayKey(d)) > 0) done++;
      }
    }
    if (expected == 0) return -1;
    return (done / expected * 100).round();
  }

  static String _insight({
    required Store store,
    required DateTime now,
    required int weekTasks,
    required int weekDone,
    required int weekFocus,
    required int habitRate,
  }) {
    if (weekTasks == 0) {
      return '这周还没排任务。可以先写一件最小的事，不用把整周填满。';
    }
    final perDay = <int, int>{};
    final donePerDay = <int, int>{};
    final start = startOfWeek(now);
    final today = DateTime(now.year, now.month, now.day);
    for (final t in store.visibleTasks) {
      final d = DateTime.tryParse(t.date);
      if (d == null) continue;
      if (d.isBefore(start) || d.isAfter(today)) continue;
      perDay[d.weekday] = (perDay[d.weekday] ?? 0) + 1;
      if (t.done) donePerDay[d.weekday] = (donePerDay[d.weekday] ?? 0) + 1;
    }
    if (perDay.isNotEmpty) {
      final busiest = perDay.entries.reduce((a, b) => a.value >= b.value ? a : b);
      final done = donePerDay[busiest.key] ?? 0;
      if (busiest.value >= 4 && done * 2 < busiest.value) {
        return '周${weekCn[busiest.key % 7]}你排了 ${busiest.value} 件，完成 $done 件。'
            '不一定是懒，可能是排太满。下周试试给那天留白到 3 件。';
      }
    }
    final focusText = weekFocus >= 60
        ? '${(weekFocus / 60).toStringAsFixed(1).replaceAll('.0', '')} 小时'
        : '$weekFocus 分钟';
    final buf = StringBuffer('这周完成 $weekDone 件，专注 $focusText。');
    if (habitRate >= 0) {
      buf.write(habitRate >= 70
          ? '习惯也守得不错，$habitRate%。'
          : '习惯完成 $habitRate%，不用追满，明天补一小格也算。');
    }
    buf.write('数据只是照个镜子，不是考核。');
    return buf.toString();
  }
}

class _LiveNumber extends StatelessWidget {
  const _LiveNumber({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w300,
            letterSpacing: -.4,
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 10, color: YC.ink3)),
      ],
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.value, required this.label});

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

class _TinyStat extends StatelessWidget {
  const _TinyStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: YC.sageTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: YC.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: TextStyle(fontSize: 10, color: YC.ink3)),
          const SizedBox(width: 7),
          Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: YC.ink2,
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.store, required this.now});

  final Store store;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final start = startOfWeek(now);
    final values = <int>[];
    final labels = <String>[];
    for (var i = 0; i < 7; i++) {
      final d = start.add(Duration(days: i));
      values.add(store.minutesOn(dayKey(d)));
      labels.add(weekCn[d.weekday % 7]);
    }
    final top = values.fold<int>(0, (a, b) => a > b ? a : b);
    return SizedBox(
      height: 86,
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
                          heightFactor: _factor(values[i], top),
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: values[i] >= 60 ? YC.sage : YC.sageSoft,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(5),
                                bottom: Radius.circular(3),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      labels[i],
                      style: TextStyle(fontSize: 8.5, color: YC.ink3),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  double _factor(int v, int top) {
    if (v <= 0) return 0.03;
    final f = v / (top < 60 ? 60 : top);
    return f < .08 ? .08 : f;
  }
}

class _FourWeekBars extends StatelessWidget {
  const _FourWeekBars({required this.store, required this.now});

  final Store store;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final thisWeek = startOfWeek(now);
    final data = <({String label, int rate, bool hi})>[];
    for (var i = 3; i >= 0; i--) {
      final start = thisWeek.subtract(Duration(days: 7 * i));
      final end = start.add(const Duration(days: 6));
      final startKey = dayKey(start);
      final endKey = dayKey(end);
      final tasks = store.visibleTasks
          .where(
            (t) =>
                t.date.compareTo(startKey) >= 0 &&
                t.date.compareTo(endKey) <= 0,
          )
          .toList();
      final done = tasks.where((t) => t.done).length;
      final rate = tasks.isEmpty ? 0 : (done / tasks.length * 100).round();
      data.add((
        label: i == 0 ? '本周' : '${start.month}/${start.day}',
        rate: rate,
        hi: i == 0,
      ));
    }
    final avg = data.isEmpty
        ? 0
        : (data.fold<int>(0, (a, b) => a + b.rate) / data.length).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            '平均 $avg%',
            style: TextStyle(fontSize: 10.5, color: YC.ink3),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 74,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < data.length; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i == data.length - 1 ? 0 : 12),
                    child: Column(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              heightFactor: data[i].rate <= 0
                                  ? .03
                                  : (data[i].rate / 100).clamp(.06, 1.0),
                              child: Container(
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: data[i].hi ? YC.sage : YC.sageSoft,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(5),
                                    bottom: Radius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          data[i].label,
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
    );
  }
}

/* ---------------- 共用小表单 ---------------- */

class ExtraSheetFrame extends StatelessWidget {
  const ExtraSheetFrame({
    required this.title,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .88,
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
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 11,
                      color: YC.ink3,
                      height: 1.6,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ExtraFieldLabel extends StatelessWidget {
  const ExtraFieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 12, 2, 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          color: YC.ink3,
          letterSpacing: .3,
        ),
      ),
    );
  }
}

class ExtraBoxedField extends StatelessWidget {
  const ExtraBoxedField({
    required this.controller,
    required this.hint,
    this.maxLines = 1,
    this.maxLength,
    this.keyboardType,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 2),
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: YC.line),
      ),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        maxLength: maxLength,
        autofocus: autofocus,
        keyboardType: keyboardType,
        style: const TextStyle(fontSize: 13.5, height: 1.5),
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: hint,
          hintStyle: TextStyle(color: YC.muted, fontSize: 12.5),
          counterStyle: TextStyle(fontSize: 9.5, color: YC.ink3),
        ),
      ),
    );
  }
}

class ExtraWarp extends StatelessWidget {
  const ExtraWarp({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 8, runSpacing: 8, children: children);
  }
}

class ExtraPickChip extends StatelessWidget {
  const ExtraPickChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? YC.sageSoft : YC.card,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? YC.sage : YC.line,
            width: selected ? 1.2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? YC.sageDeep : YC.ink2,
          ),
        ),
      ),
    );
  }
}

class ExtraDateBox extends StatelessWidget {
  const ExtraDateBox({
    required this.date,
    required this.hint,
    required this.onTap,
    this.onClear,
  });

  final String date;
  final String hint;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
        decoration: BoxDecoration(
          color: YC.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: YC.line),
        ),
        child: Row(
          children: [
            Icon(Icons.event_outlined, size: 16, color: YC.ink3),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                date.isEmpty ? hint : date,
                style: TextStyle(
                  fontSize: 12.5,
                  color: date.isEmpty ? YC.muted : YC.ink,
                ),
              ),
            ),
            if (onClear != null)
              GestureDetector(
                onTap: onClear,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(Icons.close_rounded, size: 15, color: YC.ink3),
                ),
              )
            else
              Icon(Icons.chevron_right_rounded, size: 18, color: YC.ink3),
          ],
        ),
      ),
    );
  }
}

/// 给「我的」页显示记忆条数用
String memoryCountLabel(Store store) => '${store.memories.length} 条';

/// 给「我的」页显示目标条数用
String goalCountLabel(Store store) => '${store.goals.length} 个';
