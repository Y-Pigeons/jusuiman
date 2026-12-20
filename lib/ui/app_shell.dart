import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../notify/reminders.dart';
import '../theme/tokens.dart';
import 'ai_page.dart';
import 'cat.dart';
import 'focus_setup_sheet.dart';
import 'growth_page.dart';
import 'me_page.dart';
import 'schedule_page.dart';
import 'today_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.store});

  final Store store;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _index = 0;
  int _growthTarget = 0;
  int _growthRequest = 0;
  Timer? _dayTimer;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dayTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      store.ensureToday();
    });
  }

  @override
  void dispose() {
    _dayTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      store.ensureToday();
      Reminders.sync(store.tasks, store.today);
    }
  }

  void _go(int i) {
    if (i == _index) return;
    HapticFeedback.selectionClick();
    setState(() => _index = i);
  }

  void _openGrowth(int tab) {
    setState(() {
      _growthTarget = tab;
      _growthRequest++;
      _index = 3;
    });
  }

  Future<void> _focus(Task? task) async {
    await showFocusSetup(context, store, task: task, onOpenStats: () => _go(3));
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      AnimatedBuilder(
        key: const ValueKey('today-page'),
        animation: store,
        builder: (context, _) => TodayPage(
          store: store,
          onFocus: _focus,
          onOpenAi: () => _go(2),
          onGoSchedule: () => _go(1),
          onGoGrowth: () => _go(3),
        ),
      ),
      AnimatedBuilder(
        key: const ValueKey('schedule-page'),
        animation: store,
        builder: (context, _) =>
            SchedulePage(store: store, onFocus: _focus, onOpenAi: () => _go(2)),
      ),
      AiPage(store: store, onFocus: (task) => _focus(task)),
      AnimatedBuilder(
        key: const ValueKey('growth-page'),
        animation: store,
        builder: (context, _) => GrowthPage(
          store: store,
          onOpenAi: () => _go(2),
          initialTabIndex: _growthTarget,
          growthRequest: _growthRequest,
        ),
      ),
      MePage(
        store: store,
        onOpenAi: () => _go(2),
        onFocus: (task) => _focus(task),
        onGoTab: _go,
        onGrowthTab: _openGrowth,
      ),
    ];

    return Scaffold(
      backgroundColor: YC.cream,
      // 切换外观时整棵树按新配色重建（仍保留当前 tab）
      body: KeyedSubtree(
        key: ValueKey('theme-${store.dark}'),
        child: IndexedStack(index: _index, children: pages),
      ),
      bottomNavigationBar: _TabBar(index: _index, onPick: _go),
    );
  }
}

/* ---------------- 底部导航 ---------------- */

class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onPick});

  final int index;
  final void Function(int) onPick;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.only(bottom: bottom),
      decoration: BoxDecoration(
        color: YC.navBg,
        border: Border(top: BorderSide(color: YC.navBorder)),
      ),
      child: SizedBox(
        height: 82,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // 只把毛玻璃裁在导航条里；上面探出来的猫头像不能被裁
            Positioned.fill(
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TabItem(
                  icon: Icons.home_outlined,
                  label: '今天',
                  on: index == 0,
                  onTap: () => onPick(0),
                ),
                _TabItem(
                  icon: Icons.calendar_today_outlined,
                  label: '日程',
                  on: index == 1,
                  onTap: () => onPick(1),
                ),
                _CatTab(on: index == 2, onTap: () => onPick(2)),
                _TabItem(
                  icon: Icons.eco_outlined,
                  label: '成长',
                  on: index == 3,
                  onTap: () => onPick(3),
                ),
                _TabItem(
                  icon: Icons.person_outline_rounded,
                  label: '我的',
                  on: index == 4,
                  onTap: () => onPick(4),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = on ? YC.sageDeep : YC.tabIdle;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            children: [
              // 设计稿四个 tab 始终是细线描边图标，选中只靠颜色区分
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 9.5,
                  color: color,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CatTab extends StatelessWidget {
  const _CatTab({required this.on, required this.onTap});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox.expand(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 用定位布局让猫头像探出导航栏，同时避免 Column 高度溢出。
              Positioned(
                top: -8,
                left: 0,
                right: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: YC.card,
                        border: Border.all(color: YC.catBorder, width: 3.5),
                        boxShadow: [
                          BoxShadow(
                            color: on ? YC.tabCatShadowOn : YC.tabCatShadowOff,
                            blurRadius: on ? 24 : 22,
                            offset: Offset(0, on ? 12 : 10),
                            spreadRadius: on ? -10 : -12,
                          ),
                          if (on)
                            BoxShadow(
                              color: YC.ringShadow,
                              blurRadius: 0,
                              spreadRadius: 3,
                            ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          catFace,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '橘岁满',
                      style: TextStyle(
                        fontSize: 9.5,
                        color: on ? YC.sageDeep : YC.ink3,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
