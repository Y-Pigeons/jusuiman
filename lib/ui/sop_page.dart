import 'package:flutter/material.dart';

import '../data/extras.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'growth_extra.dart';
import 'widgets.dart';

/* ------------------------------------------------------------------ *
 * 流程（SOP）：把重复的事存成一套步骤，照着走一遍就好。
 * ------------------------------------------------------------------ */

Future<void> openSopPage(BuildContext context, Store store) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => SopPage(store: store)),
  );
}

class SopPage extends StatefulWidget {
  const SopPage({super.key, required this.store});

  final Store store;

  @override
  State<SopPage> createState() => _SopPageState();
}

class _SopPageState extends State<SopPage> {
  String? _expandedId;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      backgroundColor: YC.cream,
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            final sops = store.sops;
            final expanded = _expandedId ?? (sops.isEmpty ? null : sops.first.id);
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: SubHeader(
                        title: '流程',
                        kicker: '把重复的事存成一套',
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => showSopEditor(context, store),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: YC.card,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: YC.line),
                          boxShadow: YC.shadowSoft,
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          size: 20,
                          color: YC.ink2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (sops.isEmpty)
                  YCard(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.checklist_rounded,
                          size: 30,
                          color: YC.sage,
                        ),
                        const SizedBox(height: 10),
                        const EmptyLine(
                          '还没有流程。把常做的事拆成几步存下来，下次照着走就好。',
                        ),
                        const SizedBox(height: 10),
                        YButton(
                          text: '新建一套流程',
                          icon: Icons.add_rounded,
                          onTap: () => showSopEditor(context, store),
                        ),
                      ],
                    ),
                  )
                else ...[
                  for (final sop in sops)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _SopCard(
                        sop: sop,
                        expanded: expanded == sop.id,
                        onToggle: () => setState(() {
                          _expandedId = expanded == sop.id ? null : sop.id;
                        }),
                        onRun: () => showSopRunSheet(context, store, sop),
                        onEdit: () => showSopEditor(context, store, sop: sop),
                      ),
                    ),
                  const SizedBox(height: 4),
                  YButton(
                    text: '新建一套流程',
                    ghost: true,
                    icon: Icons.add_rounded,
                    onTap: () => showSopEditor(context, store),
                  ),
                ],
                const SizedBox(height: 14),
                Center(
                  child: Text(
                    '流程不是任务。没走完也不算失败。',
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

class _SopCard extends StatelessWidget {
  const _SopCard({
    required this.sop,
    required this.expanded,
    required this.onToggle,
    required this.onRun,
    required this.onEdit,
  });

  final SopItem sop;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onRun;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return YCard(
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onToggle,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sop.title,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${sop.steps.length} 步 · 用过 ${sop.usedCount} 次'
                        '${sop.lastUsedAt.isEmpty ? '' : ' · 上次 ${sop.lastUsedAt.substring(sop.lastUsedAt.length >= 10 ? 5 : 0)}'}',
                        style: TextStyle(fontSize: 10.5, color: YC.ink3),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onEdit,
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
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onRun,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: YC.sageDeep,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Text(
                    '开始',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (expanded) ...[
            const SizedBox(height: 10),
            const DashedDivider(),
            const SizedBox(height: 8),
            for (var i = 0; i < sop.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        pad2(i + 1),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: YC.sageDeep,
                          letterSpacing: .5,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        sop.steps[i],
                        style: TextStyle(
                          fontSize: 12.5,
                          color: YC.ink2,
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/* ---------------- 照着走 ---------------- */

Future<void> showSopRunSheet(BuildContext context, Store store, SopItem sop) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _SopRunSheet(store: store, sop: sop),
  );
}

class _SopRunSheet extends StatefulWidget {
  const _SopRunSheet({required this.store, required this.sop});

  final Store store;
  final SopItem sop;

  @override
  State<_SopRunSheet> createState() => _SopRunSheetState();
}

class _SopRunSheetState extends State<_SopRunSheet> {
  final Set<int> _checked = {};

  @override
  Widget build(BuildContext context) {
    final sop = widget.sop;
    return ExtraSheetFrame(
      title: sop.title,
      subtitle: '一步一步来，不用一次做完；点一下就算走到这一步。',
      children: [
        Row(
          children: [
            Text(
              '走过 ${_checked.length} / ${sop.steps.length} 步',
              style: TextStyle(
                fontSize: 11,
                color: YC.sageDeep,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (_checked.isNotEmpty)
              GestureDetector(
                onTap: () => setState(_checked.clear),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Text(
                    '重来',
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < sop.steps.length; i++)
          GestureDetector(
            onTap: () => setState(() {
              if (!_checked.remove(i)) _checked.add(i);
            }),
            behavior: HitTestBehavior.opaque,
            child: Container(
              margin: const EdgeInsets.only(bottom: 7),
              padding: const EdgeInsets.fromLTRB(11, 10, 12, 10),
              decoration: BoxDecoration(
                color: _checked.contains(i) ? YC.sageTint : YC.card,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: _checked.contains(i) ? YC.sage : YC.line,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _checked.contains(i)
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: _checked.contains(i) ? YC.sageDeep : YC.ink3,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      sop.steps[i],
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: _checked.contains(i) ? YC.ink3 : YC.ink,
                        decoration: _checked.contains(i)
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: YButton(
            text: _checked.length == sop.steps.length && sop.steps.isNotEmpty
                ? '走完了 · 记一次'
                : '先到这',
            icon: Icons.check_rounded,
            onTap: () {
              if (_checked.length == sop.steps.length && sop.steps.isNotEmpty) {
                widget.store.markSopUsed(sop);
                Navigator.of(context).pop();
                showToast(context, '这套「${sop.title}」走完了，记下一次。');
              } else {
                Navigator.of(context).pop();
                showToast(context, '没走完也没关系，下次接着来。');
              }
            },
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            '只有走完所有步骤才会记一次「用过」',
            style: TextStyle(fontSize: 10, color: YC.ink3),
          ),
        ),
      ],
    );
  }
}

/* ---------------- 新建 / 编辑 ---------------- */

Future<void> showSopEditor(
  BuildContext context,
  Store store, {
  SopItem? sop,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _SopEditorSheet(store: store, sop: sop),
  );
}

class _SopEditorSheet extends StatefulWidget {
  const _SopEditorSheet({required this.store, this.sop});

  final Store store;
  final SopItem? sop;

  @override
  State<_SopEditorSheet> createState() => _SopEditorSheetState();
}

class _SopEditorSheetState extends State<_SopEditorSheet> {
  late final TextEditingController _title;
  late final TextEditingController _steps;

  bool get _editing => widget.sop != null;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.sop?.title ?? '');
    _steps = TextEditingController(text: widget.sop?.steps.join('\n') ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _steps.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    final steps = _steps.text
        .split(RegExp(r'\r?\n'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (title.isEmpty) {
      showToast(context, '先给这套流程起个名字，比如「周一开工」。');
      return;
    }
    if (steps.isEmpty) {
      showToast(context, '至少写一步，一行一步。');
      return;
    }
    if (_editing) {
      widget.store.updateSop(widget.sop!, title: title, steps: steps);
      Navigator.of(context).pop();
      showToast(context, '流程改好了。');
    } else {
      widget.store.addSop(title: title, steps: steps);
      Navigator.of(context).pop();
      showToast(context, '流程存好了，下次照着走。');
    }
  }

  Future<void> _delete() async {
    final s = widget.sop;
    if (s == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: YC.cream2,
        title: const Text('删掉这套流程？', style: TextStyle(fontSize: 16)),
        content: Text(
          '「${s.title}」和它的 ${s.steps.length} 个步骤都会删掉，删了就找不回来了。',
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
    widget.store.deleteSop(s);
    Navigator.of(context).pop();
    showToast(context, '流程删掉了。');
  }

  @override
  Widget build(BuildContext context) {
    return ExtraSheetFrame(
      title: _editing ? '编辑流程' : '新建流程',
      subtitle: '把常做的事拆成几步，下次照着走；流程不是任务，没走完也不算失败。',
      children: [
        const ExtraFieldLabel('这套流程叫什么'),
        ExtraBoxedField(
          controller: _title,
          hint: '例如 周一开工 / 周日收尾 / 出差打包',
          maxLength: 30,
          autofocus: !_editing,
        ),
        const ExtraFieldLabel('步骤（一行一步）'),
        ExtraBoxedField(
          controller: _steps,
          hint: '打开邮箱，只看标题\n写下本周三件事，多的划掉\n…',
          maxLines: 8,
          maxLength: 800,
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: YButton(
            text: _editing ? '保存修改' : '存下来',
            icon: Icons.check_rounded,
            onTap: _save,
          ),
        ),
        if (_editing) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: YButton(
              text: '删掉这套流程',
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
