import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 一套完整配色。暖白（默认）和黑夜共用同一组语义字段，
/// 界面里只引用语义名，不直接写死某个颜色。
class YCPalette {
  const YCPalette({
    required this.cream,
    required this.cream2,
    required this.card,
    required this.cardDim,
    required this.oat,
    required this.oat2,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.sage,
    required this.sageDeep,
    required this.sageSoft,
    required this.sageTint,
    required this.apricot,
    required this.apricotSoft,
    required this.orange,
    required this.orangeSoft,
    required this.line,
    required this.dash,
    required this.danger,
    required this.dangerBg,
    required this.dangerBorder,
    required this.warn,
    required this.amber,
    required this.muted,
    required this.faint,
    required this.handle,
    required this.tabIdle,
    required this.navBg,
    required this.navBorder,
    required this.barBg,
    required this.ghostBg,
    required this.catBorder,
    required this.checkBg,
    required this.checkBorder,
    required this.progressTrack,
    required this.doneStripe,
    required this.heroGradient,
    required this.heroBorder,
    required this.heroInk,
    required this.heroChipBg,
    required this.heroChipBorder,
    required this.profileGradient,
    required this.profileBorder,
    required this.focusBlockBg,
    required this.focusBlockBorder,
    required this.statTint,
    required this.statTintBorder,
    required this.statTintLine,
    required this.toneBlueBg,
    required this.toneBlueInk,
    required this.toneApricotInk,
    required this.lifeDiaryBg,
    required this.lifeFocusBg,
    required this.lifeFocusInk,
    required this.lifeExportBg,
    required this.lifeExportInk,
    required this.lifeMemoInk,
    required this.lifeDateInk,
    required this.buttonShadow,
    required this.accentShadow,
    required this.accentShadowStrong,
    required this.avatarShadow,
    required this.photoShadow,
    required this.blockShadow,
    required this.sheetShadow,
    required this.tinyShadow,
    required this.ringShadow,
    required this.tabCatShadowOn,
    required this.tabCatShadowOff,
    required this.toastBg,
    required this.toastFg,
    required this.toastShadow,
    required this.shadowSoft,
    required this.tagStudy,
  });

  // 底色
  final Color cream;
  final Color cream2;
  final Color card;
  final Color cardDim;
  final Color oat;
  final Color oat2;

  // 墨色
  final Color ink;
  final Color ink2;
  final Color ink3;

  // 鼠尾草绿
  final Color sage;
  final Color sageDeep;
  final Color sageSoft;
  final Color sageTint;

  // 杏 / 橘
  final Color apricot;
  final Color apricotSoft;
  final Color orange;
  final Color orangeSoft;

  // 线与辅助色
  final Color line;
  final Color dash;
  final Color danger;
  final Color dangerBg;
  final Color dangerBorder;
  final Color warn;
  final Color amber;
  final Color muted;
  final Color faint;
  final Color handle;
  final Color tabIdle;

  // 外壳 / 输入区
  final Color navBg;
  final Color navBorder;
  final Color barBg;
  final Color ghostBg;
  final Color catBorder;
  final Color checkBg;
  final Color checkBorder;
  final Color progressTrack;
  final Color doneStripe;

  // 装饰卡片
  final List<Color> heroGradient;
  final Color heroBorder;
  final Color heroInk;
  final Color heroChipBg;
  final Color heroChipBorder;
  final List<Color> profileGradient;
  final Color profileBorder;
  final Color focusBlockBg;
  final Color focusBlockBorder;
  final Color statTint;
  final Color statTintBorder;
  final Color statTintLine;
  final Color toneBlueBg;
  final Color toneBlueInk;
  final Color toneApricotInk;
  final Color lifeDiaryBg;
  final Color lifeFocusBg;
  final Color lifeFocusInk;
  final Color lifeExportBg;
  final Color lifeExportInk;
  final Color lifeMemoInk;
  final Color lifeDateInk;

  // 阴影
  final Color buttonShadow;
  final Color accentShadow;
  final Color accentShadowStrong;
  final Color avatarShadow;
  final Color photoShadow;
  final Color blockShadow;
  final Color sheetShadow;
  final Color tinyShadow;
  final Color ringShadow;
  final Color tabCatShadowOn;
  final Color tabCatShadowOff;
  final Color toastBg;
  final Color toastFg;
  final Color toastShadow;
  final List<BoxShadow> shadowSoft;

  // 学习标签色
  final Color tagStudy;
}

