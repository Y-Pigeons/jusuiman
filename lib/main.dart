import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/store.dart';
import 'notify/reminders.dart';
import 'theme/tokens.dart';
import 'ui/app_shell.dart';
import 'ui/widgets.dart';

const _widgetChannel = MethodChannel('com.jusuiman.app/widget');

/// 让桌面小组件跟着本机数据刷新；没有小组件或平台不支持时静默跳过。
Future<void> _refreshWidget() async {
  try {
    await _widgetChannel.invokeMethod('refresh');
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 通知初始化失败也不能让 App 起不来
  try {
    await Reminders.init();
  } catch (_) {}
  final store = await Store.boot();
  setYCPalette(store.dark);
  applySystemChrome(store.dark);
  store.onPersist = () {
    Reminders.sync(store.tasks, store.today);
    _refreshWidget();
  };
  await Reminders.sync(store.tasks, store.today);
  _refreshWidget();

  runApp(JusuimanApp(store: store));
}

class JusuimanApp extends StatelessWidget {
  const JusuimanApp({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: store.themeMode,
      builder: (context, dark, _) => MaterialApp(
        title: '橘岁满',
        debugShowCheckedModeBanner: false,
        navigatorKey: rootNavKey,
        theme: jusuimanTheme(dark: dark),
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: AppShell(store: store),
      ),
    );
  }
}
