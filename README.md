# 橘岁满（jusuiman）

自用的 ADHD 友好监督 App，Android 原生。一只橘猫陪你把日子慢慢过好：任务、专注、日程、习惯、记账、日记，数据全部只存本机。

## 界面预览

| 今天 | 日程 | 成长 | 我的 |
|:---:|:---:|:---:|:---:|
| ![今天](docs/screenshots/01-today.png) | ![日程](docs/screenshots/02-schedule.png) | ![成长](docs/screenshots/03-growth.png) | ![我的](docs/screenshots/04-me.png) |

暖米色底 + 鼠尾草绿 + 大圆角卡片，宋体衬线大标题，底部细线描边导航 + 中间凸起的橘猫徽章。

## 功能

- **今天**：今日一句、完成进度环、任务清单、今日习惯、专注小卡、重要日子提醒
- **任务**：全部 / 待办 / 已完成筛选，拆步骤、改期、重复任务、顺延迁移
- **专注**：选任务与时长、全屏倒计时、暂停 / 继续、到点提醒与督促
- **日程**：日 / 3 日 / 周 / 月四视图、时间轴、任务搜索
- **成长**：习惯打卡（日历热力图）、目标进度、专注统计、周复盘、数据洞察
- **钱袋**：多账户记账、收支 / 退款 / 转账、预算周期、月统计
- **橘岁满**：AI 聊天（任务 / 记账 / 目标 / 记忆指令）、角色卡与表情包、重要日子、记忆库、流程、每日模板
- **我的**：暖白 / 黑夜主题、数据备份恢复、版本检查、桌面小组件

## 下载安装

从 [Releases](https://github.com/Y-Pigeons/jusuiman/releases) 下载最新的 `jusuiman-v*.apk` 安装（Android 7.0+ / arm64）。首次安装需允许「安装未知应用」；已装旧版可直接覆盖。

## 关于素材与 AI

应用图标（ico）、橘猫插画与表情贴纸由 AI 图像工具辅助生成，再人工挑选、裁切后接入 App；桌面通知小图标为手工绘制的猫头剪影。界面代码、配色、文案与功能逻辑由人工编写、维护。

> AI 仅用于生成视觉素材，不参与数据写入——你的任务、日记、账本等数据全部只存在本机。

## 开发构建

Flutter 3.50.3 / Dart 3.14.3，JDK 17，Android SDK。

```powershell
cd E:\Documents\默认项目\yiyu_app
flutter pub get
flutter analyze
flutter build apk --release
```

产物在 `build\app\outputs\flutter-apk\`。工程位于中文路径，需保留 `android/gradle.properties` 里的 `android.overridePathCheck=true` 与 `kotlin.incremental=false`。