/// 暖白：从网页版 css/style.css 的 :root 原样搬过来的那套。
const ycLight = YCPalette(
  cream: Color(0xFFF7F5EF),
  cream2: Color(0xFFFBF9F3),
  card: Color(0xFFFFFFFF),
  cardDim: Color(0xFFFBFAF6),
  oat: Color(0xFFEFEAE0),
  oat2: Color(0xFFE9E4D8),
  ink: Color(0xFF3D3A33),
  ink2: Color(0xFF6E6A60),
  ink3: Color(0xFFA19B8E),
  sage: Color(0xFF879B83),
  sageDeep: Color(0xFF6E8368),
  sageSoft: Color(0xFFE6ECDF),
  sageTint: Color(0xFFF0F3EA),
  apricot: Color(0xFFDCA98F),
  apricotSoft: Color(0xFFF7E7DB),
  orange: Color(0xFFEFA45E),
  orangeSoft: Color(0xFFFBEDDD),
  line: Color(0x133D3A33),
  dash: Color(0x263D3A33),
  danger: Color(0xFFB4674F),
  dangerBg: Color(0x14B4674F),
  dangerBorder: Color(0x33B4674F),
  warn: Color(0xFFA9553D),
  amber: Color(0xFFB87A3C),
  muted: Color(0xFFC6C0B3),
  faint: Color(0xFFCFC9BC),
  handle: Color(0xFFDED8CA),
  tabIdle: Color(0xFFB3AC9E),
  navBg: Color(0xEDFCFAF5),
  navBorder: Color(0x123D3A33),
  barBg: Color(0xFDFCFAF5),
  ghostBg: Color(0xB8FFFFFF),
  catBorder: Color(0xFFFFFFFF),
  checkBg: Color(0xFFFFFFFF),
  checkBorder: Color(0xFFD3CCBC),
  progressTrack: Color(0xFFEDE9DE),
  doneStripe: Color(0xFFC9C3B4),
  heroGradient: [Color(0xFFFBFAF4), Color(0xFFF1F4E9), Color(0xFFEDF1E4)],
  heroBorder: Color(0x38879B83),
  heroInk: Color(0xFF42463B),
  heroChipBg: Color(0xD9FFFFFF),
  heroChipBorder: Color(0x33879B83),
  profileGradient: [Color(0xFFF8F8F0), Color(0xFFEDF1E5)],
  profileBorder: Color(0x1A6E8368),
  focusBlockBg: Color(0xF2EDF2E8),
  focusBlockBorder: Color(0x4D879B83),
  statTint: Color(0x80EDF2E8),
  statTintBorder: Color(0x33879B83),
  statTintLine: Color(0x26879B83),
  toneBlueBg: Color(0xFFE7EDF5),
  toneBlueInk: Color(0xFF5C728C),
  toneApricotInk: Color(0xFFA9714F),
  lifeDiaryBg: Color(0xFFF3EEDF),
  lifeFocusBg: Color(0xFFE7EDF3),
  lifeFocusInk: Color(0xFF718AA4),
  lifeExportBg: Color(0xFFF0EDE4),
  lifeExportInk: Color(0xFF9B927F),
  lifeMemoInk: Color(0xFFC17D43),
  lifeDateInk: Color(0xFFB8795D),
  buttonShadow: Color(0x266E8368),
  accentShadow: Color(0xE66E8368),
  accentShadowStrong: Color(0xBF6E8368),
  avatarShadow: Color(0x663D3A33),
  photoShadow: Color(0x803D3A33),
  blockShadow: Color(0x803D3A33),
  sheetShadow: Color(0x593D3A33),
  tinyShadow: Color(0x143D3A33),
  ringShadow: Color(0x29879B83),
  tabCatShadowOn: Color(0xBF6E8368),
  tabCatShadowOff: Color(0x8C3D3A33),
  toastBg: Color(0xEB34302A),
  toastFg: Color(0xFFFBF8F0),
  toastShadow: Color(0x33000000),
  shadowSoft: [
    BoxShadow(color: Color(0x083D3A33), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(
      color: Color(0x143D3A33),
      blurRadius: 20,
      offset: Offset(0, 8),
      spreadRadius: -16,
    ),
  ],
  tagStudy: Color(0xFF8FA6C0),
);

/// 黑夜：深暖灰底 + 低亮度卡片，橘猫和鼠尾草绿保持原来的色相，
/// 不是简单反色，夜里看也不刺眼。
const ycDark = YCPalette(
  cream: Color(0xFF191816),
  cream2: Color(0xFF22201D),
  card: Color(0xFF262420),
  cardDim: Color(0xFF22211E),
  oat: Color(0xFF302D27),
  oat2: Color(0xFF3A362F),
  ink: Color(0xFFF2EDE2),
  ink2: Color(0xFFBDB6A8),
  ink3: Color(0xFF8F887A),
  sage: Color(0xFF8FA78A),
  sageDeep: Color(0xFF7E9A78),
  sageSoft: Color(0xFF2B3628),
  sageTint: Color(0xFF222A20),
  apricot: Color(0xFFDFAF96),
  apricotSoft: Color(0xFF3A2C24),
  orange: Color(0xFFEFA45E),
  orangeSoft: Color(0xFF3A2D20),
  line: Color(0x17F1ECE1),
  dash: Color(0x33F1ECE1),
  danger: Color(0xFFE28F78),
  dangerBg: Color(0x26E28F78),
  dangerBorder: Color(0x4DE28F78),
  warn: Color(0xFFE39A80),
  amber: Color(0xFFE8B172),
  muted: Color(0xFF6E685B),
  faint: Color(0xFF7A7468),
  handle: Color(0xFF4E493F),
  tabIdle: Color(0xFF7E7768),
  navBg: Color(0xF2201E1B),
  navBorder: Color(0x1AF1ECE1),
  barBg: Color(0xFF201E1B),
  ghostBg: Color(0x14F1ECE1),
  catBorder: Color(0xFF35312B),
  checkBg: Color(0xFF2E2B26),
  checkBorder: Color(0xFF5A5448),
  progressTrack: Color(0xFF3A352D),
  doneStripe: Color(0xFF5C564B),
  heroGradient: [Color(0xFF2A2D25), Color(0xFF282F26), Color(0xFF232A20)],
  heroBorder: Color(0x4D7E9978),
  heroInk: Color(0xFFE9E3D5),
  heroChipBg: Color(0xB32B3327),
  heroChipBorder: Color(0x4D7E9978),
  profileGradient: [Color(0xFF2C2F27), Color(0xFF263026)],
  profileBorder: Color(0x337E9978),
  focusBlockBg: Color(0xFF263025),
  focusBlockBorder: Color(0x4D7E9978),
  statTint: Color(0xFF252E23),
  statTintBorder: Color(0x4D7E9978),
  statTintLine: Color(0x337E9978),
  toneBlueBg: Color(0xFF28323D),
  toneBlueInk: Color(0xFF9DB7D3),
  toneApricotInk: Color(0xFFE0AE90),
  lifeDiaryBg: Color(0xFF353226),
  lifeFocusBg: Color(0xFF28303A),
  lifeFocusInk: Color(0xFF9AB6D4),
  lifeExportBg: Color(0xFF302E29),
  lifeExportInk: Color(0xFFB0A99A),
  lifeMemoInk: Color(0xFFE2A76A),
  lifeDateInk: Color(0xFFE2A488),
  buttonShadow: Color(0x4D000000),
  accentShadow: Color(0x99000000),
  accentShadowStrong: Color(0x99000000),
  avatarShadow: Color(0x66000000),
  photoShadow: Color(0x80000000),
  blockShadow: Color(0x80000000),
  sheetShadow: Color(0x99000000),
  tinyShadow: Color(0x33000000),
  ringShadow: Color(0x407E9978),
  tabCatShadowOn: Color(0x99000000),
  tabCatShadowOff: Color(0x66000000),
  toastBg: Color(0xF23B352C),
  toastFg: Color(0xFFFBF8F0),
  toastShadow: Color(0x33000000),
  shadowSoft: [
    BoxShadow(color: Color(0x1A000000), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(
      color: Color(0x33000000),
      blurRadius: 20,
      offset: Offset(0, 8),
      spreadRadius: -16,
    ),
  ],
  tagStudy: Color(0xFF93AEC9),
);

YCPalette _active = ycLight;

YCPalette get ycPalette => _active;
bool get ycIsDark => identical(_active, ycDark);

/// 切换当前调色板；界面重绘后会全部读到新的一套。
void setYCPalette(bool dark) {
  _active = dark ? ycDark : ycLight;
}

/// 状态栏 / 导航栏跟着深浅色走。
void applySystemChrome(bool dark) {
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor:
          dark ? const Color(0xFF201E1B) : const Color(0xFFFCFAF5),
      systemNavigationBarIconBrightness:
          dark ? Brightness.light : Brightness.dark,
    ),
  );
}

