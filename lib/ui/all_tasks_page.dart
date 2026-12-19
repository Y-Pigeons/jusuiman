import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'task_editor_sheet.dart';
import 'task_row.dart';
import 'task_sheet.dart';
import 'widgets.dart';

/// 全部任务：不只今天这 4 件，点一条就能改、能删。
class AllTasksPage extends StatefulWidget {
  const AllTasksPage({
    super.key,
    required this.store,
    required this.onFocus,
  });

  final Store store;
  final void Function(Task? task) onFocus;

  @override
  State<AllTasksPage> createState() => _AllTasksPageState();
}

enum _Filter { all, open, done }

class _AllTasksPageState extends State<AllTasksPage> {
  _Filter _filter = _Filter.all;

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
            final tasks = _sorted(store);
            final openCount = store.visibleTasks.where((t) => !t.done).length;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              children: [
                SubHeader(
                  title: '全部任务',
                  kicker: '共 ${store.visibleTasks.length} 件 · 待办 $openCount 件',
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _FilterChip(
                      text: '全部',
                      selected: _filter == _Filter.all,
                      onTap: () => setState(() => _filter = _Filter.all),
                    ),
                    const SizedBox(width: 6),
                    _FilterChip(
                      text: '待办',
                      selected: _filter == _Filter.open,
                      onTap: () => setState(() => _filter = _Filter.open),
                    ),
                    const SizedBox(width: 6),
                    _FilterChip(
                      text: '已完成',
                      selected: _filter == _Filter.done,
                      onTap: () => setState(() => _filter = _Filter.done),
                    ),
                    const Spacer(),
                    YButton(
                      text: '新建',
                      icon: Icons.add_rounded,
                      onTap: () => showTaskEditor(context, store),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                YCard(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
                  child: tasks.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Center(
                            child: EmptyLine('这里还空着。新建一件，或换个筛选看看。'),
                          ),
                        )
                      : Column(
                          children: [
                            for (var i = 0; i < tasks.length; i++)
                              TaskRow(
                                store: store,
                                task: tasks[i],
                                showDivider: i != tasks.length - 1,
                                dateLabel: tasks[i].date == store.today
                                    ? null
                                    : dateShort(tasks[i].date, store.today),
                                onTap: () => showTaskSheet(
                                  context,
                                  store,
                                  tasks[i],
                                  onFocus: widget.onFocus,
                                ),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    '点任意一条可以编辑、完成或删除。',
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Task> _sorted(Store store) {
    final list = store.visibleTasks.where((t) {
      return switch (_filter) {
        _Filter.all => true,
        _Filter.open => !t.done,
        _Filter.done => t.done,
      };
    }).toList();
    list.sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      final at = a.time.isEmpty ? '99:99' : a.time;
      final bt = b.time.isEmpty ? '99:99' : b.time;
      return at.compareTo(bt);
    });
    return list;
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? YC.sage : YC.card,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: selected ? Colors.transparent : YC.line),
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
