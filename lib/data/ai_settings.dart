import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// 橘岁满「脑子」的配置。
///
/// 本机键名 `jusuiman.ai.v1`，存了 `mode` / `server`：
///
/// - proxy：走电脑上的 `node server/server.js`，Key 在 server/.env，不进手机
/// - direct：直连 OpenAI 兼容接口，Key 存在这台手机上（只建议自己调试用）
class AiSettings extends ChangeNotifier {
  static const _key = 'jusuiman.ai.v1';

  /// 常见 OpenAI 兼容服务的快捷预设；模型 ID 仍可手动填写。
  static const providers = <String, ({String base, String model, String note})>{
    '月之暗面 / Kimi': (
      base: 'https://api.moonshot.cn/v1',
      model: 'kimi-k2.6',
      note: 'Kimi 系列',
    ),
    'DeepSeek': (
      base: 'https://api.deepseek.com/v1',
      model: 'deepseek-chat',
      note: 'DeepSeek Chat',
    ),
    'OpenAI': (
      base: 'https://api.openai.com/v1',
      model: 'gpt-4o-mini',
      note: 'OpenAI 兼容接口',
    ),
    '阿里云百炼 / Qwen': (
      base: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
      model: 'qwen-plus',
      note: '通义千问',
    ),
    '硅基流动': (
      base: 'https://api.siliconflow.cn/v1',
      model: 'deepseek-ai/DeepSeek-V3',
      note: '模型 ID 按平台控制台填写',
    ),
    'OpenRouter': (
      base: 'https://openrouter.ai/api/v1',
      model: 'openai/gpt-4o-mini',
      note: '模型 ID 按平台目录填写',
    ),
  };

  /// 常用模型说明；服务商和模型均允许自定义。
  static const models = <String, String>{
    'kimi-k2.6': 'kimi-k2.6 · 快，日常聊天',
    'kimi-k3': 'kimi-k3 · 会思考，慢一点',
    'kimi-k3.1-pro': 'kimi-k3.1-pro · 最强，最慢',
    'kimi-k2.7-code': 'kimi-k2.7-code · 偏工具',
    'deepseek-chat': 'deepseek-chat · DeepSeek 通用对话',
    'deepseek-reasoner': 'deepseek-reasoner · DeepSeek 深度思考',
    'gpt-4o-mini': 'gpt-4o-mini · OpenAI 轻量模型',
    'gpt-4o': 'gpt-4o · OpenAI 多模态模型',
    'qwen-plus': 'qwen-plus · 通义千问',
    'qwen-max': 'qwen-max · 通义千问增强',
  };

  static final AiSettings I = AiSettings._();
  AiSettings._();

  /// 'proxy' 本机服务端 | 'direct' 直连上游
  String mode = 'proxy';

  /// 电脑上服务端的地址，比如 http://192.168.1.5:8787
  String server = '';

  /// 直连上游的接口地址，比如 https://api.moonshot.cn/v1
  String base = '';
  String key = '';
  String model = 'kimi-k2.6';
  String persona = '橘白猫 · 温和教练';
  String companionMode = '温和陪伴';

