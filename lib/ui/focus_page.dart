import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../notify/reminders.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'cat.dart';
import 'widgets.dart';

Future<void> openFocus(
  BuildContext context,
  Store store,
  Task? task, {
  int? minutes,
}) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (_, __, ___) =>
          FocusScreen(store: store, task: task, minutes: minutes),
      transitionsBuilder: (_, anim, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: child,
      ),
    ),
  );
}

class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key, required this.store, this.task, this.minutes});

  final Store store;
  final Task? task;

  /// 这次专注的时长；不传就用任务的时长 / 默认时长。
  final int? minutes;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  static const _lines = [
    '本猫趴在门口，不吵你。写不动就敲一个字。',
    '二十五分钟而已。写烂了也算写。',
    '别切窗口。就这一段，写完再刷。',
    '你已经坐在这儿了，这就算开始了。',
  ];

  late final int _total;
  late int _left;
  late FocusSession _session;
  Timer? _timer;
  bool _paused = false;
  bool _finished = false;
  bool _closed = false;
  int _line = 0;
  int _beatTick = 0;

  /// 用「结束时刻」算剩余时间，不用数 tick：
  /// App 被切到后台时定时器会被系统掐住，数 tick 的表会越走越慢。
  late DateTime _deadline;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    final mins = (widget.minutes ?? widget.task?.dur ?? widget.store.defaultDur)
        .clamp(5, 90);
    _total = mins * 60;
    _left = _total;
    _deadline = DateTime.now().add(Duration(seconds: _total));
    _session = widget.store.beginFocus(widget.task);
    // 锁屏 / 切出去也能收到「时间到了」
    Reminders.armFocusEnd(_deadline, widget.task?.title ?? '自由专注');
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (_paused || _finished) return;
    final ms = _deadline.difference(DateTime.now()).inMilliseconds;
    final left = ms <= 0 ? 0 : (ms / 1000).ceil();
    final elapsed = _total - left;
    // 和网页版一样的节奏：5 / 10 / 15 分钟换一句
    setState(() {
      _left = left;
      _line = elapsed >= 900
          ? 3
          : (elapsed >= 600 ? 2 : (elapsed >= 300 ? 1 : 0));
    });
    if (left <= 0) {
      _finishByTimer();
      return;
    }
    _beatTick++;
    if (_beatTick % 15 == 0) widget.store.beatFocus(_session);
  }

  void _finishByTimer() {
    if (_finished) return;
    setState(() => _finished = true);
    Reminders.disarmFocusEnd();
    widget.store.endFocus(completed: true, capMin: _total ~/ 60);
    HapticFeedback.mediumImpact();
  }

  void _quit() {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    Reminders.disarmFocusEnd();
    // 网页版的规矩：停在这儿也算数，不足一分钟记一分钟，算完成
    final s = _finished
        ? null
        : widget.store.endFocus(
            completed: true,
            grace: true,
            capMin: _total ~/ 60,
          );
    if (mounted) Navigator.of(context).pop();
    if (s != null) {
      showToast(context, '停在这儿也算数。本猫记了 ${mDur(s.min)}。');
    }
  }

  void _complete() {
    final task = widget.task;
    if (task != null) {
      _timer?.cancel();
      Reminders.disarmFocusEnd();
      _finished = true;
      _closed = true;
      // 先把这段专注收尾（时长会累到任务上），再按累计时长给点评
      widget.store.endFocus(completed: true, grace: true, capMin: _total ~/ 60);
      final v = widget.store.finishTask(task);
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop();
      showToast(context, v.say);
      return;
    }
    _quit();
  }

  void _togglePause() {
    if (_finished) return;
    setState(() {
      _paused = !_paused;
      if (_paused) {
        _pausedAt = DateTime.now();
        widget.store.pauseFocus();
      } else if (_pausedAt != null) {
        // 暂停的时间不算在专注里：把结束时刻往后推
        _deadline = _deadline.add(DateTime.now().difference(_pausedAt!));
        _pausedAt = null;
        widget.store.resumeFocus();
        // 结束时刻变了，「时间到了」那声也跟着挪
        Reminders.armFocusEnd(_deadline, widget.task?.title ?? '自由专注');
      }
    });
    HapticFeedback.selectionClick();
  }

  @override
  void dispose() {
    _timer?.cancel();
    // 直接按返回键：把这段收尾，别留个永远开着的记录
    if (!_closed) {
      _closed = true;
      Reminders.disarmFocusEnd();
      widget.store.endFocus(completed: true, grace: true, capMin: _total ~/ 60);
    }
    super.dispose();
  }

  String get _clock {
    final m = _left ~/ 60;
    final s = _left % 60;
    return '${pad2(m)}:${pad2(s)}';
  }

  /// 这是第几段：按一次暂停、再继续，就开新的一段
  int get _segNo => _session.segs.isEmpty ? 1 : _session.segs.length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YC.focusTop,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [YC.focusTop, YC.focusBottom],
          ),
        ),
        child: Stack(
          children: [
            // 中间那点微光
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 620,
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -.25),
                    radius: .9,
                    colors: [Color(0x1AE8EEDF), Color(0x00E8EEDF)],
                    stops: [0, .7],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 44, 28, 30),
                child: Column(
                  children: [
                    const Text(
                      '专 注 中',
                      style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 3.4,
                        color: Color(0x73F6F2E7),
                      ),
                    ),
                    const SizedBox(height: 11),
                    Text(
                      widget.task?.title ?? '自由专注',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: YC.focusInk,
                        letterSpacing: .1,
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: box.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 256,
                                  height: 256,
                                  child: RingProgress(
                                    size: 256,
                                    progress: _total == 0 ? 0 : _left / _total,
                                    stroke: 4,
                                    color: YC.focusRing,
                                    track: const Color(0x1CF6F2E7),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _clock,
                                          style: const TextStyle(
                                            fontSize: 54,
                                            fontWeight: FontWeight.w200,
                                            color: YC.focusInk,
                                            height: 1,
                                            letterSpacing: .5,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 9),
                                        Text(
                                          '第 $_segNo 段 · 今天第 ${_todayCount()} 个番茄',
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            color: Color(0x80F6F2E7),
                                            letterSpacing: .2,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 100,
                                  height: 100,
                                  margin: const EdgeInsets.only(
                                    top: 30,
                                    bottom: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(32),
                                    border: Border.all(
                                      color: const Color(0x24FFFFFF),
                                      width: 2.5,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black,
                                        blurRadius: 34,
                                        offset: Offset(0, 18),
                                        spreadRadius: -22,
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(29),
                                    child: Image.asset(
                                      catIcon,
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                      opacity: const AlwaysStoppedAnimation(
                                        .96,
                                      ),
                                    ),
                                  ),
                                ),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 50,
                                    maxWidth: 248,
                                  ),
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 400),
                                    child: Text(
                                      _finished
                                          ? '时间到了。回来告诉本猫你写了什么，一句也行。'
                                          : (_paused
                                                ? '停了也没关系，本猫在。'
                                                : _lines[_line]),
                                      key: ValueKey(
                                        '$_finished-$_paused-$_line',
                                      ),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        height: 1.95,
                                        color: Color(0xC7F6F2E7),
                                        letterSpacing: .1,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _FocusButton(text: '先停一下', onTap: _quit),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _FocusButton(
                            text: _finished ? '完成这件' : (_paused ? '继续' : '暂停'),
                            main: true,
                            onTap: _finished ? _complete : _togglePause,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _todayCount() {
    final n = widget.store.sessionsOn(dayKey(DateTime.now())).length;
    return math.max(1, n);
  }
}

class _FocusButton extends StatelessWidget {
  const _FocusButton({
    required this.text,
    required this.onTap,
    this.main = false,
  });

  final String text;
  final VoidCallback onTap;
  final bool main;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: main ? YC.focusRing : const Color(0x14FFFFFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: main ? Colors.transparent : const Color(0x33FFFFFF),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: main ? FontWeight.w600 : FontWeight.w400,
            color: main ? YC.focusBtnInk : const Color(0xF2F6F2E7),
          ),
        ),
      ),
    );
  }
}
