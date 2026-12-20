import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../app_info.dart';
import '../data/ai_settings.dart';
import '../data/ledger.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../notify/reminders.dart';
import '../theme/tokens.dart';
import 'about_page.dart';
import 'all_features_page.dart';
import 'cat.dart';
import 'cat_card_page.dart';
import 'cat_settings_page.dart';
import 'companion_settings_page.dart';
import 'data_page.dart';
import 'important_days_page.dart';
import 'ledger_page.dart';
import 'life_records_page.dart';
import 'memory_page.dart';
import 'sop_page.dart';
import 'template_sheet.dart';
import 'widgets.dart';

class MePage extends StatefulWidget {
  const MePage({
    super.key,
    required this.store,
    required this.onOpenAi,
    required this.onFocus,
    required this.onGoTab,
    required this.onGrowthTab,
  });

  final Store store;
  final VoidCallback onOpenAi;
  final void Function(Task? task) onFocus;
  final ValueChanged<int> onGoTab;
  final ValueChanged<int> onGrowthTab;

  @override
  State<MePage> createState() => _MePageState();
}

class _MePageState extends State<MePage> {
  bool? _notifyOn;

  @override
  void initState() {
    super.initState();
    _readNotify();
    AiSettings.I.load();
  }

  Future<void> _readNotify() async {
    final android = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    bool? on;
    try {
      on = await android?.areNotificationsEnabled();
    } catch (_) {
      on = null;
    }
    if (mounted) setState(() => _notifyOn = on);
  }

  Future<void> _askNotify() async {
    HapticFeedback.selectionClick();
    await Reminders.requestPermissions();
    await _readNotify();
    if (!mounted) return;
    showToast(
      context,
      _notifyOn == true ? '通知开着。到点本猫会来。' : '还没放开。到系统设置里允许「橘岁满」发通知。',
    );
  }

  Future<void> _resetDemo() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: YC.cream2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('回到演示数据？', style: TextStyle(fontSize: 16)),
        content: Text(
          '会清掉任务和专注记录，换回最开始那 6 件事；日记、碎碎念和复盘会保留。',
          style: TextStyle(fontSize: 13, height: 1.7, color: YC.ink2),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('算了', style: TextStyle(color: YC.ink3)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('清掉重来', style: TextStyle(color: YC.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    widget.store.resetDemo();
    if (!mounted) return;
    showToast(context, '回到演示数据了。');
  }

  Future<void> _pickDefaultDur() async {
    const options = [10, 15, 25, 35, 45, 60];
    final cur = widget.store.defaultDur;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x57302C26),
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: YC.cream2,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          20 + MediaQuery.paddingOf(ctx).bottom,
        ),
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
            const Text(
              '默认专注时长',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              '新建任务时的初始时长，也是不选任务、直接点「开始专注」时用的。已有的任务不受影响。',
              style: TextStyle(fontSize: 11, color: YC.ink3, height: 1.6),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in options)
                  GestureDetector(
                    onTap: () => Navigator.of(ctx).pop(m),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: m == cur ? YC.sageDeep : YC.card,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: m == cur ? YC.sageDeep : YC.line,
                        ),
                      ),
                      child: Text(
                        '$m 分钟',
                        style: TextStyle(
                          fontSize: 13,
                          color: m == cur ? Colors.white : YC.ink,
                          fontWeight: m == cur
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    HapticFeedback.selectionClick();
    widget.store.setDefaultDur(picked);
    if (!mounted) return;
    showToast(context, '默认专注时长改成 $picked 分钟了。');
  }

  Future<void> _pickAppearance() async {
    final curDark = widget.store.dark;
    final picked = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x57302C26),
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: YC.cream2,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          20 + MediaQuery.paddingOf(ctx).bottom,
        ),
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
            const Text(
              '外观',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              '就两套：白天用暖白，晚上换黑夜。点了立刻生效，也会记住。',
              style: TextStyle(fontSize: 11, color: YC.ink3, height: 1.6),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _AppearanceOption(
                    palette: ycLight,
                    name: '暖白',
                    note: '米白底 · 默认',
                    icon: Icons.wb_sunny_outlined,
                    selected: !curDark,
                    onTap: () => Navigator.of(ctx).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _AppearanceOption(
                    palette: ycDark,
                    name: '黑夜',
                    note: '深暖灰 · 夜里看',
                    icon: Icons.dark_mode_outlined,
                    selected: curDark,
                    onTap: () => Navigator.of(ctx).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (picked == null || picked == widget.store.dark) return;
    HapticFeedback.selectionClick();
    widget.store.setDark(picked);
    if (!mounted) return;
    showToast(context, picked ? '换成黑夜了，眼睛歇一歇。' : '换回暖白了。');
  }

  Future<void> _openAllFeatures() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AllFeaturesPage(
          store: widget.store,
          onGoTab: widget.onGoTab,
          onGrowthTab: widget.onGrowthTab,
          onFocus: () => widget.onFocus(null),
        ),
      ),
    );
  }

