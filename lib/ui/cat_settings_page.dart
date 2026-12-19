import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ai_settings.dart';
import '../theme/tokens.dart';
import 'cat.dart';
import 'cat_card_page.dart';
import 'widgets.dart';

Future<void> openCatSettings(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const CatSettingsPage()));
}

class CatSettingsPage extends StatefulWidget {
  const CatSettingsPage({super.key});

  @override
  State<CatSettingsPage> createState() => _CatSettingsPageState();
}

class _CatSettingsPageState extends State<CatSettingsPage> {
  final _server = TextEditingController();
  final _base = TextEditingController();
  final _key = TextEditingController();

  String _mode = 'proxy';
  String _model = 'kimi-k2.6';
  bool _showKey = false;
  bool _testing = false;
  bool? _statusOk;
  String _status = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _server.dispose();
    _base.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ai = AiSettings.I;
    await ai.load();
    if (!mounted) return;
    setState(() {
      _mode = ai.mode;
      _server.text = ai.server;
      _base.text = ai.base;
      _key.text = ai.key;
      _model = ai.model;
      _status = _savedLine();
    });
  }

  String _savedLine() {
    final ai = AiSettings.I;
    if (!ai.ready) {
      return '还没配。地址留空的地方按提示填上；填好点「保存并试一下」，本猫会真的发一句话过去。';
    }
    if (ai.mode == 'proxy') {
      return '走本机服务端代理 · ${ai.server} · Key 在服务端，手机里没有。';
    }
    return '直连 ${ai.base} · Key 只存在这台手机上。';
  }

  void _pickMode(String m) {
    if (_mode == m) return;
    HapticFeedback.selectionClick();
    setState(() {
      _mode = m;
      _statusOk = null;
      _status = m == 'proxy'
          ? '走电脑上的 server.js，Key 放在 server/.env，不进手机。填好点「保存并试一下」。'
          : '直连 OpenAI 兼容接口。Key 会存在这台手机上，只建议自己调试时用。';
    });
  }

  Future<void> _pickModel() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _ModelSheet(current: _model),
    );
    if (picked != null && mounted) {
      HapticFeedback.selectionClick();
      setState(() => _model = picked);
    }
  }

  Future<void> _pickProvider() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProviderSheet(currentBase: _base.text.trim()),
    );
    final preset = AiSettings.providers[picked];
    if (picked != null && preset != null && mounted) {
      HapticFeedback.selectionClick();
      setState(() {
        _base.text = preset.base;
        _model = preset.model;
        _statusOk = null;
        _status = '已选 $picked · 填入对应平台的 API Key 后即可测试。';
      });
    }
  }

  Future<void> _saveAndTest() async {
    final ai = AiSettings.I;
    final s = _server.text.trim();
    final b = _base.text.trim();
    final k = _key.text.trim();
    if (_mode == 'proxy' && s.isEmpty) {
      showToast(context, '先填电脑上服务端的地址，比如 http://192.168.1.5:8787。');
      return;
    }
    if (_mode == 'direct') {
      if (b.isEmpty) {
        showToast(context, '先填接口地址，比如 https://api.moonshot.cn/v1。');
        return;
      }
      if (k.isEmpty) {
        showToast(context, '填了接口地址就要填 Key；想走本机服务端，把上面的切换点回去。');
        return;
      }
    }
    await ai.saveWith(mode: _mode, server: s, base: b, key: k, model: _model);
    if (!mounted) return;
    setState(() {
      _server.text = ai.server;
      _base.text = ai.base;
      _key.text = ai.key;
      _testing = true;
      _statusOk = null;
      _status = '正在连 ${_mode == 'proxy' ? '本机服务端' : _model} …';
    });
    final r = await ai.test();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _statusOk = r.ok;
      _status = r.text;
    });
    if (r.ok) HapticFeedback.mediumImpact();
  }

  Future<void> _clearKey() async {
    final ai = AiSettings.I;
    await ai.clearKey();
    if (!mounted) return;
    setState(() {
      _mode = ai.mode;
      _base.text = ai.base;
      _key.text = ai.key;
      _statusOk = null;
      _status = '清掉了。改成走本机服务端代理。';
    });
    showToast(context, '清掉了。改成走本机服务端代理。');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YC.cream,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            const SubHeader(kicker: '我的 › 橘岁满', title: '橘岁满'),
            const SizedBox(height: 18),
            YCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(21),
                          border: Border.all(color: YC.catBorder, width: 2),
                          boxShadow: YC.shadowSoft,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(19),
                          child: Image.asset(
                            catFace,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '橘岁满',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(width: 7),
                                Pill(
                                  '橘白猫 · 温和教练',
                                  color: YC.sageDeep,
                                  background: YC.sageSoft,
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            Text(
                              '陪你过日子的一只橘白猫。不是监工。',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: YC.ink2,
                                height: 1.6,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '口头禅：「本猫陪你。先做最小的那一步。」',
                              style: TextStyle(
                                fontSize: 11,
                                color: YC.ink3,
                                height: 1.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const DashedDivider(),
                  const SizedBox(height: 12),
                  const _TraitRow('性格', '俏皮、治愈、爱吐槽，关键时刻很靠谱'),
                  const _TraitRow('擅长', '规划生活、陪跑启动、发现小确幸'),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: YButton(
                      text: '看角色卡',
                      ghost: true,
                      icon: Icons.badge_outlined,
                      onTap: () => openCatCard(context),
                    ),
                  ),
                ],
              ),
            ),
            const SectionTitle('AI 模型'),
            YCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ModeSeg(mode: _mode, onPick: _pickMode),
                  const SizedBox(height: 9),
                  Text(
                    _mode == 'proxy'
                        ? '走电脑上的 server.js，Key 放在 server/.env，不进手机。'
                        : '直连 OpenAI 兼容接口，Key 只存在这台手机上。',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: YC.ink3,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_mode == 'proxy')
                    _Field(
                      label: '服务端地址',
                      hint: 'http://192.168.1.5:8787',
                      controller: _server,
                      keyboard: TextInputType.url,
                    )
                  else ...[
                    _ProviderField(
                      provider: _providerName,
                      onTap: _pickProvider,
                    ),
                    const SizedBox(height: 12),
                    _Field(
                      label: '接口地址',
                      hint: 'OpenAI 兼容接口地址，例如 https://api.deepseek.com/v1',
                      controller: _base,
                      keyboard: TextInputType.url,
                    ),
                    const SizedBox(height: 12),
                    _KeyField(
                      controller: _key,
                      show: _showKey,
                      onToggle: () => setState(() => _showKey = !_showKey),
                    ),
                    const SizedBox(height: 12),
                    _ModelField(model: _model, onTap: _pickModel),
                  ],
                  const SizedBox(height: 14),
                  _StatusBox(status: _status, ok: _statusOk),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: YButton(
                          text: '清掉 Key',
                          ghost: true,
                          onTap: _testing ? null : _clearKey,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        flex: 2,
                        child: YButton(
                          text: '保存并试一下',
                          busy: _testing,
                          onTap: _saveAndTest,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(2, 16, 2, 0),
              child: Text(
                '原生版的聊天还在路上，这里先把配置存好，对话接上就直接用。\n'
                '本机服务端：电脑上 node server/server.js，手机和电脑连同一个 Wi-Fi，'
                '地址换成电脑的局域网 IP（ipconfig 里那个 192.168.x.x）。\n'
                '服务端地址也能填完整网址（https://…），那样就不用局域网。',
                style: TextStyle(fontSize: 10.5, color: YC.ink3, height: 1.85),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _providerName {
    for (final entry in AiSettings.providers.entries) {
      if (_base.text.trim().replaceAll(RegExp(r'/+$'), '') ==
          entry.value.base) {
        return entry.key;
      }
    }
    return _base.text.trim().isEmpty ? '选择服务商' : '自定义接口';
  }
}

/* ---------------- 零件 ---------------- */

class _TraitRow extends StatelessWidget {
  const _TraitRow(this.k, this.v);

  final String k;
  final String v;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 34,
            child: Text(
              k,
              style: TextStyle(
                fontSize: 10.5,
                color: YC.ink3,
                letterSpacing: 1,
              ),
            ),
          ),
          Expanded(
            child: Text(
              v,
              style: TextStyle(fontSize: 12, color: YC.ink2, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeSeg extends StatelessWidget {
  const _ModeSeg({required this.mode, required this.onPick});

  final String mode;
  final void Function(String) onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: YC.oat,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(children: [_tab('proxy', '本机服务端'), _tab('direct', '直连上游')]),
    );
  }

  Widget _tab(String value, String label) {
    final on = mode == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => onPick(value),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: on ? YC.card : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: YC.tinyShadow,
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: on ? YC.sageDeep : YC.ink2,
                fontWeight: on ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.hint,
    required this.controller,
    this.keyboard = TextInputType.text,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final TextInputType keyboard;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: BoxDecoration(
        color: YC.cream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: YC.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              letterSpacing: 1.2,
              color: YC.ink3,
            ),
          ),
          const SizedBox(height: 2),
          TextField(
            controller: controller,
            keyboardType: keyboard,
            autocorrect: false,
            enableSuggestions: false,
            style: TextStyle(fontSize: 13.5, color: YC.ink),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: hint,
              hintStyle: TextStyle(
                fontSize: 13.5,
                color: YC.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyField extends StatelessWidget {
  const _KeyField({
    required this.controller,
    required this.show,
    required this.onToggle,
  });

  final TextEditingController controller;
  final bool show;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
      decoration: BoxDecoration(
        color: YC.cream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: YC.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'API KEY（直连时才需要）',
            style: TextStyle(fontSize: 9.5, letterSpacing: 1.2, color: YC.ink3),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: !show,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: TextStyle(fontSize: 13.5, color: YC.ink),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'sk-…',
                    hintStyle: TextStyle(
                      fontSize: 13.5,
                      color: YC.muted,
                    ),
                  ),
                ),
              ),
              GestureDetector(
                onTap: onToggle,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Text(
                    show ? '藏起' : '显示',
                    style: TextStyle(fontSize: 11.5, color: YC.sageDeep),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModelField extends StatelessWidget {
  const _ModelField({required this.model, required this.onTap});

  final String model;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
        decoration: BoxDecoration(
          color: YC.cream,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: YC.line),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '模型',
                    style: TextStyle(
                      fontSize: 9.5,
                      letterSpacing: 1.2,
                      color: YC.ink3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AiSettings.models[model] ?? model,
                    style: TextStyle(fontSize: 13, color: YC.ink),
                  ),
                ],
              ),
            ),
            Icon(Icons.expand_more_rounded, size: 20, color: YC.ink3),
          ],
        ),
      ),
    );
  }
}

