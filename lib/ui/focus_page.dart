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

  /// 专注时随机查岗：问一句「在干什么」，不回也没关系。
  final _rng = math.Random();
  final _checkInCtrl = TextEditingController();
  Timer? _checkInTimer;
  Timer? _checkInHideTimer;
  bool _checkInOpen = false;
  String _checkInQuestion = '';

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
    _scheduleCheckIn(first: true);
  }

  void _scheduleCheckIn({bool first = false}) {
    _checkInTimer?.cancel();
    if (_finished || _closed || _paused) return;
    // 第一次早一点，之后随机间隔，不固定节奏，免得像闹钟。
    final seconds = first
        ? 80 +
              _rng.nextInt(110) // 1 分 20 秒 ~ 3 分 10 秒
        : 150 + _rng.nextInt(211); // 2 分 30 秒 ~ 6 分钟
    _checkInTimer = Timer(Duration(seconds: seconds), _showCheckIn);
  }

  void _showCheckIn() {
    if (_closed || _finished || _paused || _left <= 20) return;
    const questions = [
      '本猫来查岗：现在在干什么呀？',
      '查岗时间～刚才在做什么？',
      '本猫悄悄探头：现在在干嘛呢？',
      '还在专注吗？现在在做什么？',
    ];
    final question = questions[_rng.nextInt(questions.length)];
    widget.store.addFocusCheckIn(_session, question);
    setState(() {
      _checkInQuestion = question;
      _checkInOpen = true;
    });
    _checkInCtrl.clear();
    _checkInHideTimer?.cancel();
    // 不回也没关系：过一会儿自己收起，不追着问。
    _checkInHideTimer = Timer(const Duration(seconds: 45), () {
      if (!mounted || !_checkInOpen) return;
      setState(() => _checkInOpen = false);
      _scheduleCheckIn();
    });
  }

  void _answerCheckIn() {
    final answer = _checkInCtrl.text.trim();
    if (answer.isEmpty) {
      _skipCheckIn();
      return;
    }
    widget.store.answerFocusCheckIn(_session, answer);
    _checkInCtrl.clear();
    _checkInHideTimer?.cancel();
    setState(() => _checkInOpen = false);
    HapticFeedback.selectionClick();
    showToast(context, '记下了，继续专注吧。');
    _scheduleCheckIn();
  }

  void _skipCheckIn() {
    _checkInHideTimer?.cancel();
    _checkInCtrl.clear();
    if (_checkInOpen) setState(() => _checkInOpen = false);
    _scheduleCheckIn();
  }

  void _stopCheckIns() {
    _checkInTimer?.cancel();
    _checkInHideTimer?.cancel();
    _checkInTimer = null;
    _checkInHideTimer = null;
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
    _stopCheckIns();
    setState(() {
      _finished = true;
      _checkInOpen = false;
    });
    Reminders.disarmFocusEnd();
    widget.store.endFocus(completed: true, capMin: _total ~/ 60);
    HapticFeedback.mediumImpact();
  }

  void _quit() {
    if (_closed) return;
    _closed = true;
    _stopCheckIns();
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
      _stopCheckIns();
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
        _checkInTimer?.cancel();
        _checkInHideTimer?.cancel();
        _checkInOpen = false;
        _checkInCtrl.clear();
        widget.store.pauseFocus();
      } else if (_pausedAt != null) {
        // 暂停的时间不算在专注里：把结束时刻往后推
        _deadline = _deadline.add(DateTime.now().difference(_pausedAt!));
        _pausedAt = null;
        widget.store.resumeFocus();
        // 结束时刻变了，「时间到了」那声也跟着挪
        Reminders.armFocusEnd(_deadline, widget.task?.title ?? '自由专注');
        _scheduleCheckIn();
      }
    });
    HapticFeedback.selectionClick();
  }

  @override
  void dispose() {
    _stopCheckIns();
    _checkInCtrl.dispose();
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
                    if (_checkInOpen) ...[
                      _CheckInCard(
                        question: _checkInQuestion,
                        controller: _checkInCtrl,
                        onSubmit: _answerCheckIn,
                        onSkip: _skipCheckIn,
                      ),
                      const SizedBox(height: 12),
                    ],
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

class _CheckInCard extends StatelessWidget {
  const _CheckInCard({
    required this.question,
    required this.controller,
    required this.onSubmit,
    required this.onSkip,
  });

  final String question;
  final TextEditingController controller;
  final VoidCallback onSubmit;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0x1FFFFFFF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x2EFFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              ClipOval(
                child: Image.asset(
                  catFace,
                  width: 24,
                  height: 24,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  question,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xF2F6F2E7),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            onSubmitted: (_) => onSubmit(),
            style: const TextStyle(fontSize: 12.5, color: YC.focusInk),
            cursorColor: YC.focusRing,
            decoration: InputDecoration(
              hintText: '回一句，给之后的评价做参考（不回也没关系）',
              hintStyle: const TextStyle(
                fontSize: 11,
                color: Color(0x80F6F2E7),
              ),
              isDense: true,
              filled: true,
              fillColor: const Color(0x1AFFFFFF),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 9,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: onSkip,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  '先不回',
                  style: TextStyle(fontSize: 11.5, color: Color(0xB3F6F2E7)),
                ),
              ),
              const SizedBox(width: 4),
              TextButton(
                onPressed: onSubmit,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  backgroundColor: YC.focusRing,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  '回一句',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: YC.focusBtnInk,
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