  Future<void> _openQuickSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: YC.cream2,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          20 + MediaQuery.paddingOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: YC.handle,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 12),
            _SetRow(
              icon: Icons.timer_outlined,
              title: '默认专注时长',
              value: '${widget.store.defaultDur} 分钟',
              onTap: () {
                Navigator.pop(ctx);
                _pickDefaultDur();
              },
            ),
            _SetRow(
              icon: Icons.notifications_none_rounded,
              title: '提醒权限',
              value: _notifyOn == true ? '已开启' : '检查 / 开启',
              onTap: () {
                Navigator.pop(ctx);
                _askNotify();
              },
            ),
            _SetRow(
              icon: Icons.info_outline_rounded,
              title: '版本与更新',
              value: 'v$kAppVersion',
              onTap: () {
                Navigator.pop(ctx);
                openAbout(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([widget.store, AiSettings.I]),
      builder: (context, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final store = widget.store;
    final ai = AiSettings.I;
    final focusMinutes = store.focusMinutes;
    final focusText = focusMinutes >= 60
        ? '${focusMinutes ~/ 60}h${focusMinutes % 60 == 0 ? '' : '${focusMinutes % 60}m'}'
        : '${focusMinutes}m';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '个人',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: YC.ink3,
                        letterSpacing: 1.2,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '我的',
                      style: TextStyle(
                        fontFamily: YC.serif,
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              _HeaderAction(
                icon: Icons.settings_outlined,
                onTap: _openQuickSettings,
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => openCatSettings(context),
                child: Container(
                  width: 48,
                  height: 48,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: YC.card,
                    borderRadius: BorderRadius.circular(17),
                    boxShadow: YC.shadowSoft,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset(
                      catFace,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _ProfileCard(
            onTap: () => openCatCard(context),
            daysTogether: store.daysTogether,
            completedCount: store.doneTasks.length,
            streak: store.activeStreak,
            focusText: focusText,
          ),
          const SectionTitle('钱袋'),
          _LedgerEntryCard(
            store: store,
            onTap: () => openLedger(context, store),
          ),
          SectionTitle('生活记录', trailing: '全部 ›', onTrailing: _openAllFeatures),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: .98,
            children: [
              _LifeTile(
                icon: Icons.article_outlined,
                label: '日记',
                color: YC.lifeDiaryBg,
                onTap: () => openLifeRecords(context, store, kind: 'diary'),
              ),
              _LifeTile(
                icon: Icons.chat_bubble_outline_rounded,
                label: '碎碎念',
                color: YC.orangeSoft,
                iconColor: YC.lifeMemoInk,
                onTap: () => openLifeRecords(context, store, kind: 'memo'),
              ),
              _LifeTile(
                icon: Icons.weekend_outlined,
                label: '日子',
                color: YC.apricotSoft,
                iconColor: YC.lifeDateInk,
                onTap: () => openLifeRecords(context, store),
              ),
              _LifeTile(
                icon: Icons.nightlight_outlined,
                label: '复盘',
                color: YC.sageSoft,
                onTap: () => openLifeRecords(context, store, kind: 'review'),
              ),
              _LifeTile(
                icon: Icons.timer_outlined,
                label: '专注',
                color: YC.lifeFocusBg,
                iconColor: YC.lifeFocusInk,
                onTap: () => widget.onFocus(null),
              ),
              _LifeTile(
                icon: Icons.file_download_outlined,
                label: '导出',
                color: YC.lifeExportBg,
                iconColor: YC.lifeExportInk,
                onTap: () => openDataPage(context, store),
              ),
            ],
          ),
          SectionTitle(
            '重要的日子',
            trailing: '${store.importantDays.length} 个 ›',
            onTrailing: () => openImportantDays(context, store),
          ),
          _ImportantDaysCard(
            store: store,
            onTap: () => openImportantDays(context, store),
          ),
          SectionTitle(
            '橘岁满',
            trailing: '角色卡 ›',
            onTrailing: () => openCatCard(context),
          ),
          YCard(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                _SetRow(
                  icon: Icons.badge_outlined,
                  title: '角色卡',
                  value: '橘白猫 · 温和教练',
                  onTap: () => openCatCard(context),
                ),
                _SetRow(
                  icon: Icons.person_outline_rounded,
                  title: '角色与语气',
                  value: ai.persona,
                  onTap: () => openPersonaSettings(context),
                ),
                _SetRow(
                  icon: Icons.headphones_outlined,
                  title: '陪伴模式',
                  value: ai.companionMode,
                  onTap: () => openCompanionModeSettings(context),
                ),
                _SetRow(
                  icon: Icons.view_in_ar_outlined,
                  title: 'AI 模型与连接',
                  value:
                      '${ai.mode == 'proxy' ? '本机代理' : '直连'} · ${ai.ready ? ai.summary : '未连上'}',
                  onTap: () => openCatSettings(context),
                ),
                _SetRow(
                  icon: Icons.psychology_alt_outlined,
                  title: '记忆库',
                  value: '${store.memories.length} 条',
                  onTap: () => openMemoryBank(context, store),
                  last: true,
                ),
              ],
            ),
          ),
          SectionTitle(
            '流程',
            trailing: '${store.sops.length} 套 ›',
            onTrailing: () => openSopPage(context, store),
          ),
          YCard(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _SetRow(
              icon: Icons.sort_rounded,
              title: store.sops.isEmpty
                  ? '还没有流程 · 去建一套'
                  : store.sops.take(3).map((s) => s.title).join(' · '),
              value: '${store.sops.length} 套',
              onTap: () => openSopPage(context, store),
              last: true,
            ),
          ),
          const SectionTitle('偏好与数据'),
          YCard(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                _SetRow(
                  icon: Icons.notifications_none_rounded,
                  title: '提醒与督促',
                  value: _notifyOn == null
                      ? '检查中'
                      : (_notifyOn! ? '已开启' : '还没开启'),
                  onTap: _askNotify,
                ),
                _SetRow(
                  icon: Icons.calendar_month_outlined,
                  title: '每日模板',
                  value: '${store.dayTemplates.length} 套',
                  onTap: () => showDayTemplateSheet(context, store),
                ),
                _SetRow(
                  icon: Icons.cloud_outlined,
                  title: '备份与同步',
                  value: '仅本机',
                  onTap: () => openDataPage(context, store),
                ),
                _SetRow(
                  icon: store.dark
                      ? Icons.dark_mode_outlined
                      : Icons.wb_sunny_outlined,
                  title: '外观',
                  value: store.dark ? '黑夜' : '暖白',
                  onTap: _pickAppearance,
                ),
                _SetRow(
                  icon: Icons.restart_alt_rounded,
                  title: '重置演示数据',
                  value: '${store.visibleTasks.length} 件',
                  onTap: _resetDemo,
                  last: true,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 24, 0, 10),
            child: GestureDetector(
              onTap: () => openAbout(context),
              child: Center(
                child: Text(
                  '橘岁满 v1.0 · 留一处角落，安放你的日子',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: YC.ink3,
                    letterSpacing: .3,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: YC.line)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 19, color: YC.sageDeep),
            const SizedBox(width: 11),
            Expanded(
              child: Text(title, style: TextStyle(fontSize: 13, color: YC.ink)),
            ),
            SizedBox(
              width: 118,
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 11, color: YC.ink3),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 7),
              Icon(Icons.chevron_right_rounded, size: 20, color: YC.faint),
            ] else
              const SizedBox(width: 27),
          ],
        ),
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: YC.line),
        boxShadow: YC.shadowSoft,
      ),
      child: Icon(icon, size: 23, color: YC.ink),
    ),
  );
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.onTap,
    required this.daysTogether,
    required this.completedCount,
    required this.streak,
    required this.focusText,
  });
  final VoidCallback onTap;
  final int daysTogether;
  final int completedCount;
  final int streak;
  final String focusText;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 190,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: YC.profileGradient,
        ),
        border: Border.all(color: YC.profileBorder),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -8,
            top: -2,
            width: 136,
            height: 136,
            child: Transform.rotate(
              angle: .10,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: YC.catBorder, width: 4),
                  boxShadow: YC.shadowSoft,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.asset(
                    catFace,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '小隅',
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                    color: YC.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '和橘岁满一起的第 $daysTogether 天',
                  style: TextStyle(fontSize: 13, color: YC.ink2),
                ),
                const Spacer(),
                Row(
                  children: [
                    _ProfileStat(number: '$completedCount', label: '完成的事'),
                    const SizedBox(width: 25),
                    _ProfileStat(number: '$streak', label: '连续打卡'),
                    const SizedBox(width: 25),
                    _ProfileStat(number: focusText, label: '专注时长'),
                  ],
                ),
                const SizedBox(height: 3),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.number, required this.label});
  final String number;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        number,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: YC.ink,
        ),
      ),
      const SizedBox(height: 5),
      Text(label, style: TextStyle(fontSize: 10.5, color: YC.ink3)),
    ],
  );
}

