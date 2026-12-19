import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/steps.dart';
import 'task_editor_sheet.dart';
import 'widgets.dart';

Future<void> showTaskSheet(
  BuildContext context,
  Store store,
  Task task, {
  void Function(Task? task)? onFocus,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _TaskSheet(store: store, task: task, onFocus: onFocus),
  );
}

class _TaskSheet extends StatefulWidget {
  const _TaskSheet({required this.store, required this.task, this.onFocus});

  final Store store;
  final Task task;
  final void Function(Task? task)? onFocus;

  @override
  State<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<_TaskSheet> {
  Task get t => widget.task;

  void _edit() {
    showTaskEditor(context, widget.store, task: t);
  }

  void _editSeries() {
    final def = widget.store.repeatDefOf(t);
    if (def == null) return;
    showTaskEditor(context, widget.store, task: def);
  }

  Future<void> _delete() async {
    final def = widget.store.repeatDefOf(t);
    if (def != null) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: YC.cream2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('这是重复任务', style: TextStyle(fontSize: 16)),
          content: Text(
            '「${t.title}」${t.repeatLabel}都会出现。要删哪一部分？',
            style: TextStyle(fontSize: 13, height: 1.7, color: YC.ink2),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('算了', style: TextStyle(color: YC.ink3)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('once'),
              child: Text('只删这次', style: TextStyle(color: YC.ink2)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('series'),
              child: Text(
                '删掉整个系列',
                style: TextStyle(color: YC.danger, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      HapticFeedback.mediumImpact();
      if (choice == 'series') {
        widget.store.deleteRepeatSeries(def);
        Navigator.of(context).pop();
        showToast(context, '「${t.title}」整个关掉了。');
      } else {
        widget.store.deleteTask(t);
        Navigator.of(context).pop();
        showToast(context, '这次删掉了，别的日子还在。');
      }
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: YC.cream2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('删除这件任务？', style: TextStyle(fontSize: 16)),
        content: Text(
          '「${t.title}」删掉后不会进任务列表。',
          style: TextStyle(fontSize: 13, height: 1.7, color: YC.ink2),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('先留着', style: TextStyle(color: YC.ink2)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              '删除',
              style: TextStyle(color: YC.danger, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    HapticFeedback.mediumImpact();
    widget.store.deleteTask(t);
    Navigator.of(context).pop();
    showToast(context, '删掉「${t.title}」了。');
  }

  void _toggleDone() {
    HapticFeedback.lightImpact();
    if (t.done) {
      widget.store.unfinish(t);
      showToast(context, '撤回了。还在今天。');
    } else {
      final v = widget.store.finishTask(t);
      showToast(context, v.say);
    }
  }

  void _splitSteps() {
    final list = suggestSteps(t.title);
    widget.store.updateTask(t, steps: list);
    HapticFeedback.selectionClick();
    showToast(context, '拆成 ${list.length} 步了，点一下就算走到。');
  }

  Future<void> _dropOrRestore() async {
    if (t.dropped) {
      widget.store.restoreTask(t);
      HapticFeedback.selectionClick();
      showToast(context, '放回待办了。');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: YC.cream2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('不做了？', style: TextStyle(fontSize: 16)),
        content: Text(
          '「${t.title}」会从待办里放下，不算你欠，也不会留在日程里。',
          style: TextStyle(fontSize: 13, height: 1.7, color: YC.ink2),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('再想想', style: TextStyle(color: YC.ink2)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              '放下',
              style: TextStyle(color: YC.amber, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    HapticFeedback.mediumImpact();
    widget.store.dropTask(t);
    Navigator.of(context).pop();
    showToast(context, '不做了。本猫把它挪走，不算你欠。');
  }

  void _startFocus() {
    final focus = widget.onFocus;
    Navigator.of(context).pop();
    if (focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => focus(t));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final sessions =
            widget.store.sessions.where((s) => s.taskId == t.id).toList();
        final color = kTagColor[t.tag] ?? YC.sage;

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
                Text(
                  '${t.date == widget.store.today ? '今天' : t.date}'
                  '${t.time.isEmpty ? '' : ' ${t.time}'} · ${t.tag}',
                  style: TextStyle(fontSize: 11.5, color: YC.ink3),
                ),
                const SizedBox(height: 6),
                Text(
                  t.title,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    decoration: t.done ? TextDecoration.lineThrough : null,
                    decorationColor: YC.ink3,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Pill(t.tag, color: color, background: color.withValues(alpha: .12)),
                    Pill('${t.dur} 分钟'),
                    Pill(t.time.isEmpty ? '没有提醒' : '到点提醒'),
                    if (widget.store.repeatDefOf(t) != null)
                      Pill(
                        '重复 · ${t.repeatLabel}',
                        color: YC.toneBlueInk,
                        background: YC.toneBlueBg,
                      ),
                    if (t.nag)
                      Pill(
                        '督促中 · 每 ${t.nagEvery} 分钟',
                        color: YC.amber,
                        background: YC.orangeSoft,
                      ),
                    if (t.done)
                      Pill('已完成', color: YC.sageDeep, background: YC.sageSoft),
                  ],
                ),
                if (widget.store.repeatDefOf(t) != null) ...[
                  const SizedBox(height: 12),
                  _SheetAction(
                    text: '编辑重复规则',
                    icon: Icons.repeat_rounded,
                    onTap: _editSeries,
                  ),
                ],
                if (t.steps.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        '拆成几步',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: YC.ink3,
                          letterSpacing: .6,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${t.stepsDoneCount} / ${t.steps.length} 步',
                        style: TextStyle(
                          fontSize: 11,
                          color: YC.sageDeep,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  for (var i = 0; i < t.steps.length; i++)
                    Builder(
                      builder: (context) {
                        final checked = t.stepChecked(i);
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            widget.store.toggleStep(t, i);
                          },
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 18,
                                  height: 18,
                                  margin: const EdgeInsets.only(top: 1),
                                  decoration: BoxDecoration(
                                    color: checked
                                        ? YC.sage
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: checked ? YC.sage : YC.line,
                                      width: 1.4,
                                    ),
                                  ),
                                  child: checked
                                      ? const Icon(
                                          Icons.check_rounded,
                                          size: 13,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    t.steps[i],
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: checked ? YC.ink3 : YC.ink,
                                      height: 1.45,
                                      decoration: checked
                                          ? TextDecoration.lineThrough
                                          : null,
                                      decorationColor: YC.ink3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ] else ...[
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: _splitSteps,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: YC.sageDeep,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '还没拆步骤 · 帮我拆一下',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: YC.sageDeep,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: YC.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: YC.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '专注记录',
                        style: TextStyle(fontSize: 11.5, color: YC.ink3, letterSpacing: .6),
                      ),
                      const SizedBox(height: 7),
                      if (sessions.isEmpty)
                        Text(
                          '还没为它专注过。',
                          style: TextStyle(fontSize: 12, color: YC.ink3),
                        )
                      else
                        for (final s in sessions)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(
                              '${s.spanText} · ${s.durText}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: YC.ink,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _SheetAction(
                        text: t.done ? '撤回完成' : '标记完成',
                        onTap: _toggleDone,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: _SheetAction(
                        text: '开始专注',
                        main: true,
                        onTap: t.done ? null : _startFocus,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(
                      child: _SheetAction(
                        text: '编辑任务',
                        icon: Icons.edit_outlined,
                        onTap: _edit,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: _SheetAction(
                        text: t.dropped ? '放回待办' : '不做了',
                        icon: t.dropped
                            ? Icons.undo_rounded
                            : Icons.archive_outlined,
                        onTap: _dropOrRestore,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: _SheetAction(
                        text: '删除',
                        icon: Icons.delete_outline_rounded,
                        danger: true,
                        onTap: _delete,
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

class _SheetAction extends StatelessWidget {
  const _SheetAction({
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
    final fg = main
        ? Colors.white
        : (danger ? YC.danger : YC.ink2);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: enabled ? 1 : .45,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: main
                ? YC.sage
                : (danger ? YC.dangerBg : YC.ghostBg),
            borderRadius: BorderRadius.circular(14),
            border: main
                ? null
                : Border.all(
                    color: danger ? YC.dangerBorder : YC.line,
                  ),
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
