import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import 'cat.dart';
import 'widgets.dart';

/// 一条任务。今天页和「全部任务」共用。
class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.store,
    required this.task,
    this.showDivider = true,
    this.onTap,
    this.dateLabel,
  });

  final Store store;
  final Task task;
  final bool showDivider;
  final VoidCallback? onTap;
  final String? dateLabel;

  @override
  Widget build(BuildContext context) {
    final done = task.done;
    final color = kTagColor[task.tag] ?? YC.sage;
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                TaskCheck(
                  done: done,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    if (done) {
                      store.unfinish(task);
                    } else {
                      final v = store.finishTask(task);
                      showToast(context, v.say);
                    }
                  },
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              task.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                                letterSpacing: -.1,
                                color: done ? YC.ink3 : YC.ink,
                                decoration:
                                    done ? TextDecoration.lineThrough : null,
                                decorationColor: YC.ink3,
                              ),
                            ),
                          ),
                          if (!done && task.nag) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: YC.orangeSoft,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                '督促中',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  color: YC.amber,
                                ),
                              ),
                            ),
                          ],
                          if (!done && task.isRepeatInstance) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: YC.toneBlueBg,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                task.repeatLabel,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  color: YC.toneBlueInk,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            task.tag,
                            style: TextStyle(fontSize: 11, color: YC.ink3),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '·',
                            style: TextStyle(fontSize: 11, color: YC.ink3),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            task.dur > 0 ? '${task.dur} 分钟' : '提醒已开',
                            style: TextStyle(fontSize: 11, color: YC.ink3),
                          ),
                          if (dateLabel != null) ...[
                            const SizedBox(width: 6),
                            Text(
                              '·',
                              style: TextStyle(fontSize: 11, color: YC.ink3),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                dateLabel!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: YC.ink3,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (done && task.review.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            ClipOval(
                              child: Image.asset(
                                catFace,
                                width: 16,
                                height: 16,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '橘岁满：${task.review}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: YC.sageDeep,
                                  height: 1.55,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  task.time.isEmpty ? '—' : task.time,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: YC.ink3,
                    fontFeatures: [FontFeature.tabularFigures()],
                    letterSpacing: .2,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider) const DashedDivider(),
      ],
    );
  }
}