class _LedgerEntryCard extends StatelessWidget {
  const _LedgerEntryCard({required this.store, required this.onTap});

  final Store store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final book = store.ledger;
    final ov = book.overviewForToday();
    final stats = book.monthStats(book.todayKey.substring(0, 7));
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: YC.heroGradient,
          ),
          borderRadius: BorderRadius.circular(YC.rLg),
          border: Border.all(color: YC.heroBorder),
          boxShadow: YC.shadowSoft,
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: YC.heroChipBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: YC.heroChipBorder),
                  ),
                  child: const Text('🪙', style: TextStyle(fontSize: 21)),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '钱袋 · 记账',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        ov == null
                            ? '本月支出 ${formatMinor(stats.expenseMinor)} · 还没设预算'
                            : '${ov.period.name} · 今天还能花 ${formatMinor(ov.day.remainingMinor)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: YC.ink2),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: YC.ink3),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _LedgerMini(
                    label: '本月支出',
                    value: formatMinor(stats.expenseMinor),
                  ),
                ),
                Expanded(
                  child: _LedgerMini(
                    label: '本期剩余',
                    value: ov == null
                        ? '—'
                        : formatMinor(ov.periodRemainingMinor),
                    color: ov != null && ov.periodRemainingMinor < 0
                        ? YC.danger
                        : null,
                  ),
                ),
                Expanded(
                  child: _LedgerMini(
                    label: '账户总额',
                    value: formatMinor(book.totalBalance),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LedgerMini extends StatelessWidget {
  const _LedgerMini({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 10, color: YC.ink3)),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: color ?? YC.heroInk,
            ),
          ),
        ),
      ],
    );
  }
}

