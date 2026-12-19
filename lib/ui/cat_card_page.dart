import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'cat.dart';
import 'widgets.dart';

/// 橘岁满的角色卡：从「我的 → 橘岁满」或个人卡进入。
Future<void> openCatCard(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const CatCardPage()),
  );
}

class CatCardPage extends StatelessWidget {
  const CatCardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YC.cream,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
          children: [
            const SubHeader(kicker: '我的 › 橘岁满', title: '橘岁满'),
            const SizedBox(height: 16),
            YCard(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '橘岁满',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                      letterSpacing: .3,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '陪你过日子的一只橘白猫。不是监工。',
                    style: TextStyle(
                      fontSize: 12,
                      color: YC.ink2,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      width: double.infinity,
                      color: YC.cream2,
                      child: Image.asset(
                        catSheet,
                        fit: BoxFit.fitWidth,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36),
                          child: Icon(
                            Icons.pets_rounded,
                            size: 44,
                            color: YC.sage,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const _TraitRow('品种', '橘白猫 · 脖子系鼠尾草绿围巾'),
                  const _TraitRow('性格', '俏皮、治愈、爱吐槽，关键时刻很靠谱'),
                  const _TraitRow('擅长', '规划生活、陪跑启动、发现小确幸'),
                  const _TraitRow('口头禅', '「本猫陪你。先做最小的那一步。」'),
                  const SizedBox(height: 6),
                  const DashedDivider(),
                  const SizedBox(height: 11),
                  Text(
                    '它不会替你做决定，也不会因为你没做完就冷着脸。'
                    '它只是坐在旁边，等你动第一下。\n\n'
                    '15 张表情包已经接进聊天：输入框左边那只爪子。',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: YC.ink2,
                      height: 1.75,
                    ),
                  ),
                ],
              ),
            ),
            const SectionTitle('15 张表情包'),
            YCard(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: GridView.count(
                crossAxisCount: 5,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                childAspectRatio: .82,
                children: [
                  for (final name in stickerOrder)
                    Container(
                      padding: const EdgeInsets.fromLTRB(4, 5, 4, 4),
                      decoration: BoxDecoration(
                        color: YC.cardDim,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: YC.line),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Image.asset(
                              sticker(name),
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            stickerLabel(name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 8.5,
                              color: YC.ink3,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '聊天输入框左边的爪子按钮可以打开表情面板，点一张就发出去。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, color: YC.ink3, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _TraitRow extends StatelessWidget {
  const _TraitRow(this.k, this.v);

  final String k;
  final String v;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Text(
              k,
              style: TextStyle(
                fontSize: 10.5,
                color: YC.ink3,
                letterSpacing: .8,
                height: 1.6,
              ),
            ),
          ),
          Expanded(
            child: Text(
              v,
              style: TextStyle(fontSize: 12, color: YC.ink, height: 1.55),
            ),
          ),
        ],
      ),
    );
  }
}