/// 语义化设计 token。颜色都是动态 getter，会跟着当前调色板走。
abstract final class YC {
  // 底色
  static Color get cream => _active.cream;
  static Color get cream2 => _active.cream2;
  static Color get card => _active.card;
  static Color get cardDim => _active.cardDim;
  static Color get oat => _active.oat;
  static Color get oat2 => _active.oat2;

  // 墨色
  static Color get ink => _active.ink;
  static Color get ink2 => _active.ink2;
  static Color get ink3 => _active.ink3;

  // 鼠尾草绿
  static Color get sage => _active.sage;
  static Color get sageDeep => _active.sageDeep;
  static Color get sageSoft => _active.sageSoft;
  static Color get sageTint => _active.sageTint;

  // 杏 / 橘
  static Color get apricot => _active.apricot;
  static Color get apricotSoft => _active.apricotSoft;
  static Color get orange => _active.orange;
  static Color get orangeSoft => _active.orangeSoft;

  // 线与辅助色
  static Color get line => _active.line;
  static Color get dash => _active.dash;
  static Color get danger => _active.danger;
  static Color get dangerBg => _active.dangerBg;
  static Color get dangerBorder => _active.dangerBorder;
  static Color get warn => _active.warn;
  static Color get amber => _active.amber;
  static Color get muted => _active.muted;
  static Color get faint => _active.faint;
  static Color get handle => _active.handle;
  static Color get tabIdle => _active.tabIdle;

