import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/store.dart';
import '../theme/tokens.dart';
import 'data_page.dart';
import 'important_days_page.dart';
import 'ledger_page.dart';
import 'life_records_page.dart';
import 'memory_page.dart';
import 'sop_page.dart';
import 'weekly_review_page.dart';

class AllFeaturesPage extends StatefulWidget {
  const AllFeaturesPage({
    super.key,
    required this.store,
    required this.onGoTab,
    required this.onGrowthTab,
    required this.onFocus,
  });

  final Store store;
  final ValueChanged<int> onGoTab;
  final ValueChanged<int> onGrowthTab;
  final VoidCallback onFocus;

  @override
  State<AllFeaturesPage> createState() => _AllFeaturesPageState();
}

class _AllFeaturesPageState extends State<AllFeaturesPage> {
  void _returnToTab(int tab) {
    final callback = widget.onGoTab;
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) => callback(tab));
  }

  void _returnToGrowth(int tab) {
    final callback = widget.onGrowthTab;
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) => callback(tab));
  }

  void _returnToFocus() {
    final callback = widget.onFocus;
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) => callback());
  }

  List<_FeatureGroup> _groups(BuildContext context) {
    final store = widget.store;
    final features = [
      _Feature(
        '今日',
        Icons.checklist_rounded,
        YC.apricot,
        () => _returnToTab(0),
      ),
      _Feature(
        '日历',
        Icons.calendar_month_rounded,
        YC.amber,
        () => _returnToTab(1),
      ),
      _Feature('计时', Icons.timer_rounded, YC.lifeDateInk, _returnToFocus),
      _Feature(
        '习惯',
        Icons.check_circle_rounded,
        YC.sageDeep,
        () => _returnToGrowth(0),
      ),
      _Feature(
        '流程',
        Icons.restart_alt_rounded,
        YC.lifeMemoInk,
        () => openSopPage(context, store),
      ),
      _Feature(
        '进度',
        Icons.bar_chart_rounded,
        YC.toneBlueInk,
        () => _returnToGrowth(3),
      ),
      _Feature(
        '日记',
        Icons.article_rounded,
        YC.toneApricotInk,
        () => openLifeRecords(context, store, kind: 'diary'),
      ),
      _Feature(
        '碎碎念',
        Icons.notes_rounded,
        YC.toneBlueInk,
        () => openLifeRecords(context, store, kind: 'memo'),
      ),
      _Feature(
        'AI洞察',
        Icons.auto_graph_rounded,
        YC.toneApricotInk,
        () => openWeeklyReview(context, store),
      ),
      _Feature(
        '记账',
        Icons.currency_yen_rounded,
        YC.sageDeep,
        () => openLedger(context, store),
      ),
      _Feature(
        '生日',
        Icons.cake_rounded,
        YC.lifeMemoInk,
        () => openImportantDays(context, store),
      ),
      _Feature(
        '自习室',
        Icons.menu_book_rounded,
        YC.amber,
        () => _returnToGrowth(2),
      ),
      _Feature('聊天', Icons.chat_bubble_rounded, YC.sage, () => _returnToTab(2)),
      _Feature(
        '搜索',
        Icons.search_rounded,
        YC.lifeMemoInk,
        () => _searchFeatures(context),
      ),
      _Feature('设置', Icons.settings_rounded, YC.ink3, () => _returnToTab(4)),
      _Feature(
        '记忆库',
        Icons.psychology_rounded,
        YC.toneBlueInk,
        () => openMemoryBank(context, store),
      ),
      _Feature(
        '备份与数据',
        Icons.cloud_upload_rounded,
        YC.lifeExportInk,
        () => openDataPage(context, store),
      ),
    ];

    return [
      _FeatureGroup('计划与行动', features.sublist(0, 6)),
      _FeatureGroup('记录与成长', features.sublist(6, 12)),
      _FeatureGroup('更多服务', features.sublist(12)),
    ];
  }

  Future<void> _searchFeatures(BuildContext context) async {
    final controller = TextEditingController();
    final features = [for (final group in _groups(context)) ...group.features];
    final selected = await showModalBottomSheet<_Feature>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final query = controller.text.trim().toLowerCase();
          final results = features
              .where((feature) => feature.title.toLowerCase().contains(query))
              .toList();
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .72,
              ),
              decoration: BoxDecoration(
                color: YC.cream2,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                16 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: YC.handle,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 15),
                  Text(
                    '搜索功能',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: YC.ink,
                    ),
                  ),
                  const SizedBox(height: 11),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    onChanged: (_) => setSheetState(() {}),
                    decoration: InputDecoration(
                      hintText: '输入功能名称',
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: YC.card,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: YC.line),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: YC.line),
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: results.isEmpty
                        ? Center(
                            child: Text(
                              '没有找到这个功能',
                              style: TextStyle(color: YC.ink3, fontSize: 12),
                            ),
                          )
                        : ListView.builder(
                            itemCount: results.length,
                            itemBuilder: (context, index) {
                              final feature = results[index];
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  feature.icon,
                                  color: feature.color,
                                ),
                                title: Text(feature.title),
                                trailing: Icon(
                                  Icons.chevron_right_rounded,
                                  color: YC.ink3,
                                ),
                                onTap: () =>
                                    Navigator.of(sheetContext).pop(feature),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    controller.dispose();
    if (selected != null && mounted) selected.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups(context);
    return Scaffold(
      backgroundColor: YC.cream,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
          children: [
            Row(
              children: [
                Material(
                  color: YC.card,
                  borderRadius: BorderRadius.circular(13),
                  child: InkWell(
                    onTap: () => Navigator.of(context).maybePop(),
                    borderRadius: BorderRadius.circular(13),
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Icon(
                        Icons.chevron_left_rounded,
                        color: YC.ink,
                        size: 22,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: YC.sageSoft,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(Icons.apps_rounded, color: YC.sageDeep, size: 21),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '全部功能',
                    style: TextStyle(
                      fontFamily: YC.serif,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: YC.ink,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '搜索功能',
                  onPressed: () => _searchFeatures(context),
                  icon: Icon(Icons.search_rounded, color: YC.ink2),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final group in groups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
                child: Text(
                  group.title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: YC.ink2,
                    letterSpacing: .3,
                  ),
                ),
              ),
              _FeatureGrid(group: group),
            ],
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 4),
              child: Center(
                child: Text(
                  '常用的，都收在这里。',
                  style: TextStyle(fontSize: 10.5, color: YC.ink3),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureGroup {
  const _FeatureGroup(this.title, this.features);

  final String title;
  final List<_Feature> features;
}

class _Feature {
  const _Feature(this.title, this.icon, this.color, this.onTap);

  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid({required this.group});

  final _FeatureGroup group;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 9),
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: YC.line),
        boxShadow: YC.shadowSoft,
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: group.features.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
          childAspectRatio: 1.06,
        ),
        itemBuilder: (context, index) {
          final feature = group.features[index];
          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                feature.onTap();
              },
              borderRadius: BorderRadius.circular(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: feature.color.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Icon(feature.icon, size: 21, color: feature.color),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    feature.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: YC.ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