class _ProviderField extends StatelessWidget {
  const _ProviderField({required this.provider, required this.onTap});

  final String provider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      decoration: BoxDecoration(
        color: YC.cream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: YC.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '服务商预设',
                  style: TextStyle(
                    fontSize: 9.5,
                    letterSpacing: 1.2,
                    color: YC.ink3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  provider,
                  style: TextStyle(fontSize: 13, color: YC.ink),
                ),
              ],
            ),
          ),
          Icon(Icons.expand_more_rounded, size: 20, color: YC.ink3),
        ],
      ),
    ),
  );
}

class _ProviderSheet extends StatelessWidget {
  const _ProviderSheet({required this.currentBase});
  final String currentBase;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .75,
    ),
    decoration: BoxDecoration(
      color: YC.cream2,
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    padding: EdgeInsets.fromLTRB(
      20,
      10,
      20,
      20 + MediaQuery.paddingOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: YC.handle,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          '选择服务商',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          '这里只填入接口和默认模型；也可以直接编辑接口地址、模型 ID。',
          style: TextStyle(fontSize: 11, color: YC.ink3, height: 1.6),
        ),
        const SizedBox(height: 10),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final entry in AiSettings.providers.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.key, style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    '${entry.value.model} · ${entry.value.note}',
                    style: const TextStyle(fontSize: 10.5),
                  ),
                  trailing:
                      currentBase.replaceAll(RegExp(r'/+$'), '') ==
                          entry.value.base
                      ? Icon(Icons.check_rounded, color: YC.sageDeep)
                      : null,
                  onTap: () => Navigator.of(context).pop(entry.key),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _StatusBox extends StatelessWidget {
  const _StatusBox({required this.status, required this.ok});

  final String status;
  final bool? ok;

  @override
  Widget build(BuildContext context) {
    final bg = ok == true
        ? YC.sageSoft
        : (ok == false ? YC.apricotSoft : YC.oat);
    final fg = ok == true
        ? YC.sageDeep
        : (ok == false ? YC.warn : YC.ink2);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        status,
        style: TextStyle(fontSize: 11.5, color: fg, height: 1.6),
      ),
    );
  }
}