  static const personas = <String>['橘白猫 · 温和教练', '橘白猫 · 元气搭子', '橘白猫 · 安静倾听者'];
  static const companionModes = <String>['温和陪伴', '倾听优先', '轻推一把'];

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        mode = j['mode'] == 'direct' ? 'direct' : 'proxy';
        server = (j['server'] as String?) ?? '';
        base = (j['base'] as String?) ?? '';
        key = (j['key'] as String?) ?? '';
        final m = (j['model'] as String?) ?? 'kimi-k2.6';
        model = m.trim().isEmpty ? 'kimi-k2.6' : m;
        final savedPersona = j['persona'] as String?;
        persona = personas.contains(savedPersona)
            ? savedPersona!
            : personas.first;
        final savedCompanionMode = j['companionMode'] as String?;
        companionMode = companionModes.contains(savedCompanionMode)
            ? savedCompanionMode!
            : companionModes.first;
      } catch (_) {
        // 存坏了就当没配
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({
        'mode': mode,
        'server': server,
        'base': base,
        'key': key,
        'model': model,
        'persona': persona,
        'companionMode': companionMode,
      }),
    );
    notifyListeners();
  }

  /// 把地址收拾干净：补协议头、去结尾的斜杠
  static String cleanServer(String s) {
    var v = s.trim();
    if (v.isEmpty) return '';
    if (!v.startsWith('http://') && !v.startsWith('https://')) v = 'http://$v';
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  static String cleanBase(String s) {
    var v = s.trim();
    if (v.isEmpty) return '';
    if (!v.startsWith('http://') && !v.startsWith('https://')) v = 'https://$v';
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  Future<void> savePersona(String value) async {
    if (!personas.contains(value)) return;
    persona = value;
    await _persist();
  }

  Future<void> saveCompanionMode(String value) async {
    if (!companionModes.contains(value)) return;
    companionMode = value;
    await _persist();
  }

  Future<void> saveWith({
    required String mode,
    required String server,
    required String base,
    required String key,
    required String model,
  }) async {
    this.mode = mode == 'direct' ? 'direct' : 'proxy';
    this.server = cleanServer(server);
    this.base = cleanBase(base);
    this.key = key.trim();
    this.model = model.trim().isEmpty ? 'kimi-k2.6' : model.trim();
    await _persist();
  }

  /// 清掉 Key 和直连地址，改回走本机服务端（服务端地址留着）
  Future<void> clearKey() async {
    key = '';
    base = '';
    mode = 'proxy';
    await _persist();
  }

  bool get ready => mode == 'proxy'
      ? server.trim().isNotEmpty
      : (base.trim().isNotEmpty && key.trim().isNotEmpty);

  /// 我的页 / 设置页上那一行小字
  String get summary {
    if (!ready) return '未配置';
    if (mode == 'proxy') return '本机服务端';
    return '直连 · $model';
  }

  /// 用当前配置向 OpenAI 兼容接口发送一轮聊天。
  Future<({bool ok, String text})> chat(
    List<Map<String, String>> messages,
  ) async {
    if (!ready) {
      return (
        ok: false,
        text: mode == 'proxy'
            ? '先到「我的 → 橘岁满 → AI 模型」设置电脑服务端地址。'
            : '先配置接口地址和 API Key，再来和本猫聊天。',
      );
    }
    try {
      final root = mode == 'proxy' ? cleanServer(server) : cleanBase(base);
      final r = await http
          .post(
            Uri.parse(
              mode == 'proxy' ? '$root/api/chat' : '$root/chat/completions',
            ),
            headers: {
              'Content-Type': 'application/json',
              if (mode == 'direct') 'Authorization': 'Bearer ${key.trim()}',
            },
            body: jsonEncode({
              if (mode == 'direct') 'model': model,
              'messages': messages,
              'max_tokens': 800,
            }),
          )
          .timeout(const Duration(seconds: 60));
      final body = utf8.decode(r.bodyBytes);
      final reply = _readContent(r.statusCode, body);
      if (reply != null) return (ok: true, text: reply);
      return (ok: false, text: '模型没有正常回复（${r.statusCode}）：${_short(body)}');
    } on TimeoutException {
      return (ok: false, text: '等了 60 秒还没收到回复。检查一下网络或模型服务状态。');
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('Failed host lookup') ||
          msg.contains('Connection refused') ||
          msg.contains('XMLHttpRequest')) {
        return (
          ok: false,
          text: mode == 'proxy'
              ? '连不上本机服务端 $_host。确认电脑上的 node server.js 正在运行，手机和电脑网络可互通。'
              : '连不上 $_host。检查接口地址和网络。',
        );
      }
      return (ok: false, text: '请求失败：${_short(msg)}');
    }
  }

  String get _host {
    try {
      final u = Uri.parse(
        mode == 'proxy' ? cleanServer(server) : cleanBase(base),
      );
      return u.host.isEmpty
          ? (mode == 'proxy' ? cleanServer(server) : cleanBase(base))
          : u.host;
    } catch (_) {
      return '';
    }
  }

  /// 拿去问模型的那一句（和网页版的 testAI 一样）
  static const _ping = '只回两个字：在的';

  /// 真发一句话试试通不通。返回「能不能用 + 给人看的一句话」。
  Future<({bool ok, String text})> test() async {
    final sw = Stopwatch()..start();
    if (!ready) {
      return (ok: false, text: mode == 'proxy' ? '还没填服务端地址。' : '还没填接口地址和 Key。');
    }
    try {
      if (mode == 'proxy') {
        final root = cleanServer(server);
        final h = await http
            .get(Uri.parse('$root/api/health'))
            .timeout(const Duration(seconds: 8));
        Map<String, dynamic> hj = {};
        try {
          hj = jsonDecode(utf8.decode(h.bodyBytes)) as Map<String, dynamic>;
        } catch (_) {}
        if (h.statusCode != 200 || hj['ok'] != true) {
          return (ok: false, text: '服务端没应答对（${h.statusCode}），确认地址和端口。');
        }
        if (hj['hasKey'] != true) {
          return (ok: false, text: '服务端在，但没配 LLM_KEY：去 server/.env 里填上再重启。');
        }
        final r = await http
            .post(
              Uri.parse('$root/api/chat'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'messages': [
                  {'role': 'user', 'content': _ping},
                ],
                'max_tokens': 16,
              }),
            )
            .timeout(const Duration(seconds: 30));
        final say = _readSay(r.statusCode, utf8.decode(r.bodyBytes));
        if (say == null) {
          return (
            ok: false,
            text: '服务端连上了，但模型没回话：${_short(utf8.decode(r.bodyBytes))}',
          );
        }
        final sec = (sw.elapsedMilliseconds / 1000).toStringAsFixed(1);
        return (ok: true, text: '连上了 · $sec 秒 · 它说「$say」');
      } else {
        final b = cleanBase(base);
        final r = await http
            .post(
              Uri.parse('$b/chat/completions'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer ${key.trim()}',
              },
              body: jsonEncode({
                'model': model,
                'messages': [
                  {'role': 'user', 'content': _ping},
                ],
                'max_tokens': 24,
              }),
            )
            .timeout(const Duration(seconds: 30));
        if (r.statusCode == 401 || r.statusCode == 403) {
          return (ok: false, text: 'Key 不对（${r.statusCode}）。再核对一下，或者改走本机服务端。');
        }
        final say = _readSay(r.statusCode, utf8.decode(r.bodyBytes));
        if (say == null) {
          return (
            ok: false,
            text: '上游没回话（${r.statusCode}）：${_short(utf8.decode(r.bodyBytes))}',
          );
        }
        final sec = (sw.elapsedMilliseconds / 1000).toStringAsFixed(1);
        return (ok: true, text: '连上了 · $sec 秒 · 它说「$say」');
      }
    } on TimeoutException {
      return (
        ok: false,
        text: mode == 'proxy'
            ? '超时了：服务端在吗？手机和电脑在同一个 Wi-Fi 吗？'
            : '超时了：上游 30 秒没回。',
      );
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('Failed host lookup') ||
          msg.contains('Connection refused') ||
          msg.contains('XMLHttpRequest')) {
        return (
          ok: false,
          text: mode == 'proxy'
              ? '连不上 $_host：服务端开着吗？手机和电脑在同一个 Wi-Fi 吗？'
              : '连不上 $_host：检查地址和网络。',
        );
      }
      return (ok: false, text: '连不上：${_short(msg)}');
    }
  }

  /// 读取完整回复（聊天用）：只去掉首尾空白，不做任何截断
  static String? _readContent(int status, String body) {
    if (status != 200) return null;
    try {
      final j = jsonDecode(body) as Map<String, dynamic>;
      final choices = j['choices'] as List?;
      if (choices == null || choices.isEmpty) return null;
      final msg = (choices.first as Map)['message'] as Map?;
      final content = msg?['content']?.toString().trim() ?? '';
      if (content.isEmpty) return null;
      return content;
    } catch (_) {
      return null;
    }
  }

  /// 从 OpenAI 风格的回复里抠出那句回答；不是 200 或没内容就返回 null
  static String? _readSay(int status, String body) {
    final content = _readContent(status, body);
    if (content == null) return null;
    final flat = content.replaceAll('\n', ' ');
    return flat.substring(0, flat.length > 24 ? 24 : flat.length);
  }

  /// 错误里如果带了上游的 error.message，优先拿它
  static String _short(String body) {
    try {
      final j = jsonDecode(body);
      final m = (j is Map
          ? (j['error'] is Map ? j['error']['message'] : j['message'])
          : null);
      if (m != null && m.toString().trim().isNotEmpty) {
        return _cut(m.toString().trim());
      }
    } catch (_) {}
    return _cut(body.trim());
  }

  static String _cut(String s) => s.length > 80 ? '${s.substring(0, 80)}…' : s;
}
