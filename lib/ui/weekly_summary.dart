import 'package:flutter/material.dart';

import '../data/store.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

/// 周日汇总：周日当天在首页把打开了「周日汇总」的重复任务
/// 这周做了几次，一句话说给你听。
class WeeklySummaryCard extends StatelessWidget {
  const WeeklySummaryCard({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    if (DateTime.now().weekday != DateTime.sunday) {
      return const SizedBox.shrink();
    }
    final defs = store.weeklySummaryDefs;
    if (defs.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: YCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_graph_rounded,
                  size: 16,
                  color: YC.sageDeep,
                ),
                const SizedBox(width: 6),
                Text(
                  '周日汇总',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: YC.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...defs.map((def) {
              final n = store.weeklyDoneCount(def);
              return Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  n > 0
                      ? '「${def.title}」这周做了 $n 次。做一次算一次，下周接着来。'
                      : '「${def.title}」这周做了 0 次。没关系，下周挑一天重新开始。',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: YC.ink2,
                    height: 1.55,
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
