/// 按任务标题给一个「先做哪三步」的建议，文案和原型 stepsFor 一致。
List<String> suggestSteps(String title) {
  final t = title.trim();
  if (RegExp(r'写|汇报|文档|论文|稿|方案').hasMatch(t)) {
    return ['打开文档，光标放到第一行', '写一句最丑的开头', '不改它，回来跟本猫说'];
  }
  if (RegExp(r'题|卷|练习|考试|复习').hasMatch(t)) {
    return ['翻到要做的第 1 题', '只做 5 道，先不看答案', '对答案，标出错的那一道'];
  }
  if (RegExp(r'读|书|文献|听力').hasMatch(t)) {
    return ['翻到今天要读的那一页', '读 3 页，划一句', '把那句抄下来'];
  }
  if (RegExp(r'回|邮件|消息|问|联系').hasMatch(t)) {
    return ['打开对话框', '先写一句结论', '再补一句原因，发出去'];
  }
  if (RegExp(r'收|整理|打扫|房间|洗').hasMatch(t)) {
    return ['先把桌面上的东西归位', '拿个袋子装垃圾', '最后擦一遍桌子'];
  }
  return ['把要用到的东西打开', '做 10 分钟，做多少算多少', '回来告诉本猫做到哪了'];
}
