import 'package:flutter/material.dart';

import '../app_info.dart';
import '../data/update_service.dart';
import '../theme/tokens.dart';
import 'cat.dart';
import 'widgets.dart';

Future<void> openAbout(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const AboutPage()));
}

/// 版本比较：a 比 b 新返回正数，一样返回 0。
int compareVersion(String a, String b) {
  List<int> parse(String value) {
    var version = value.trim().replaceFirst(RegExp(r'^[vV]'), '');
    version = version.split('+').first.split('-').first;
    final parts = version
        .split('.')
        .map((part) => int.tryParse(part.trim()) ?? 0)
        .toList();
    while (parts.length < 3) {
      parts.add(0);
    }
    return parts;
  }

  final left = parse(a);
  final right = parse(b);
  for (var index = 0; index < 3; index++) {
    if (left[index] != right[index]) return left[index] - right[index];
  }
  return 0;
}

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  bool _checking = false;
  bool _downloading = false;
  UpdateCheckResult? _result;
  String _status = '正在连接橘岁满的公网更新源…';
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (_checking || _downloading) return;
    setState(() {
      _checking = true;
      _status = '正在检查更新…';
    });
    try {
      final result = await UpdateService.check();
      if (!mounted) return;
      setState(() {
        _result = result;
        _status = result.hasUpdate
            ? '发现新版本 v${result.latest.versionName}（当前 v${result.currentVersionName}）。'
            : '当前已是最新版本 v${result.currentVersionName}。';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _status = error.toString());
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _update() async {
    final manifest = _result?.latest;
    if (manifest == null || _downloading) return;
    try {
      final allowed = await UpdateService.canInstall();
      if (!allowed) {
        setState(() => _status = '先允许「橘岁满」安装未知应用。打开系统设置授权后，回来再点更新。');
        await UpdateService.openInstallSettings();
        return;
      }

      setState(() {
        _downloading = true;
        _progress = 0;
        _status = '正在下载 v${manifest.versionName}…';
      });
      await UpdateService.downloadAndInstall(
        manifest,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _progress = progress.percent;
            _status = progress.total > 0
                ? '正在下载 v${manifest.versionName} · ${progress.percent}%'
                : '正在下载 v${manifest.versionName}…';
          });
        },
      );
      if (mounted) {
        setState(() => _status = '下载完成，已打开 Android 安装器；确认安装即可更新。');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _status = '更新失败：$error');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final updateAvailable = _result?.hasUpdate == true;
    final statusColor = updateAvailable
        ? YC.warn
        : (_result == null && !_checking ? YC.warn : YC.sageDeep);
    final statusBackground = updateAvailable
        ? YC.apricotSoft
        : (_result == null && !_checking ? YC.apricotSoft : YC.sageSoft);

    return Scaffold(
      backgroundColor: YC.cream,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            const SubHeader(kicker: '我的 › 版本', title: '关于与更新'),
            const SizedBox(height: 26),
            Center(
              child: Column(
                children: [
                  Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      color: YC.cream,
                      border: Border.all(color: YC.catBorder, width: 3),
                      boxShadow: YC.shadowSoft,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(23),
                      child: Image.asset(
                        appIcon,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    kAppName,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '版本 ${_result?.currentVersionName ?? kAppVersion}'
                    ' · build ${_result?.currentVersionCode ?? kAppBuild}',
                    style: TextStyle(fontSize: 12, color: YC.ink2),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '原生第一版 · 留一处角落，安放你的日子',
                    style: TextStyle(fontSize: 11, color: YC.ink3),
                  ),
                ],
              ),
            ),
            const SectionTitle('版本与更新'),
            YCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '户外也能检查和更新',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '通过橘岁满的公网更新源获取版本清单和 APK，不依赖家里的电脑。下载安装后由 Android 系统确认。',
                    style: TextStyle(
                      fontSize: 11,
                      color: YC.ink2,
                      height: 1.65,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: statusBackground,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _status,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: statusColor,
                        height: 1.6,
                      ),
                    ),
                  ),
                  if (_downloading) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: _progress > 0 ? _progress / 100 : null,
                        minHeight: 6,
                        backgroundColor: YC.oat,
                        color: YC.sageDeep,
                      ),
                    ),
                  ],
                  if (updateAvailable) ...[
                    const SizedBox(height: 10),
                    if (_result!.latest.notes.isNotEmpty)
                      Text(
                        '更新内容：${_result!.latest.notes}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: YC.ink2,
                          height: 1.65,
                        ),
                      ),
                    const SizedBox(height: 12),
                    YButton(
                      text: _downloading
                          ? '正在下载 $_progress%'
                          : '下载并安装 v${_result!.latest.versionName}',
                      icon: Icons.download_rounded,
                      busy: _downloading,
                      onTap: _downloading ? null : _update,
                    ),
                  ],
                  const SizedBox(height: 10),
                  YButton(
                    text: _checking ? '正在检查…' : '检查更新',
                    icon: Icons.refresh_rounded,
                    busy: _checking,
                    ghost: true,
                    onTap: _checking || _downloading ? null : _check,
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(2, 16, 2, 0),
              child: Text(
                'Android 会在安装前显示系统确认。更新是覆盖安装，任务、专注和本地记录会保留。',
                style: TextStyle(fontSize: 10.5, color: YC.ink3, height: 1.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