class _ImportantDaysCard extends StatelessWidget {
  const _ImportantDaysCard({required this.store, required this.onTap});

  final Store store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final upcoming = store.upcomingImportantDays(withinDays: 3660);
    final next = upcoming.isEmpty ? null : upcoming.first;
    return YCard(
      padding: const EdgeInsets.fromLTRB(15, 13, 12, 13),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: YC.lifeDiaryBg,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(Icons.cake_outlined, size: 20, color: YC.lifeDateInk),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  next == null ? '记下重要日子' : next.day.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  next == null
                      ? '生日、纪念日、约定，提前提醒你'
                      : '${next.next.month} 月 ${next.next.day} 日 · ${next.day.kindLabel} · '
                            '${next.days == 0 ? '就是今天' : (next.days == 1 ? '明天' : '还有 ${next.days} 天')}',
                  style: TextStyle(fontSize: 10.5, color: YC.ink3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, size: 20, color: YC.ink3),
        ],
      ),
    );
  }
}

class _LifeTile extends StatelessWidget {
  const _LifeTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.iconColor,
  });
  final IconData icon;
  final String label;
  final Color color;
  final Color? iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: YC.line),
        boxShadow: YC.shadowSoft,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 23, color: iconColor ?? YC.sageDeep),
          ),
          const SizedBox(height: 11),
          Text(label, style: TextStyle(fontSize: 12, color: YC.ink2)),
        ],
      ),
    ),
  );
}

class _AppearanceOption extends StatelessWidget {
  const _AppearanceOption({
    required this.palette,
    required this.name,
    required this.note,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final YCPalette palette;
  final String name;
  final String note;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: palette.cream,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? YC.sageDeep : palette.line,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 小预览：用各自配色画一张迷你卡片
            Container(
              height: 74,
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 15,
                        height: 15,
                        decoration: BoxDecoration(
                          color: palette.sageSoft,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Icon(icon, size: 10, color: palette.sageDeep),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 38,
                        height: 5,
                        decoration: BoxDecoration(
                          color: palette.ink3,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 24,
                        height: 9,
                        decoration: BoxDecoration(
                          color: palette.oat,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Container(
                    width: 78,
                    height: 6,
                    decoration: BoxDecoration(
                      color: palette.ink,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    width: 52,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.ink3,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: 46,
                    height: 12,
                    decoration: BoxDecoration(
                      color: palette.sage,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(icon, size: 15, color: palette.sageDeep),
                const SizedBox(width: 5),
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
                const Spacer(),
                if (selected)
                  Icon(
                    Icons.check_circle_rounded,
                    size: 17,
                    color: palette.sageDeep,
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(note, style: TextStyle(fontSize: 10, color: palette.ink3)),
          ],
        ),
      ),
    );
  }
}
