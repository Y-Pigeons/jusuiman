import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'widgets.dart';

Future<void> openWeeklyReview(BuildContext context, Store store) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => WeeklyReviewPage(store: store)),
  );
}

class WeeklyReviewPage extends StatefulWidget {
  const WeeklyReviewPage({super.key, required this.store});

  final Store store;

  @override
  State<WeeklyReviewPage> createState() => _WeeklyReviewPageState();
}

class _WeeklyReviewPageState extends State<WeeklyReviewPage> {
  static const _nextWeekPicks = ['周三只排 3 件', '早起半小时', '上午关通知', '不熬夜'];

  final _q1 = TextEditingController();
  final _q2 = TextEditingController();
  final _q3 = TextEditingController();
  final _q4Other = TextEditingController();
  String _pick = '';

  @override
  void initState() {
    super.initState();
    final snap = _snapshot();
    if (snap.doneTitles.isNotEmpty) {
      final text = snap.doneTitles.map((t) => '· $t').join('\n');
      _q1.text = text.length > 500 ? text.substring(0, 500) : text;
    }
  }

  @override
  void dispose() {
    _q1.dispose();
    _q2.dispose();
    _q3.dispose();
    _q4Other.dispose();
    super.dispose();
  }

  static String _hours(int m) {
    if (m <= 0) return '0h';
    final h = m / 60;
    if ((h - h.roundToDouble()).abs() < 0.05) return '${h.round()}h';
    return '${h.toStringAsFixed(1)}h';
  }

  String _insight(
    Store store,
    DateTime now,
    DateTime start,
    List<Task> weekTasks,
    List<Task> doneTasks,
    int focusMin,
  ) {
    final perDay = <String, ({int total, int done})>{};
    for (final t in weekTasks) {
      final key = t.date;
      if (key.isEmpty) continue;
      final prev = perDay[key] ?? (total: 0, done: 0);
      perDay[key] = (
        total: prev.total + 1,
        done: prev.done + (t.done ? 1 : 0),
      );
    }
    final todayKey = dayKey(now);
    final overloaded = <MapEntry<String, ({int total, int done})>>[];
    for (final e in perDay.entries) {
      if (e.key.compareTo(todayKey) > 0) continue;
      if (e.value.total >= 4 && e.value.done * 2 < e.value.total) {
        overloaded.add(e);
      }
    }
    overloaded.sort((a, b) => b.value.total.compareTo(a.value.total));

    String dayLabel(String key) {
      final parts = key.split('-');
      if (parts.length != 3) return key;
      return '${int.parse(parts[1])}月${int.parse(parts[2])}日';
    }

    if (overloaded.length >= 2) {
      final names = overloaded
          .take(2)
          .map((e) => '${dayLabel(e.key)} ${e.value.total} 件')
          .join('、');
      return '你排太满的那两天（$names），做掉的都不多。不是懒，是排太满。';
    }
    if (overloaded.isNotEmpty) {
      final e = overloaded.first;
      return '${dayLabel(e.key)}排了 ${e.value.total} 件，最后做了 ${e.value.done} 件。'
          '不是懒，是排太满。';
    }
    if (weekTasks.isEmpty) {
      return '这周还没排任务。没关系，下周先放一件最小的。';
    }
    if (doneTasks.isEmpty) {
      return '这周还没打勾，但不代表白过。先挑一件两分钟就能开始的。';
    }
    final total = weekTasks.length;
    final done = doneTasks.length;
    if (done * 10 >= total * 8) {
      return '这周完成了 $done / $total 件，节奏挺稳。做完的记得歇一会儿。';
    }
    if (focusMin > 0) {
      return '这周完成了 $done / $total 件，专注 ${_hours(focusMin)}。慢一点也算在走。';
    }
    return '这周完成了 $done / $total 件。下周只留一件最想做的，会轻一点。';
  }

