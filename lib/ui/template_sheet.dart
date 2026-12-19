import 'package:flutter/material.dart';

import '../data/extras.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'growth_extra.dart';
import 'widgets.dart';

/* ------------------------------------------------------------------ *
 * 每日模板：工作日 / 周末，套用到今天时复制成任务。
 * ------------------------------------------------------------------ */

Future<void> showDayTemplateSheet(BuildContext context, Store store) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _DayTemplateSheet(store: store),
  );
}

class _DayTemplateSheet extends StatefulWidget {
  const _DayTemplateSheet({required this.store});

  final Store store;

  @override
  State<_DayTemplateSheet> createState() => _DayTemplateSheetState();
}

class _DayTemplateSheetState extends State<_DayTemplateSheet> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final templates = widget.store.dayTemplates;
        if (templates.isEmpty) {
          return ExtraSheetFrame(
            title: '每日模板',
            subtitle: '模板是起点，不是考卷。',
            children: [
              const EmptyLine('还没有每日模板。'),
              const SizedBox(height: 10),
              YButton(
                text: '恢复默认模板',
                ghost: true,
                onTap: () {
                  widget.store.dayTemplates = Store.defaultDayTemplates();
                  widget.store.save();
                },
              ),
            ],
          );
        }
        final selected = templates.firstWhere(
          (t) => t.id == _selectedId,
          orElse: () => templates.first,
        );
        return ExtraSheetFrame(
          title: '每日模板',
          subtitle: '套用后仍可单独改，不会动到模板本身。',
          children: [
            ExtraWarp(
              children: [
                for (final t in templates)
                  ExtraPickChip(
                    label: '${t.name} · ${t.items.length} 件',
                    selected: t.id == selected.id,
                    onTap: () => setState(() => _selectedId = t.id),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (selected.items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: EmptyLine('这份模板还是空的，先添一两件常做的事。'),
              )
            else
              for (final item in selected.items)
                Container(
                  margin: const EdgeInsets.only(bottom: 7),
                  padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                  decoration: BoxDecoration(
                    color: YC.card,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: YC.line),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: item.time.isEmpty ? YC.oat : YC.sageTint,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          item.time.isEmpty ? '随时' : item.time,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: item.time.isEmpty ? YC.ink3 : YC.sageDeep,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          item.title,
                          style: const TextStyle(fontSize: 12.5, height: 1.4),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _editItem(selected, item),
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
                        onTap: () => _deleteItem(selected, item),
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
            const SizedBox(height: 2),
            SizedBox(
              width: double.infinity,
              child: YButton(
                text: '＋ 添加一项',
                ghost: true,
                onTap: () => _editItem(selected, null),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: YButton(
                text: '套用到今天 · ${selected.items.length} 件',
                icon: Icons.check_rounded,
                onTap: selected.items.isEmpty
                    ? null
                    : () {
                        final n = widget.store.applyDayTemplate(selected);
                        Navigator.of(context).pop();
                        showToast(
                          context,
                          '套用到今天了，共新增 $n 件事；不合适的单独改就行。',
                        );
                      },
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                '模板是起点，不是考卷。今天只做一半也没关系。',
                style: TextStyle(fontSize: 10, color: YC.ink3),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _editItem(DayTemplate template, TemplateItem? item) async {
    final titleCtrl = TextEditingController(text: item?.title ?? '');
    final timeCtrl = TextEditingController(text: item?.time ?? '');
    final result = await showDialog<({String title, String time})>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: YC.cream2,
        title: Text(
          item == null ? '添加一项' : '改一下这一项',
          style: const TextStyle(fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              autofocus: true,
              maxLength: 30,
              decoration: const InputDecoration(labelText: '事项'),
            ),
            TextField(
              controller: timeCtrl,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(
                labelText: '时间（可不填）',
                hintText: '例如 09:00',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('取消', style: TextStyle(color: YC.ink3)),
          ),
          TextButton(
            onPressed: () {
              final title = titleCtrl.text.trim();
              if (title.isEmpty) {
                showToast(context, '写一下要做的事吧。');
                return;
              }
              var time = timeCtrl.text.trim();
              if (time.isNotEmpty) {
                final m = RegExp(r'^(\d{1,2})[:：](\d{2})$').firstMatch(time);
                if (m == null ||
                    int.parse(m.group(1)!) > 23 ||
                    int.parse(m.group(2)!) > 59) {
                  showToast(context, '时间写成 09:00 这样，或者留空。');
                  return;
                }
                time = '${pad2(int.parse(m.group(1)!))}:${m.group(2)}';
              }
              Navigator.pop(context, (title: title, time: time));
            },
            child: const Text('存下'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    timeCtrl.dispose();
    if (result == null) return;
    if (item == null) {
      widget.store.addTemplateItem(
        template,
        title: result.title,
        time: result.time,
      );
    } else {
      widget.store.updateTemplateItem(
        item,
        title: result.title,
        time: result.time,
      );
    }
  }

  Future<void> _deleteItem(DayTemplate template, TemplateItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: YC.cream2,
        title: const Text('删掉这一项？', style: TextStyle(fontSize: 16)),
        content: Text(
          '「${item.title}」会从${template.name}模板里去掉，套用过的任务不受影响。',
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
    if (ok == true) widget.store.removeTemplateItem(template, item);
  }
}
