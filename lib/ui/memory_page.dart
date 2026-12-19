import 'package:flutter/material.dart';

import '../data/extras.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import 'growth_extra.dart';
import 'widgets.dart';

/* ------------------------------------------------------------------ *
 * 橘岁满的长期记忆：偏好 / 规律 / 摘要
 * 新增、编辑、删除都在这里；删除前一定先问一句。
 * ------------------------------------------------------------------ */

Future<void> openMemoryBank(BuildContext context, Store store) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => MemoryBankPage(store: store)),
  );
}

class MemoryBankPage extends StatelessWidget {
  const MemoryBankPage({super.key, required this.store});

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
            List<AiMemory> inCategory(String cat) {
              String c(AiMemory m) =>
                  m.category == 'rule' || m.category == 'sum'
                      ? m.category
                      : 'pref';
              return [
                ...store.memories.where((m) => c(m) == cat && m.pinned),
                ...store.memories.where((m) => c(m) == cat && !m.pinned),
              ];
            }

            final grouped = <String, List<AiMemory>>{
              for (final cat in const ['pref', 'rule', 'sum'])
                cat: inCategory(cat),
            };
            final pinnedCount =
                store.memories.where((m) => m.pinned).length;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              children: [
                SubHeader(title: '记忆库', kicker: '橘岁满记住的事'),
                const SizedBox(height: 12),
                YCard(
                  padding: const EdgeInsets.fromLTRB(15, 12, 15, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.auto_awesome_outlined,
                        size: 17,
                        color: YC.sageDeep,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          '平时不会主动念叨这些；聊天聊到相关的事时，本猫会照这里的偏好和规律来。'
                          '想补一句「记住……」或删掉一条「忘掉……」，也可以直接在聊天里说。'
                          '聊够几轮时，本猫会在后台把有用的部分压成一条摘要；锁定的条目排在前面，'
                          '也不会被自动压缩挤掉。',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: YC.ink2,
                            height: 1.7,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (store.memories.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
                    child: Text(
                      '共 ${store.memories.length} 条 · 已锁定 $pinnedCount 条',
                      style: TextStyle(fontSize: 10.5, color: YC.ink3),
                    ),
                  ),
                if (store.memories.isEmpty)
                  YCard(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.psychology_alt_outlined,
                          size: 30,
                          color: YC.sage,
                        ),
                        const SizedBox(height: 10),
                        const EmptyLine(
                          '记忆库还是空的。喜欢被怎么叫、什么时间做事更顺，都可以记下来。',
                        ),
                        const SizedBox(height: 10),
                        YButton(
                          text: '记下第一条',
                          icon: Icons.add_rounded,
                          onTap: () => showMemoryEditor(context, store),
                        ),
                      ],
                    ),
                  )
                else
                  for (final cat in const ['pref', 'rule', 'sum']) ...[
                    if (grouped[cat]!.isNotEmpty) ...[
                      SectionTitle(
                        switch (cat) {
                          'rule' => '规律',
                          'sum' => '摘要',
                          _ => '偏好',
                        },
                        trailing: '${grouped[cat]!.length} 条',
                      ),
                      YCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 2,
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < grouped[cat]!.length; i++)
                              _MemoryRow(
                                memory: grouped[cat]![i],
                                divider: i != grouped[cat]!.length - 1,
                                onTap: () => showMemoryEditor(
                                  context,
                                  store,
                                  memory: grouped[cat]![i],
                                ),
                                onDelete: () => confirmDeleteMemory(
                                  context,
                                  store,
                                  grouped[cat]![i],
                                ),
                                onTogglePin: () {
                                  final m = grouped[cat]![i];
                                  store.updateMemory(m, pinned: !m.pinned);
                                  showToast(
                                    context,
                                    m.pinned
                                        ? '锁住了，不会被自动压缩挤掉。'
                                        : '解开了。',
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: YButton(
                    text: '让本猫再记一条',
                    ghost: true,
                    icon: Icons.add_rounded,
                    onTap: () => showMemoryEditor(context, store),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    '记忆只存在本机，随备份一起导出',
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

class _MemoryRow extends StatelessWidget {
  const _MemoryRow({
    required this.memory,
    required this.divider,
    required this.onTap,
    required this.onDelete,
    required this.onTogglePin,
  });

  final AiMemory memory;
  final bool divider;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onTogglePin;

  String get _meta {
    final created = memory.createdAt.trim();
    if (memory.isAuto) {
      final parts = created.split(' ');
      final date = parts.isNotEmpty ? parts.first : '';
      final time = parts.length > 1 ? parts[1] : '';
      return [
        if (date.isNotEmpty) date,
        '自动压缩',
        if (time.isNotEmpty) time,
      ].join(' · ');
    }
    return '${created.isEmpty ? '刚刚' : created} · ${memory.sourceLabel}';
  }

  @override
  Widget build(BuildContext context) {
    final accent = memory.pinned ? YC.sageDeep : YC.ink3;
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (memory.pinned)
                            Padding(
                              padding: const EdgeInsets.only(top: 2, right: 5),
                              child: Icon(
                                Icons.push_pin_rounded,
                                size: 13,
                                color: YC.sageDeep,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              memory.content,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: YC.ink,
                                height: 1.65,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _meta,
                              style: TextStyle(
                                fontSize: 10,
                                color: memory.pinned
                                    ? YC.sageDeep
                                    : YC.ink3,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: onTogglePin,
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    memory.pinned
                                        ? Icons.lock_rounded
                                        : Icons.lock_open_rounded,
                                    size: 12,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    memory.pinned ? '取消锁定' : '锁定',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: accent,
                                      fontWeight: memory.pinned
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: onTap,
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
                GestureDetector(
                  onTap: onDelete,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      size: 16,
                      color: YC.ink3,
                    ),
                  ),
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

Future<bool> confirmDeleteMemory(
  BuildContext context,
  Store store,
  AiMemory memory,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: YC.cream2,
      title: const Text('忘掉这一条？', style: TextStyle(fontSize: 16)),
      content: Text(
        '「${memory.content}」\n\n删掉后本猫就不会再照着它来了，也找不回来。',
        style: TextStyle(fontSize: 12, color: YC.ink2, height: 1.6),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('先留着', style: TextStyle(color: YC.ink3)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text('忘掉', style: TextStyle(color: YC.danger)),
        ),
      ],
    ),
  );
  if (ok == true) {
    store.deleteMemory(memory);
    return true;
  }
  return false;
}

Future<void> showMemoryEditor(
  BuildContext context,
  Store store, {
  AiMemory? memory,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _MemoryEditorSheet(store: store, memory: memory),
  );
}

class _MemoryEditorSheet extends StatefulWidget {
  const _MemoryEditorSheet({required this.store, this.memory});

  final Store store;
  final AiMemory? memory;

  @override
  State<_MemoryEditorSheet> createState() => _MemoryEditorSheetState();
}

class _MemoryEditorSheetState extends State<_MemoryEditorSheet> {
  late final TextEditingController _content;
  late String _category;
  late bool _pinned;

  bool get _editing => widget.memory != null;

  @override
  void initState() {
    super.initState();
    _content = TextEditingController(text: widget.memory?.content ?? '');
    final cat = widget.memory?.category;
    _category = cat == 'rule' || cat == 'sum' ? cat! : 'pref';
    _pinned = widget.memory?.pinned ?? true;
  }

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  void _save() {
    final text = _content.text.trim();
    if (text.isEmpty) {
      showToast(context, '写一句想让本猫记住的事吧。');
      return;
    }
    if (_editing) {
      widget.store.updateMemory(
        widget.memory!,
        content: text,
        category: _category,
        pinned: _pinned,
      );
      Navigator.of(context).pop();
      showToast(context, '这一条改好了。');
    } else {
      widget.store.addMemory(
        text,
        category: _category,
        source: 'manual',
        pinned: _pinned,
      );
      Navigator.of(context).pop();
      showToast(context, '记住啦，以后会照看着来。');
    }
  }

  Future<void> _delete() async {
    final m = widget.memory;
    if (m == null) return;
    final removed = await confirmDeleteMemory(context, widget.store, m);
    if (removed && mounted) {
      Navigator.of(context).pop();
      showToast(context, '忘掉这一条了。');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ExtraSheetFrame(
      title: _editing ? '编辑记忆' : '记住一件事',
      subtitle: '写具体一点，比如「不喜欢被连续催」「写东西放上午更好」',
      children: [
        const ExtraFieldLabel('属于哪一类'),
        ExtraWarp(
          children: [
            ExtraPickChip(
              label: '偏好',
              selected: _category == 'pref',
              onTap: () => setState(() => _category = 'pref'),
            ),
            ExtraPickChip(
              label: '规律',
              selected: _category == 'rule',
              onTap: () => setState(() => _category = 'rule'),
            ),
            ExtraPickChip(
              label: '摘要',
              selected: _category == 'sum',
              onTap: () => setState(() => _category = 'sum'),
            ),
          ],
        ),
        const ExtraFieldLabel('置顶与锁定'),
        ExtraWarp(
          children: [
            ExtraPickChip(
              label: _pinned ? '已锁定 · 排在前面' : '未锁定',
              selected: _pinned,
              onTap: () => setState(() => _pinned = !_pinned),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '锁定的记忆排在前面，也不会被自动压缩挤掉；自动压缩的摘要未锁定时最多留 24 条。',
          style: TextStyle(fontSize: 10.5, color: YC.ink3, height: 1.6),
        ),
        const ExtraFieldLabel('记住什么'),
        ExtraBoxedField(
          controller: _content,
          hint: '例如：别叫我「宝子」，叫我小隅就好。',
          maxLines: 4,
          maxLength: 200,
          autofocus: !_editing,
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
              text: '忘掉这一条',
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