  ({
    int week,
    String range,
    int done,
    int total,
    int focusMin,
    String focusText,
    int checkDays,
    List<String> doneTitles,
    String insight,
  }) _snapshot() {
    final store = widget.store;
    final now = DateTime.now();
    final start = startOfWeek(now);
    final end = start.add(const Duration(days: 6));
    final startKey = dayKey(start);
    final endKey = dayKey(end);
    final weekTasks = store.tasks.where((t) {
      if (t.isRepeatDef || t.dropped || t.date.isEmpty) return false;
      return t.date.compareTo(startKey) >= 0 &&
          t.date.compareTo(endKey) <= 0;
    }).toList();
    final doneList = weekTasks.where((t) => t.done).toList()
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        return a.time.compareTo(b.time);
      });
    final focusMin = store.sessions
        .where(
          (s) =>
              s.date.compareTo(startKey) >= 0 && s.date.compareTo(endKey) <= 0,
        )
        .fold<int>(0, (a, s) => a + s.min);
    final checkDays = <String>{};
    for (final h in store.habits) {
      if (h.archived) continue;
      for (final e in h.done.entries) {
        if (e.value > 0 &&
            e.key.compareTo(startKey) >= 0 &&
            e.key.compareTo(endKey) <= 0) {
          checkDays.add(e.key);
        }
      }
    }
    return (
      week: isoWeek(now),
      range:
          '${pad2(start.month)}/${pad2(start.day)} – ${pad2(end.month)}/${pad2(end.day)}',
      done: doneList.length,
      total: weekTasks.length,
      focusMin: focusMin,
      focusText: _hours(focusMin),
      checkDays: checkDays.length,
      doneTitles: doneList.map((t) => t.title).toList(),
      insight: _insight(store, now, start, weekTasks, doneList, focusMin),
    );
  }

  void _skip() {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop();
    showToast(context, '已跳过这周');
  }

  void _save() {
    final snap = _snapshot();
    final q1 = _q1.text.trim();
    final q2 = _q2.text.trim();
    final q3 = _q3.text.trim();
    final custom = _q4Other.text.trim();
    final q4 = custom.isNotEmpty ? custom : _pick;
    final content = [
      '第 ${snap.week} 周 · ${snap.range}',
      '完成 ${snap.done} / ${snap.total} · 专注 ${snap.focusText} · 打卡 ${snap.checkDays}/7',
      '',
      '01 这周做成了什么',
      q1.isEmpty ? '（还没写）' : q1,
      '',
      '02 卡在哪儿',
      q2.isEmpty ? '（还没写）' : q2,
      '',
      '03 学到的一句',
      q3.isEmpty ? '（还没写）' : q3,
      '',
      '04 下周只改一件事',
      q4.isEmpty ? '（还没选）' : q4,
      '',
      '— 我看到的',
      snap.insight,
    ].join('\n');
    widget.store.addLifeRecord(kind: 'review', content: content);
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop();
    showToast(context, '存好了，已经放进「我的 → 复盘」。');
  }

  Widget _textArea(
    TextEditingController controller,
    String hint, {
    int maxLength = 300,
    int minLines = 3,
  }) {
    return TextField(
      controller: controller,
      minLines: minLines,
      maxLines: 5,
      maxLength: maxLength,
      style: TextStyle(fontSize: 13, color: YC.ink, height: 1.65),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: YC.cream2,
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12.5, color: YC.muted, height: 1.6),
        counterStyle: TextStyle(fontSize: 9.5, color: YC.ink3),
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
    );
  }

  Widget _questionCard({
    required String number,
    required String title,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 14),
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: YC.line),
        boxShadow: YC.shadowSoft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            number,
            style: TextStyle(
              fontSize: 9,
              letterSpacing: 2.2,
              color: YC.sageDeep,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 9),
          child,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final snap = _snapshot();
    return Scaffold(
      backgroundColor: YC.cream,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            SubHeader(
              title: '周复盘',
              kicker: '第 ${snap.week} 周 · ${snap.range}',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    value: '${snap.done} / ${snap.total}',
                    label: '完成 / 总任务',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatCard(value: snap.focusText, label: '专注'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatCard(value: '${snap.checkDays}/7', label: '打卡'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _questionCard(
              number: '0 1',
              title: '这周做成了什么',
              child: _textArea(
                _q1,
                '写下这周做成的几件事，哪怕很小。',
                maxLength: 500,
              ),
            ),
            _questionCard(
              number: '0 2',
              title: '卡在哪儿',
              child: _textArea(
                _q2,
                '比如：哪天排太满、什么事一直没动、总被打断……',
                maxLength: 400,
              ),
            ),
            _questionCard(
              number: '0 3',
              title: '学到的一句',
              child: _textArea(
                _q3,
                '一句就够。实在没有，写「下周再说」也行。',
                maxLength: 200,
                minLines: 2,
              ),
            ),
            _questionCard(
              number: '0 4',
              title: '下周只改一件事',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final p in _nextWeekPicks)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _pick = _pick == p ? '' : p;
                              if (_pick.isNotEmpty) _q4Other.clear();
                            });
                          },
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _pick == p ? YC.sageDeep : YC.card,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: _pick == p
                                    ? Colors.transparent
                                    : YC.line,
                              ),
                            ),
                            child: Text(
                              p,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: _pick == p ? Colors.white : YC.ink2,
                                fontWeight: _pick == p
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _q4Other,
                    maxLength: 60,
                    onChanged: (v) {
                      if (v.trim().isNotEmpty && _pick.isNotEmpty) {
                        setState(() => _pick = '');
                      }
                    },
                    style: TextStyle(fontSize: 12.5, color: YC.ink),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: YC.cream2,
                      hintText: '或者自己写一件……',
                      hintStyle: TextStyle(fontSize: 12, color: YC.muted),
                      counterStyle: TextStyle(fontSize: 9.5, color: YC.ink3),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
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
                  Text(
                    '只改一件。其他的下周还在。',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: YC.ink3,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: YC.sageSoft,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: YC.line),
                boxShadow: YC.shadowSoft,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '— 我看到的',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: YC.sageDeep,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    snap.insight,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: YC.ink,
                      height: 1.75,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: YButton(
                    text: '跳过',
                    ghost: true,
                    onTap: _skip,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  flex: 2,
                  child: YButton(
                    text: '存进日记',
                    icon: Icons.check_rounded,
                    onTap: _save,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                '复盘不是考核。写不动就只写第 4 题。',
                style: TextStyle(fontSize: 10.5, color: YC.ink3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: YC.line),
        boxShadow: YC.shadowSoft,
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w600,
                letterSpacing: -.3,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(fontSize: 9.5, color: YC.ink3),
          ),
        ],
      ),
    );
  }
}
