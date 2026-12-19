import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/store.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

Future<void> openDataPage(BuildContext context, Store store) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => DataPage(store: store)));
}

class DataPage extends StatelessWidget {
  const DataPage({super.key, required this.store});

  final Store store;

  Future<void> _backup(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: store.exportBackup()));
      if (!context.mounted) return;
      HapticFeedback.lightImpact();
      showToast(context, '备份复制好了。找个地方粘起来存着。');
    } catch (_) {
      if (!context.mounted) return;
      showToast(context, '复制失败了，再点一次试试。');
    }
  }

  Future<void> _restore(BuildContext context) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: YC.cream2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('粘贴备份', style: TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '把之前复制走的那段备份文字粘进来。会用备份整份换掉现在的任务、专注和记账记录；旧备份里没有记账部分时，现在的账本会保留。',
              style: TextStyle(fontSize: 11.5, color: YC.ink2, height: 1.65),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: YC.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: YC.line),
              ),
              child: TextField(
                controller: ctrl,
                maxLines: 5,
                minLines: 3,
                style: TextStyle(
                  fontSize: 11,
                  color: YC.ink,
                  height: 1.5,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '在这里长按 → 粘贴',
                  hintStyle: TextStyle(fontSize: 12, color: YC.muted),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('算了', style: TextStyle(color: YC.ink3)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              '恢复',
              style: TextStyle(color: YC.sageDeep, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (ok != true) {
      ctrl.dispose();
      return;
    }
    final text = ctrl.text;
    ctrl.dispose();
    if (text.trim().isEmpty) {
      if (context.mounted) showToast(context, '没粘东西进来，现在的数据没动。');
      return;
    }
    final done = store.importBackup(text);
    if (!context.mounted) return;
    if (done) {
      HapticFeedback.mediumImpact();
      showToast(
        context,
        '恢复好了：${store.tasks.length} 件事、${store.sessions.length} 段专注、${store.ledger.txs.length} 笔账。',
      );
    } else {
      showToast(context, '这段文字不认识，现在的数据没动。');
    }
  }

  Future<void> _clear(BuildContext context) async {
    final n = store.tasks.length;
    final m = store.sessions.length;
    final l = store.ledger.txs.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: YC.cream2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('清除全部数据？', style: TextStyle(fontSize: 16)),
        content: Text(
          '$n 件事、$m 段专注记录和 $l 笔记账会一起清掉，清掉就找不回来了。\n'
          '建议先复制一份备份。日记、碎碎念、复盘、AI 配置和提醒设置不动；记账会回到默认账户和分类。',
          style: TextStyle(fontSize: 12.5, color: YC.ink2, height: 1.7),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('算了', style: TextStyle(color: YC.ink3)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              '清掉',
              style: TextStyle(
                color: YC.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    store.clearAll();
    if (!context.mounted) return;
    showToast(context, '清空了。今天重新开始。');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YC.cream,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            final bytes = utf8.encode(store.exportBackup()).length;
            final size = bytes < 1024
                ? '$bytes B'
                : '${(bytes / 1024).toStringAsFixed(1)} KB';
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              children: [
                const SubHeader(kicker: '我的 › 数据', title: '数据'),
                const SizedBox(height: 18),
                YCard(
                  padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _Stat('${store.visibleTasks.length}', '件事'),
                          _Stat('${store.sessions.length}', '段专注'),
                          _Stat('${store.ledger.txs.length}', '笔账'),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${store.logs.length} 条记录（含任务日志）',
                        style: TextStyle(fontSize: 10, color: YC.ink3),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '整份数据 $size · 只在这台手机上，不上传',
                        style: TextStyle(fontSize: 10.5, color: YC.ink3),
                      ),
                    ],
                  ),
                ),
                const SectionTitle('备份'),
                YCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '把整份数据带走',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '任务、专注记录、记账、日记、碎碎念和复盘压成一段文字复制走。粘到备忘录、发给自己、存到电脑里都行。',
                        style: TextStyle(
                          fontSize: 11,
                          color: YC.ink2,
                          height: 1.65,
                        ),
                      ),
                      const SizedBox(height: 12),
                      YButton(
                        text: '复制备份',
                        icon: Icons.copy_rounded,
                        onTap: () => _backup(context),
                      ),
                    ],
                  ),
                ),
                const SectionTitle('恢复'),
                YCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '从备份恢复',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '换手机或者手滑清掉了：把备份文字粘回来，任务、专注和账本都会回来。恢复会整份换掉现在的内容。',
                        style: TextStyle(
                          fontSize: 11,
                          color: YC.ink2,
                          height: 1.65,
                        ),
                      ),
                      const SizedBox(height: 12),
                      YButton(
                        text: '粘贴备份恢复',
                        ghost: true,
                        icon: Icons.content_paste_rounded,
                        onTap: () => _restore(context),
                      ),
                    ],
                  ),
                ),
                const SectionTitle('清除'),
                YCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '清除全部数据',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '把任务、专注记录、记账流水、日记、碎碎念和复盘清空（记账回到默认账户和分类）。清完可以再从「我的 → 回到演示数据」拿回最初的示例。',
                        style: TextStyle(
                          fontSize: 11,
                          color: YC.ink2,
                          height: 1.65,
                        ),
                      ),
                      const SizedBox(height: 12),
                      YButton(
                        text: '清除全部数据',
                        ghost: true,
                        danger: true,
                        icon: Icons.delete_outline_rounded,
                        onTap: () => _clear(context),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(2, 16, 2, 0),
                  child: Text(
                    '备份里只是纯文字，本猫读不懂也没关系；恢复的时候只认橘岁满自己导出的那段。',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: YC.ink3,
                      height: 1.8,
                    ),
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

class _Stat extends StatelessWidget {
  const _Stat(this.num, this.label);

  final String num;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            num,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 3),
          Text(label, style: TextStyle(fontSize: 10.5, color: YC.ink3)),
        ],
      ),
    );
  }
}