  // 外壳 / 输入区
  static Color get navBg => _active.navBg;
  static Color get navBorder => _active.navBorder;
  static Color get barBg => _active.barBg;
  static Color get ghostBg => _active.ghostBg;
  static Color get catBorder => _active.catBorder;
  static Color get checkBg => _active.checkBg;
  static Color get checkBorder => _active.checkBorder;
  static Color get progressTrack => _active.progressTrack;
  static Color get doneStripe => _active.doneStripe;

  // 装饰卡片
  static List<Color> get heroGradient => _active.heroGradient;
  static Color get heroBorder => _active.heroBorder;
  static Color get heroInk => _active.heroInk;
  static Color get heroChipBg => _active.heroChipBg;
  static Color get heroChipBorder => _active.heroChipBorder;
  static List<Color> get profileGradient => _active.profileGradient;
  static Color get profileBorder => _active.profileBorder;
  static Color get focusBlockBg => _active.focusBlockBg;
  static Color get focusBlockBorder => _active.focusBlockBorder;
  static Color get statTint => _active.statTint;
  static Color get statTintBorder => _active.statTintBorder;
  static Color get statTintLine => _active.statTintLine;
  static Color get toneBlueBg => _active.toneBlueBg;
  static Color get toneBlueInk => _active.toneBlueInk;
  static Color get toneApricotInk => _active.toneApricotInk;
  static Color get lifeDiaryBg => _active.lifeDiaryBg;
  static Color get lifeFocusBg => _active.lifeFocusBg;
  static Color get lifeFocusInk => _active.lifeFocusInk;
  static Color get lifeExportBg => _active.lifeExportBg;
  static Color get lifeExportInk => _active.lifeExportInk;
  static Color get lifeMemoInk => _active.lifeMemoInk;
  static Color get lifeDateInk => _active.lifeDateInk;

  // 阴影
  static Color get buttonShadow => _active.buttonShadow;
  static Color get accentShadow => _active.accentShadow;
  static Color get accentShadowStrong => _active.accentShadowStrong;
  static Color get avatarShadow => _active.avatarShadow;
  static Color get photoShadow => _active.photoShadow;
  static Color get blockShadow => _active.blockShadow;
  static Color get sheetShadow => _active.sheetShadow;
  static Color get tinyShadow => _active.tinyShadow;
  static Color get ringShadow => _active.ringShadow;
  static Color get tabCatShadowOn => _active.tabCatShadowOn;
  static Color get tabCatShadowOff => _active.tabCatShadowOff;
  static Color get toastBg => _active.toastBg;
  static Color get toastFg => _active.toastFg;
  static Color get toastShadow => _active.toastShadow;
  static List<BoxShadow> get shadowSoft => _active.shadowSoft;

  // 圆角
  static const rXl = 24.0;
  static const rLg = 20.0;
  static const rMd = 16.0;
  static const rSm = 14.0;

  // 衬线字体族（设计稿大标题用思源宋体，正文仍用系统无衬线）
  static const serif = 'NotoSerifSC';

  // 专注层（本来就是深色场景，两套主题下保持一致）
  static const focusInk = Color(0xFFF6F2E7);
  static const focusTop = Color(0xFF3A4532);
  static const focusBottom = Color(0xFF2B342A);
  static const focusRing = Color(0xFFE8EEDF);
  static const focusBtnInk = Color(0xFF37432F);
}

ThemeData jusuimanTheme({bool dark = false}) {
  final brightness = dark ? Brightness.dark : Brightness.light;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: YC.sage,
      brightness: brightness,
    ).copyWith(
      primary: YC.sageDeep,
      surface: YC.card,
    ),
    scaffoldBackgroundColor: YC.cream,
    dialogTheme: DialogThemeData(backgroundColor: YC.cream2),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: YC.ink,
      displayColor: YC.ink,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
  );
}

Map<String, Color> get kTagColor => {
  '工作': YC.sage,
  '学习': _active.tagStudy,
  '生活': YC.apricot,
};
