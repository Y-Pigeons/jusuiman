import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ai_settings.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

Future<void> openPersonaSettings(BuildContext context) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const _PreferencePage.persona()),
    );

Future<void> openCompanionModeSettings(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const _PreferencePage.mode()));

class _PreferencePage extends StatefulWidget {
  const _PreferencePage.persona()
    : isPersona = true,
      super(key: const ValueKey('persona-settings'));

  const _PreferencePage.mode()
    : isPersona = false,
      super(key: const ValueKey('companion-mode-settings'));

  final bool isPersona;

  @override
  State<_PreferencePage> createState() => _PreferencePageState();
}

class _PreferencePageState extends State<_PreferencePage> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    await AiSettings.I.load();
    if (mounted) setState(() => _ready = true);
  }

  String get selected =>
      widget.isPersona ? AiSettings.I.persona : AiSettings.I.companionMode;

  List<String> get options =>
      widget.isPersona ? AiSettings.personas : AiSettings.companionModes;

  String get title => widget.isPersona ? '角色与语气' : '陪伴模式';

  String get description =>
      widget.isPersona ? '决定橘岁满以什么角色和说话口吻陪你。' : '决定聊天时更偏向倾听、温和陪伴，还是帮你迈出下一步。';

  String getOptionDescription(String option) {
    if (widget.isPersona) {
      return switch (option) {
        '橘白猫 · 元气搭子' => '轻快有活力，适合一起启动小计划。',
        '橘白猫 · 安静倾听者' => '少一点建议，多一点耐心倾听。',
        _ => '温和可靠，给建议但不催促。',
      };
    }
    return switch (option) {
      '倾听优先' => '先理解你的感受，除非你开口，否则不急着给方案。',
      '轻推一把' => '卡住时帮你找到一个很小、现在就能做的动作。',
      _ => '聊天和建议保持温和，不施压也不说教。',
    };
  }

  Future<void> _select(String option) async {
    HapticFeedback.selectionClick();
    if (widget.isPersona) {
      await AiSettings.I.savePersona(option);
    } else {
      await AiSettings.I.saveCompanionMode(option);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AiSettings.I,
      builder: (context, _) => Scaffold(
        backgroundColor: YC.cream,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
            children: [
              SubHeader(kicker: '我的 › 橘岁满', title: title),
              const SizedBox(height: 8),
              Text(
                description,
                style: TextStyle(fontSize: 12, color: YC.ink3, height: 1.6),
              ),
              const SizedBox(height: 16),
              if (!_ready)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(color: YC.sageDeep),
                  ),
                )
              else
                for (final option in options) ...[
                  _PreferenceOption(
                    title: option,
                    description: getOptionDescription(option),
                    selected: selected == option,
                    icon: widget.isPersona
                        ? Icons.face_retouching_natural_outlined
                        : Icons.headphones_outlined,
                    onTap: () => _select(option),
                  ),
                  const SizedBox(height: 9),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PreferenceOption extends StatelessWidget {
  const _PreferenceOption({
    required this.title,
    required this.description,
    required this.selected,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String description;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(YC.rMd),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: selected ? YC.sageTint : YC.card,
            borderRadius: BorderRadius.circular(YC.rMd),
            border: Border.all(color: selected ? YC.sageDeep : YC.line),
          ),
          child: Row(
            children: [
              Icon(icon, size: 21, color: selected ? YC.sageDeep : YC.ink3),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: YC.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 11,
                        color: YC.ink3,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_circle_rounded, size: 19, color: YC.sageDeep),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
