import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../app_info.dart';

/// WorkBuddy 托管后把清单 URL 作为 dart-define 注入：
/// --dart-define=JUSUIMAN_UPDATE_MANIFEST_URL=https://.../download/version.json?sharecode=...
/// 默认值兜底：即使构建时没带 dart-define，也指向线上清单，不会出现「还没配置」。
const _manifestUrl = String.fromEnvironment(
  'JUSUIMAN_UPDATE_MANIFEST_URL',
  defaultValue:
      'https://wbapp-65302wnp36sclejfniaetn.apps.workbuddy.host/download/flutter/version.json?sharecode=7KGWZ2PCFG',
);

const _methodChannel = MethodChannel('com.jusuiman.app/app_updater');
const _progressChannel = EventChannel('com.jusuiman.app/app_updater_progress');

class UpdateManifest {
  const UpdateManifest({
    required this.versionName,
    required this.versionCode,
    required this.url,
    this.notes = '',
    this.size = 0,
  });

  final String versionName;
  final int versionCode;
  final String url;
  final String notes;
  final int size;

  factory UpdateManifest.fromJson(Map<String, dynamic> json) => UpdateManifest(
    versionName: (json['versionName'] ?? '').toString(),
    versionCode: (json['versionCode'] as num?)?.toInt() ?? 0,
    url: (json['url'] ?? '').toString(),
    notes: (json['notes'] ?? '').toString(),
    size: (json['size'] as num?)?.toInt() ?? 0,
  );
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.currentVersionName,
    required this.currentVersionCode,
    required this.latest,
    required this.hasUpdate,
  });

  final String currentVersionName;
  final int currentVersionCode;
  final UpdateManifest latest;
  final bool hasUpdate;
}

class UpdateProgress {
  const UpdateProgress({
    required this.percent,
    required this.bytes,
    required this.total,
  });

  final int percent;
  final int bytes;
  final int total;

  factory UpdateProgress.fromMap(Map<Object?, Object?> map) => UpdateProgress(
    percent: (map['percent'] as num?)?.toInt() ?? 0,
    bytes: (map['bytes'] as num?)?.toInt() ?? 0,
    total: (map['total'] as num?)?.toInt() ?? 0,
  );
}

abstract final class UpdateService {
  static bool get configured => _manifestUrl.trim().startsWith('https://');

  static Future<UpdateCheckResult> check() async {
    if (!configured) {
      throw const UpdateException(
        '橘岁满的公网更新地址还没配置。托管站发布后，把清单地址写入 JUSUIMAN_UPDATE_MANIFEST_URL。',
      );
    }

    final current = await _methodChannel.invokeMapMethod<String, dynamic>(
      'getInfo',
    );
    final currentVersion = current?['versionName']?.toString() ?? kAppVersion;
    final currentCode = (current?['versionCode'] as num?)?.toInt() ?? kAppBuild;
    final uri = Uri.parse(_manifestUrl);
    final query = Map<String, String>.from(uri.queryParameters)
      ..['t'] = DateTime.now().millisecondsSinceEpoch.toString();
    final response = await http
        .get(
          uri.replace(queryParameters: query),
          headers: const {
            'Accept': 'application/json',
            'Cache-Control': 'no-cache',
          },
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw UpdateException('更新源返回 HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) throw const UpdateException('更新清单格式不正确');
    final manifest = UpdateManifest.fromJson(
      Map<String, dynamic>.from(decoded),
    );
    if (manifest.versionName.isEmpty ||
        manifest.versionCode <= 0 ||
        manifest.url.isEmpty) {
      throw const UpdateException('更新清单缺少版本号、版本代码或 APK 地址');
    }
    return UpdateCheckResult(
      currentVersionName: currentVersion,
      currentVersionCode: currentCode,
      latest: manifest,
      hasUpdate: manifest.versionCode > currentCode,
    );
  }

  static Future<bool> canInstall() async =>
      await _methodChannel.invokeMethod<bool>('canInstall') ?? false;

  static Future<void> openInstallSettings() =>
      _methodChannel.invokeMethod<void>('openInstallSettings');

  static Future<void> downloadAndInstall(
    UpdateManifest manifest, {
    required void Function(UpdateProgress progress) onProgress,
  }) async {
    final events = _progressChannel.receiveBroadcastStream().listen((event) {
      if (event is Map) {
        onProgress(UpdateProgress.fromMap(Map<Object?, Object?>.from(event)));
      }
    });
    try {
      await _methodChannel.invokeMethod<void>('downloadAndInstall', {
        'url': manifest.url,
        'version': manifest.versionName,
        'size': manifest.size,
      });
    } on PlatformException catch (error) {
      throw UpdateException(error.message ?? '更新安装失败');
    } finally {
      await events.cancel();
    }
  }
}

class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}