class _ModelSheet extends StatelessWidget {
  const _ModelSheet({required this.current});

  final String current;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: YC.cream2,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: YC.handle,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            '用哪个模型',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            '直连时随请求一起发过去；走本机服务端时以 server/.env 里的为准。',
            style: TextStyle(fontSize: 11, color: YC.ink3, height: 1.6),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final e in AiSettings.models.entries)
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(e.key),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: YC.line)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              e.value,
                              style: TextStyle(
                                fontSize: 13,
                                color: e.key == current ? YC.sageDeep : YC.ink,
                                fontWeight: e.key == current
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          if (e.key == current)
                            Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: YC.sageDeep,
                            ),
                        ],
                      ),
                    ),
                  ),
                GestureDetector(
                  onTap: () async {
                    final controller = TextEditingController(text: current);
                    final value = await showDialog<String>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('自定义模型 ID'),
                        content: TextField(
                          controller: controller,
                          autofocus: true,
                          decoration: const InputDecoration(
                            hintText: '例如 deepseek-chat',
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('取消'),
                          ),
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(context, controller.text.trim()),
                            child: const Text('确定'),
                          ),
                        ],
                      ),
                    );
                    controller.dispose();
                    if (value != null && value.isNotEmpty && context.mounted) {
                      Navigator.of(context).pop(value);
                    }
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '输入自定义模型 ID',
                            style: TextStyle(fontSize: 13, color: YC.sageDeep),
                          ),
                        ),
                        Icon(Icons.edit_rounded, size: 17, color: YC.sageDeep),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
