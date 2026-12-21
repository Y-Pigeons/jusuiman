import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ai_settings.dart';
import '../data/extras.dart';
import '../data/ledger.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/steps.dart';
import '../util/time.dart';
import 'cat.dart';
import 'cat_settings_page.dart';
import 'data_page.dart';
import 'widgets.dart';

class AiPage extends StatefulWidget {
  const AiPage({super.key, required this.store, required this.onFocus});

  final Store store;
  final void Function(Task? task) onFocus;

  @override
  State<AiPage> createState() => _AiPageState();
}

class _AiPageState extends State<AiPage> {
  static const _historyKey = 'jusuiman.chat.v1';
  static const _pendingKey = 'jusuiman.ai.pending.v1';
  static const _zipCountKey = 'jusuiman.chat.zip.v1';
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _messages = [];

  bool _sending = false;
  bool _showStickers = false;
  int _zipCount = 0;
  bool _compressing = false;
  String? _lastTaskId;
  String? _lastGoalId;
  Task? _pendingDelete;
  Task? _pendingFinish;
  AiMemory? _pendingMemoryDelete;
  LedgerTx? _pendingLedgerVoid;
  _PendingLedger? _pendingLedger;
  String? _pendingCategoryType;
  String? _finishStage;
  int _finishMinutes = 0;
  bool _finishDistracted = false;

  Store get _store => widget.store;

  @override
  void initState() {
    super.initState();
    AiSettings.I.load();
    _loadHistory();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    final pendingRaw = prefs.getString(_pendingKey);
    final savedZip = prefs.getInt(_zipCountKey) ?? 0;
    _PendingLedger? pending;
    if (pendingRaw != null) {
      try {
        pending = _PendingLedger.fromJson(jsonDecode(pendingRaw));
      } catch (_) {
        pending = null;
      }
    }
    var rows = const <Map<String, dynamic>>[];
    if (raw != null) {
      try {
        rows = (jsonDecode(raw) as List)
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .where(
              (row) =>
                  (row['role'] == 'user' || row['role'] == 'assistant') &&
                  row['content'] is String,
            )
            .toList();
      } catch (_) {
        // 不认识的旧记录不影响聊天。
        rows = const [];
      }
    }
    if (!mounted) return;
    setState(() {
      _pendingLedger = pending;
      _zipCount = savedZip < 0 ? 0 : savedZip;
      _messages
        ..clear()
        ..addAll(rows.length > 80 ? rows.sublist(rows.length - 80) : rows);
      for (final row in _messages.reversed) {
        final id = row['taskId']?.toString();
        if (id != null && _store.byId(id) != null) {
          _lastTaskId = id;
          break;
        }
      }
    });
    if (_messages.isNotEmpty) _scrollToBottom();
  }

  void _updatePendingLedger(_PendingLedger? p) {
    _pendingLedger = p;
    _persistPendingLedger();
    if (mounted) setState(() {});
  }

  Future<void> _persistPendingLedger() async {
    final prefs = await SharedPreferences.getInstance();
    final p = _pendingLedger;
    if (p == null) {
      await prefs.remove(_pendingKey);
    } else {
      await prefs.setString(_pendingKey, jsonEncode(p.toJson()));
    }
  }

  List<String> get _quickReplies {
    final p = _pendingLedger;
    if (p == null) return const [];
    if (p.stage == 'clarify') return const ['记成收入', '调成余额', '不记了'];
    if (p.stage == 'income_account' || p.stage == 'balance_account') {
      return [for (final a in _store.ledger.activeAccounts) a.name, '不记了'];
    }
    return const [];
  }

  Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final rows = _messages.length > 80
        ? _messages.sublist(_messages.length - 80)
        : _messages;
    await prefs.setString(_historyKey, jsonEncode(rows));
  }

  void _append(
    String role,
    String content, {
    String? taskId,
    String? kind,
    String? sticker,
  }) {
    setState(() {
      _messages.add({
        'role': role,
        'content': content,
        'at': DateTime.now().toIso8601String(),
        if (taskId != null) 'taskId': taskId,
        if (kind != null) 'kind': kind,
        if (sticker != null) 'sticker': sticker,
      });
      if (_messages.length > 80) {
        _messages.removeRange(0, _messages.length - 80);
      }
    });
    _saveHistory();
    _scrollToBottom();
    if (kind != 'sticker') _noteForCompression(role);
  }

  Future<void> _persistZipCount() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_zipCountKey, _zipCount);
  }

  void _noteForCompression(String role) {
    if (role != 'user' && role != 'assistant') return;
    _zipCount++;
    _persistZipCount();
    if (_zipCount >= 10 &&
        role == 'assistant' &&
        AiSettings.I.ready &&
        !_compressing) {
      _maybeCompressMemories();
    }
  }

  /// 聊天新增 10 条后，后台请模型压成一句摘要存进记忆库；NONE 就不记。
  Future<void> _maybeCompressMemories() async {
    if (_compressing || !AiSettings.I.ready || _zipCount < 10) return;
    _compressing = true;
    try {
      final plain = _messages
          .where(
            (m) =>
                (m['role'] == 'user' || m['role'] == 'assistant') &&
                m['kind'] != 'sticker' &&
                (m['content'] as String? ?? '').trim().isNotEmpty,
          )
          .toList();
      final rows = plain.length > _zipCount
          ? plain.sublist(plain.length - _zipCount)
          : plain;
      if (rows.isEmpty) {
        _zipCount = 0;
        await _persistZipCount();
        return;
      }
      final segment = rows
          .map((m) => '${m['role'] == 'user' ? '用户' : '橘岁满'}：${m['content']}')
          .join('\n');
      final result = await AiSettings.I.chat([
        {
          'role': 'system',
          'content':
              '你是摘要器。把这段对话压缩成一句不超过 45 字、对以后有用的结论（用户的偏好、状态规律、卡住的地方、有效的办法）。只输出这句话，不要引号、不要解释。如果没有任何值得长期记住的信息，只输出 NONE。',
        },
        {'role': 'user', 'content': segment},
      ]);
      if (!mounted) return;
      if (!result.ok) return;
      var txt = result.text
          .trim()
          .replaceAll(RegExp(r'''^["'「『]+|["'」』]+$'''), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (txt.length > 45) txt = txt.substring(0, 45);
      if (txt.isNotEmpty &&
          txt.toUpperCase() != 'NONE' &&
          txt.length > 5 &&
          !_store.memories.any((m) => m.content.trim() == txt)) {
        _store.addMemory(
          txt,
          category: 'sum',
          source: 'auto',
          pinned: false,
          auto: true,
        );
        showToast(context, '本猫把刚才聊的压成一条记忆了。');
      }
      _zipCount = (_zipCount - rows.length).clamp(0, 9999).toInt();
      await _persistZipCount();
    } catch (_) {
      // 压缩失败不打扰聊天，下次多聊几句再试。
    } finally {
      _compressing = false;
    }
  }

  void _sendSticker(String name) {
    HapticFeedback.selectionClick();
    if (_showStickers) setState(() => _showStickers = false);
    _append(
      'assistant',
      '[表情] ${stickerLabel(name)}',
      kind: 'sticker',
      sticker: name,
    );
  }

  void _toggleStickers() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _showStickers = !_showStickers);
    if (_showStickers) _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send([String? suggestion]) async {
    final text = (suggestion ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    _input.clear();
    HapticFeedback.selectionClick();
    if (_showStickers) setState(() => _showStickers = false);
    _append('user', text);

    final local = await _handleLocal(text);
    if (local != null) {
      _append('assistant', local.text, taskId: local.taskId);
      return;
    }
    await _askModel(text);
  }

  Future<void> _askModel(String latest) async {
    if (!AiSettings.I.ready) {
      _append(
        'assistant',
        '本猫还没接上模型呢。先到「我的 → 橘岁满 → AI 模型」配置接口；'
            '任务、日记、碎碎念这些本地操作现在已经可以直接用。',
      );
      return;
    }

    setState(() => _sending = true);
    try {
      final history = _messages
          .where(
            (m) =>
                (m['role'] == 'user' || m['role'] == 'assistant') &&
                m['kind'] != 'sticker' &&
                (m['content'] as String? ?? '').isNotEmpty,
          )
          .toList();
      final recentHistory = history.length > 20
          ? history.sublist(history.length - 20)
          : history;
      final context = _assistantContext(latest);
      final turns = <Map<String, String>>[
        {'role': 'system', 'content': context},
        for (final row in recentHistory)
          {'role': row['role'] as String, 'content': row['content'] as String},
      ];
      // A local operation has already been handled; this only reaches the model
      // for ordinary conversation and never lets model text mutate app data.
      if (history.isEmpty || history.last['content'] != latest) {
        turns.add({'role': 'user', 'content': latest});
      }
      final result = await AiSettings.I.chat(turns);
      if (!mounted) return;
      if (result.ok) {
        _append('assistant', result.text);
      } else {
        _append('assistant', '本猫这次没连上：${result.text}');
      }
    } catch (e) {
      if (mounted) _append('assistant', '刚才卡了一下：$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _assistantContext([String latest = '']) {
    final now = DateTime.now();
    final tasks = _store.tasks
        .where((task) => task.isOpen && !task.isRepeatDef)
        .take(30)
        .map((task) {
          final date = task.date.isEmpty ? '未定日期' : task.date;
          final time = task.time.isEmpty ? '未定时间' : task.time;
          return '- ${task.title}（$date $time，${task.tag}）';
        })
        .join('\n');
    final todayFocus = _store
        .sessionsOn(_store.today)
        .where((s) => _focusMinutes(s) > 0)
        .toList();
    final focusBlock = todayFocus.isEmpty
        ? ''
        : '\n今日专注（仅供回答参考）：\n'
              '${todayFocus.map(_focusSessionContextLine).join('\n')}\n';
    final ledger = _store.ledger;
    final ledgerToday = ledger.todayKey;
    final monthStats = ledger.monthStats(ledgerToday.substring(0, 7));
    final ov = ledger.overviewForToday();
    final ledgerAccounts = ledger.activeAccounts
        .map((a) => '${a.name} ${formatMinor(ledger.accountBalance(a))}')
        .join('、');
    final ledgerLines = StringBuffer()
      ..write(
        '本月支出 ${formatMinor(monthStats.expenseMinor)}，本月收入 ${formatMinor(monthStats.incomeMinor)}'
        '${monthStats.refundMinor > 0 ? '，退款 ${formatMinor(monthStats.refundMinor)}' : ''}，'
        '共 ${monthStats.expenseCount} 笔支出。\n',
      );
    if (ov != null) {
      ledgerLines.write(
        '当前预算周期「${ov.period.name}」（${ov.period.startDate} ~ ${ov.period.endDate}）：'
        '本期还剩 ${formatMinor(ov.periodRemainingMinor)}，今天额度 ${formatMinor(ov.day.plannedMinor)}、'
        '已花 ${formatMinor(ov.day.actualExpenseMinor)}、还能花 ${formatMinor(ov.day.remainingMinor)}。\n',
      );
    } else {
      ledgerLines.write('当前没有进行中的预算周期。\n');
    }
    if (ledgerAccounts.isNotEmpty) ledgerLines.write('账户余额：$ledgerAccounts。\n');
    final recentTx = ledger.txs.where((t) => t.isActive).toList()
      ..sort((a, b) {
        final c = b.date.compareTo(a.date);
        return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
      });
    if (recentTx.isNotEmpty) {
      final rows = recentTx
          .take(4)
          .map(
            (t) =>
                '${_shortDate(t.date)} ${t.typeLabel} ${t.description} ${_txAmountLabel(ledger, t)}',
          )
          .join('；');
      ledgerLines.write('最近流水：$rows。\n');
    }
    final mems = _relevantMemories(latest);
    final memoryBlock = mems.isEmpty
        ? ''
        : '\n橘岁满的记忆库（和这次聊天可能相关，自然参考即可；不要逐条复述，也不要主动翻旧账）：\n'
              '${mems.map((m) => '- 【${m.categoryLabel}】${m.content}').join('\n')}\n';
    final companionGuidance = switch (AiSettings.I.companionMode) {
      '倾听优先' => '先理解和回应用户的感受；除非用户主动要建议，否则不要急着给方案。',
      '轻推一把' => '用户犹豫或卡住时，优先给一个很小、具体、现在能做的下一步，不施压。',
      _ => '以温和陪伴为主；需要建议时给少量、可执行的选项，不催促。',
    };
    return '''
你是「橘岁满」，用户的生活管理伙伴。当前角色与语气：${AiSettings.I.persona}。
当前陪伴模式：${AiSettings.I.companionMode}。$companionGuidance
中文回复，简短自然，不说教、不责备；可以用“本猫”“喵～”，但不要每句话都卖萌。
当前日期是 ${cnDate(now)}（${dayKey(now)}）。
待办任务（仅供回答参考）：
${tasks.isEmpty ? '目前没有未完成任务。' : tasks}
$focusBlock
账本概况（仅供回答参考）：
$ledgerLines$memoryBlock
重要：任务、日程、专注、目标、习惯、日记、碎碎念、记账（含分类）和长期记忆由 App 本地指令先行处理；只有本地没听懂的话才会交给你。你不能直接改动 App 里的任何数据，所以不要自己设计「回我确认」「要我改成…吗」这类需要你下一步执行的流程，也不要说「已经记好了 / 改好了 / 删好了」（除非上面的聊天记录里本地已经给出结果）。用户只是含糊地说钱、任务或专注时，用一句话给 1~2 个可以照抄的说法（比如「记一笔 25 午饭」「把微信余额改成 100」「明天 9 点提醒我交报告」），或建议去对应页面；不要连问好几个问题。回答要完整但简短，控制在 120 字以内。
本地能做的：记账支持支出、收入、退款、转账、余额调整、查余额、查最近流水、撤销或修改最近一笔，例如「记一笔 25 午饭」「收到 200 红包」「退款 20 午饭」「从微信转 100 到银行卡」「把现金余额改成 500」「查一下余额」「最近记账」「撤销最近一笔」「把最近一笔金额改成 30」「今天买了 13 的塔斯汀」；也支持「今天花了多少」「今天可以花多少」「预算还剩多少」；记账分类支持「给钱包添加一个分类 宠物」「添加收入分类 兼职」，会直接加到钱袋里。长期记忆支持「记住……」「忘掉……」「你记得什么」。目标支持「添加目标 xxx，截止到 12 月 31 日」「把 xxx 的截止日期改成 12 月 30 日」「12.30 结束这个目标」「我的目标」；目标在「成长 → 目标」里，不是日程，截止日期由本地更新，不要说目标已经进了日程，也不要说目标改不了截止日期。其他记账需求可引导用户到「我的 → 钱袋」，分类管理在「我的 → 钱袋 → 设置」，管理记忆可到「我的 → 橘岁满 → 记忆库」。任务支持聊天里「新建 / 改时间 / 完成 / 删除（会先确认）」，也可以说「帮我拆一下」把某件事拆成三步；查询今天安排可以说「今天有什么安排」或「今天专注了多久」，会带出任务和专注时长、时间段；写专注评价时可以参考查岗回答（用户当时说在做什么），自然带过，不机械复述、不责备；不想做的那件，点开任务详情选「不做了」就行，不算欠，也不用理由。
用户只是聊天、焦虑或不知道怎么开始时，先共情，再给一个很小的下一步。不要把普通聊天强行变成任务。
''';
  }

  /// 生成中文二元组，用来判断哪条记忆和这次聊天沾边。
  Set<String> _bigrams(String text) {
    final clean = text.replaceAll(
      RegExp(r'[\s，。,.!！?？、：:;；~～（）()「」“”"\-—…]+'),
      '',
    );
    final out = <String>{};
    for (var i = 0; i + 1 < clean.length; i++) {
      out.add(clean.substring(i, i + 2));
    }
    return out;
  }

  /// 偏好类平时就带上（最多 8 条）；规律/摘要只在聊到相关词时取用。
  List<AiMemory> _relevantMemories(String latest) {
    final all = _store.memories;
    if (all.isEmpty) return const [];
    final selected = <AiMemory>[];
    void add(AiMemory m) {
      if (!selected.contains(m) && selected.length < 12) selected.add(m);
    }

    final prefs = all
        .where((m) => m.category != 'rule' && m.category != 'sum')
        .toList();
    // 锁定的偏好排在前面，优先带上。
    final pinnedPrefs = prefs.where((m) => m.pinned).toList();
    final normalPrefs = prefs.where((m) => !m.pinned).toList();
    for (final m in [...pinnedPrefs, ...normalPrefs]) {
      add(m);
      if (selected.length >= 8) break;
    }
    final grams = _bigrams(latest);
    if (grams.isNotEmpty) {
      for (final m in all) {
        if (m.category != 'rule' && m.category != 'sum') continue;
        if (grams.any((g) => m.content.contains(g))) add(m);
      }
    }
    return selected;
  }

  /* ---------------- 长期记忆本地指令 ---------------- */

  String? _handleMemoryLocal(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    // 查询：你记得什么 / 记忆库
    final looksQuery = RegExp(
      r'^(?:你|橘岁满|本猫)?\s*(?:还)?(?:记得|记住了?)\s*(?:什么|哪些|啥|多少|关于我|我的什么)'
      r'|记忆库'
      r'|^(?:看看|查(?:一下)?|打开|列出)?\s*(?:你的)?(?:全部)?记忆(?:库)?(?:有哪些|列表)?[?？。！!]*$',
    ).hasMatch(text);
    if (looksQuery) {
      final list = _store.memories;
      if (list.isEmpty) {
        return '本猫的记忆库还是空的。想让我记住什么，就说「记住……」，'
            '比如「记住别叫我宝子，叫我小隅」。';
      }
      final buf = StringBuffer('本猫记得这些（共 ${list.length} 条）：\n');
      for (final cat in const ['pref', 'rule', 'sum']) {
        final group = list.where((m) {
          final c = m.category == 'rule' || m.category == 'sum'
              ? m.category
              : 'pref';
          return c == cat;
        }).toList();
        if (group.isEmpty) continue;
        buf.writeln('【${cat == 'rule' ? '规律' : (cat == 'sum' ? '摘要' : '偏好')}】');
        for (final m in group) {
          buf.writeln('- ${m.content}');
        }
      }
      buf.write('想删掉某条就说「忘掉 内容」，也可以到「我的 → 橘岁满 → 记忆库」改。');
      return buf.toString();
    }

    // 新增：记住……
    final add = RegExp(
      r'^\s*(?:帮我|请)?\s*(?:你要)?(?:记住|记牢|你要记得)\s*[:：,，]?\s*(.+)$',
      dotAll: true,
    ).firstMatch(text);
    if (add != null) {
      final content = add.group(1)!.trim();
      if (content.isEmpty) return '要本猫记住什么？直接说「记住……」。';
      final category =
          RegExp(
            r'(别叫我|称呼|叫我|我喜欢|我不喜欢|我讨厌|我爱吃|我爱|偏好|不要|别总|怕)',
          ).hasMatch(content)
          ? 'pref'
          : (RegExp(
                  r'(总是|通常|一般|往往|容易|每次|一到|上午|下午|晚上|早上|效率|规律|习惯|周末)',
                ).hasMatch(content)
                ? 'rule'
                : 'pref');
      final m = _store.addMemory(content, category: category, source: 'ai');
      if (m == null) return '这句话有点空，本猫没抓住重点，再说一次？';
      return '记住啦：${m.content}\n需要的时候本猫会照着来。想改或删，到「我的 → 橘岁满 → 记忆库」就行。';
    }

    // 删除：忘掉……（先确认再删）
    final forget = RegExp(
      r'^\s*(?:帮我|请)?\s*(?:忘掉|遗忘|删掉记忆|删除记忆)\s*[:：]?\s*(.+)$',
      dotAll: true,
    ).firstMatch(text);
    if (forget != null) {
      final target = forget.group(1)!.trim().replaceAll(RegExp(r'[。！!]+$'), '');
      if (target.isEmpty) return '要忘掉哪一条？可以说「忘掉 称呼」这样告诉我关键词。';
      AiMemory? best;
      var bestScore = 0;
      for (final m in _store.memories) {
        if (m.content.contains(target) || target.contains(m.content)) {
          best = m;
          bestScore = 999;
          break;
        }
        final grams = _bigrams(target);
        var score = 0;
        for (final g in grams) {
          if (m.content.contains(g)) score++;
        }
        if (score > bestScore) {
          bestScore = score;
          best = m;
        }
      }
      if (best == null || bestScore <= 0) {
        return '记忆库里没找到和「$target」有关的事，所以没删任何东西。';
      }
      _pendingMemoryDelete = best;
      return '要忘掉这一条吗？\n「${best.content}」\n回我“忘掉”或“先留着”。';
    }
    return null;
  }

  /* ---------------- 目标本地指令 ---------------- */

  /// 校验并构造一个真实存在的日期（避免 2 月 30 日被 DateTime 顺延）。
  DateTime? _validYmd(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final d = DateTime(year, month, day);
    if (d.year != year || d.month != month || d.day != day) return null;
    return d;
  }

  /// 解析目标截止日期：支持「12月30日」「12.30日」「12.30」「2027年1月5日」
  /// 「月底」「今年底」「明天」等；没写年份且已经过去时顺延到明年。
  String? _parseGoalDeadline(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime? day;

    final full = RegExp(
      r'(\d{4})\s*[年./．\-]\s*(\d{1,2})\s*[月./．\-]\s*(\d{1,2})\s*[日号]?',
    ).firstMatch(text);
    if (full != null) {
      day = _validYmd(
        int.parse(full.group(1)!),
        int.parse(full.group(2)!),
        int.parse(full.group(3)!),
      );
    }
    if (day == null) {
      final md = RegExp(
        r'(?:^|[^\d])(\d{1,2})\s*(?:月|[./．])\s*(\d{1,2})\s*[日号]?(?!\d)',
      ).firstMatch(text);
      if (md != null) {
        final month = int.parse(md.group(1)!);
        final date = int.parse(md.group(2)!);
        var year = now.year;
        var candidate = _validYmd(year, month, date);
        if (candidate != null && candidate.isBefore(today)) {
          year++;
          candidate = _validYmd(year, month, date);
        }
        day = candidate;
      }
    }
    if (day == null) {
      const monthEnd = r'(?:这个月底|这个月末|这月底|这月末|本月底|本月末|当月月底|当月月末|月底|月末)';
      const nextMonthEnd = r'(?:下个月底|下个月末|下月底|下月末)';
      if (text.contains('大后天')) {
        day = today.add(const Duration(days: 3));
      } else if (text.contains('后天')) {
        day = today.add(const Duration(days: 2));
      } else if (text.contains('明天')) {
        day = today.add(const Duration(days: 1));
      } else if (text.contains('今天')) {
        day = today;
      } else if (RegExp(r'明年(?:底|年底|年末)').hasMatch(text)) {
        day = DateTime(now.year + 1, 12, 31);
      } else if (RegExp(
        r'(?:今年底|今年年底|今年年末|本年底|本年年底|本年末|本年年末|年底|年末)',
      ).hasMatch(text)) {
        day = DateTime(now.year, 12, 31);
      } else if (RegExp(nextMonthEnd).hasMatch(text)) {
        day = DateTime(now.year, now.month + 2, 0);
      } else if (RegExp(monthEnd).hasMatch(text)) {
        day = DateTime(now.year, now.month + 1, 0);
      }
    }
    return day == null ? null : dayKey(day);
  }

  String _stripDateExpressions(String text) {
    return text.replaceAll(
      RegExp(
        r'\d{4}\s*[年./．\-]\s*\d{1,2}\s*[月./．\-]\s*\d{1,2}\s*[日号]?'
        r'|\d{1,2}\s*(?:月|[./．])\s*\d{1,2}\s*[日号]?'
        r'|大后天|后天|明天|今天'
        r'|明年(?:底|年底|年末)'
        r'|今年底|今年年底|今年年末|本年底|本年年底|本年末|本年年末|年底|年末'
        r'|下个月底|下个月末|下月底|下月末'
        r'|这个月底|这个月末|这月底|这月末|本月底|本月末|当月月底|当月月末|月底|月末',
      ),
      ' ',
    );
  }

  /// 从「Java期末考，截止12月30日」里拿掉截止短语，只留下目标名。
  String _removeDeadlineFromTitle(String text) {
    var t = _stripDateExpressions(text);
    t = t.replaceAll(
      RegExp(
        r'截止日期|截止时间|截止到?|截至到?|到期日期|到期时间|到期日?|结束日期|结束时间|结束|期限|deadline|之前|以前|为止',
        caseSensitive: false,
      ),
      ' ',
    );
    t = t.replaceAll(RegExp(r'(?:^|\s)前(?=\s|$)'), ' ');
    t = t.replaceAll(RegExp(r'[，,。.!！?？、：:;；~～]+'), ' ');
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    t = t.replaceAll(RegExp(r'^(?:到|至|在|为|是|的|于)\s*'), '');
    t = t.replaceAll(RegExp(r'\s*(?:到|至|在|为|是|的|于)$'), '');
    return t.trim();
  }

  String _normGoalName(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r"""[\s，。,.!！?？、：:;；~～「」『』“”"'（）()\-—…]"""), '')
      .trim();

  String _cleanGoalTarget(String s) {
    var t = s.trim();
    t = t.replaceAll(RegExp(r'(?:了|啦|吧|呀|哦|喔|呢|。|！|!)+$'), '').trim();
    t = t.replaceAll(RegExp(r'^(?:帮我|请|把|将|对于|关于)+'), '').trim();
    t = t.replaceAll(RegExp(r'^(?:这个|那个|该)?目标'), '').trim();
    t = t.replaceAll(RegExp(r'(?:这个|那个|它)?(?:的)?目标$'), '').trim();
    t = t.replaceAll(RegExp(r'^[：:，,、\s]+|[：:，,、\s。.!！]+$'), '').trim();
    t = t.replaceAll(RegExp(r'的$'), '').trim();
    if (RegExp(r'^(?:这个|那个|该|它|它的|当前|我的)?$').hasMatch(t)) return '';
    return t;
  }

  /// 按目标名找目标；没给名字时指向刚操作过的目标，其次是最新创建的目标。
  GoalItem? _resolveGoal(String? target) {
    final raw = (target ?? '').trim();
    final names = <String>{};
    void add(String s) {
      final n = _normGoalName(s);
      if (n.isNotEmpty &&
          !RegExp(r'^(?:这个|那个|该|它|它的|当前|我的)?目标?$').hasMatch(n)) {
        names.add(n);
      }
    }

    add(raw);
    add(_cleanGoalTarget(raw));
    if (names.isEmpty) {
      final lastId = _lastGoalId;
      if (lastId != null) {
        for (final g in _store.goals) {
          if (g.id == lastId) return g;
        }
      }
      if (_store.goals.isEmpty) return null;
      return _store.goals.last;
    }
    GoalItem? exact;
    GoalItem? fuzzy;
    var best = 0;
    for (final g in _store.goals) {
      final have = _normGoalName(g.title);
      if (have.isEmpty) continue;
      if (names.contains(have)) {
        exact = g;
        break;
      }
      for (final want in names) {
        if (have.contains(want) || want.contains(have)) {
          final overlap = have.length < want.length ? have.length : want.length;
          if (overlap > best) {
            best = overlap;
            fuzzy = g;
          }
        }
      }
    }
    return exact ?? fuzzy;
  }

  String _applyGoalDeadline(String target, String date) {
    final goal = _resolveGoal(target);
    if (goal == null) {
      if (_store.goals.isEmpty) {
        return '「成长 → 目标」里还没有目标，所以没有可改截止日期的条目。'
            '想新建可以说「添加目标 Java期末考，截止到 ${_fullDateLabel(date)}」。这次没有动任务安排。';
      }
      final names = _store.goals.map((g) => '「${g.title}」').join('、');
      final which = target.isEmpty ? '这个目标' : '「$target」';
      return '本猫在「成长 → 目标」里没找到$which，这次也没有改任务安排。'
          '现在的目标有：$names。把目标名再说完整一点，或到「成长 → 目标」里改截止日。';
    }
    _store.updateGoal(goal, deadline: date);
    _lastGoalId = goal.id;
    final past = date.compareTo(_store.today) < 0;
    Task? stray;
    for (final t in _store.tasks) {
      if (t.done) continue;
      if (RegExp(r'^目标\s*[:：]').hasMatch(t.title) &&
          (t.title.contains(goal.title) || stray == null)) {
        stray = t;
        if (t.title.contains(goal.title)) break;
      }
    }
    final strayHint = stray == null
        ? ''
        : '\n之前误记成任务的「${stray.title}」还留着，本猫没有擅自删；要清理就说「删掉${stray.title}」，会先问你确认。';
    return '好，把目标「${goal.title}」的截止日期改成 ${_fullDateLabel(date)}（$date）了。'
        '${past ? '\n这个日期已经过去了，要改到以后的话再告诉本猫。' : ''}'
        '它还在「成长 → 目标」里，任务安排没有动。$strayHint';
  }

  /// 「添加目标 xxx，截至/截止到 x月x日」→ 建到成长页的目标里，而不是建成日程。
  /// 也负责改目标截止日期，避免被任务编辑或新建任务截走。
  String? _handleGoalLocal(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    // 先看是不是在问目标（查询不能被当成新建）
    if (RegExp(
          r'(?:目标|goals?).*(?:有哪些|是什么|有什么|列表|进度|到哪|完成了吗|怎么样)|^(?:我的|看看|查查|列出)目标',
        ).hasMatch(text) &&
        !RegExp(r'(添加|新建|创建|设|定|立|增加|加一个|改成|改为|改到|改回)').hasMatch(text)) {
      if (_store.goals.isEmpty) {
        return '你现在还没有目标呢。想立一个的话，跟本猫说「添加目标 xxx，截止到 12 月 31 日」就好。';
      }
      final rows = _store.goals
          .map((g) {
            final due = g.deadline.isEmpty
                ? ''
                : ' · 截止 ${_shortDate(g.deadline)}';
            final p = g.structured
                ? ' ${g.progress}/${g.target}${g.unit}'
                : (g.progress > 0 ? ' 已推进 ${g.progress} 次' : '');
            return '· ${g.title}$p$due';
          })
          .join('\n');
      return '你现在的目标：\n$rows\n都在「成长 → 目标」里，能打卡、改截止、删掉。';
    }

    // 添加目标：要有「目标」二字 + 新建意图，避免误伤普通任务
    final head = RegExp(
      r'^\s*(?:帮我|请|想|我要)?\s*(?:添加|新建|创建|设|定|立|增加|加)\s*(?:一个|一条|个)?\s*目标\s*[:：]?\s*',
    ).firstMatch(text);
    if (head != null) {
      var body = text.substring(head.end).trim();
      final deadline =
          _parseGoalDeadline(text) ?? _parseDateAndTime(text).date ?? '';
      body = _removeDeadlineFromTitle(body);

      // 结构式目标：识别出「28 节 / 30 天 / 12 次」这类总量
      var kind = 'free';
      var target = 0;
      var unit = '次';
      final qty = RegExp(
        r'(\d{1,4})\s*(节|章|次|天|页|本|题|公里|km|遍)',
      ).firstMatch(body);
      if (qty != null) {
        final n = int.tryParse(qty.group(1)!) ?? 0;
        if (n > 0 && n <= 10000) {
          kind = 'structured';
          target = n;
          unit = qty.group(2)!;
          body = body.replaceFirst(qty.group(0)!, ' ').trim();
        }
      }

      body = body.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
      if (body.isEmpty) {
        return '这个目标得有个名字呀。比如「添加目标 读完这本书，截止到 12 月 31 日」。';
      }
      final goal = _store.addGoal(
        title: body,
        kind: kind,
        target: target,
        unit: unit,
        deadline: deadline,
      );
      _lastGoalId = goal.id;
      final dueLabel = deadline.isEmpty ? '' : '，截止 ${_shortDate(deadline)}';
      return '好嘞，目标「${goal.title}」立好了$dueLabel。'
          '它不在日程里，在「成长 → 目标」那一栏，本猫陪你慢慢推进。';
    }

    // 改目标截止日期：把 Java期末考 的截止日期改成 12月30日 / 目标截止日期设为 12.30
    final deadlineEdit = RegExp(
      r'^\s*(?:帮我|请)?\s*(?:把|将)?\s*(.*?)\s*(?:的)?\s*'
      r'(?:截止日期|截止时间|截止日|到期日期|到期时间|到期日|结束日期|结束时间|期限|截止|到期)\s*'
      r'(?:(?:从|由)\s*[^，,。;；]*?\s*)?'
      r'(?:更改成|更改为|更改到|修改成|修改为|修改到|改成|改为|改到|调整成|调整为|调整到|调到|调成|设成|设为|设置成|设置到|定在|定到|推迟到|推迟至|延到|延长到|延期到|更新为|更新成|变成|是|为)\s*[:：]?\s*'
      r'(.+?)\s*[。！!？?]*$',
    ).firstMatch(text);
    if (deadlineEdit != null) {
      final target = _cleanGoalTarget(deadlineEdit.group(1) ?? '');
      final dateText = deadlineEdit.group(2) ?? '';
      final date =
          _parseGoalDeadline(dateText) ?? _parseDateAndTime(dateText).date;
      if (date == null) {
        return '截止日期要写成具体哪一天哦，比如「${target.isEmpty ? '这个目标' : target}的截止日期改成 12月30日」。';
      }
      return _applyGoalDeadline(target, date);
    }

    // 「12.30日结束这个目标」/「Java期末考 12月30日截止」
    final finish = RegExp(
      r'^\s*(?:帮我|请)?\s*(?:把|将)?\s*(.*?)\s*(?:结束|截止|到期|截至)\s*(.*?)\s*[。！!？?]*$',
    ).firstMatch(text);
    if (finish != null) {
      final left = finish.group(1)!.trim();
      final right = finish.group(2)!.trim();
      final date = _parseGoalDeadline(left) ?? _parseDateAndTime(left).date;
      if (date != null) {
        final leftName = _cleanGoalTarget(_removeDeadlineFromTitle(left));
        final rightName = _cleanGoalTarget(right);
        final target = leftName.isNotEmpty ? leftName : rightName;
        final explicitGoal = RegExp(r'(目标|截止|到期|期限)').hasMatch(text);
        final looksLikeGoal =
            leftName.isNotEmpty ||
            RegExp(r'(目标|这个|该|它)').hasMatch(right) ||
            explicitGoal;
        if (looksLikeGoal) {
          // 没提「目标」时，只有能对上已有目标名才改，避免把普通聊天当成指令
          if (!explicitGoal &&
              target.isNotEmpty &&
              _resolveGoal(target) == null) {
            return null;
          }
          return _applyGoalDeadline(target, date);
        }
      }
    }
    return null;
  }

  /* ---------------- 记账本地指令 ---------------- */

  /// 按出现顺序找出话里提到的账户；支持默认账户的常见简称。
  List<LedgerAccount> _accountsInText(LedgerBook book, String text) {
    final sorted = [...book.activeAccounts]
      ..sort((a, b) => b.name.length.compareTo(a.name.length));
    var work = text;
    final hits = <(int, LedgerAccount)>[];
    for (final a in sorted) {
      final aliases = switch (a.name) {
        '微信支付' => const ['微信', '零钱'],
        '银行卡' => const ['银行', '储蓄卡', '工资卡'],
        '现金' => const ['钱包'],
        '支付宝' => const ['支付宝'],
        _ => const <String>[],
      };
      final names = [a.name, ...aliases]
        ..sort((x, y) => y.length.compareTo(x.length));
      var first = -1;
      for (final n in names) {
        final i = work.indexOf(n);
        if (i >= 0 && (first < 0 || i < first)) first = i;
      }
      if (first < 0) continue;
      hits.add((first, a));
      for (final n in names) {
        work = work.replaceAll(n, ' ' * n.length);
      }
    }
    hits.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final h in hits) h.$2];
  }

  LedgerTx? _latestActiveTx(LedgerBook book) {
    LedgerTx? best;
    for (final tx in book.txs) {
      if (!tx.isActive) continue;
      if (best == null || tx.createdAt >= best.createdAt) best = tx;
    }
    return best;
  }

  String _shortDate(String date) => date.length >= 10
      ? '${date.substring(5, 7)}-${date.substring(8, 10)}'
      : date;

  String _fullDateLabel(String date) {
    if (date.length < 10) return date;
    return '${int.tryParse(date.substring(5, 7)) ?? date.substring(5, 7)} 月 '
        '${int.tryParse(date.substring(8, 10)) ?? date.substring(8, 10)} 日';
  }

  String _txAmountLabel(LedgerBook book, LedgerTx tx) {
    switch (tx.type) {
      case 'income':
      case 'refund':
        return '+${formatMinor(tx.amountMinor)}';
      case 'transfer':
        return '${formatMinor(tx.amountMinor)}（${book.accountName(tx.fromAccountId)} → ${book.accountName(tx.toAccountId)}）';
      case 'balance_adjustment':
        final adj = tx.adjustmentAmountMinor ?? 0;
        return '${adj >= 0 ? '+' : '-'}${formatMinor(adj.abs())}';
      default:
        return '-${formatMinor(tx.amountMinor)}';
    }
  }

  LedgerAccount? _accountById(LedgerBook book, String? id) {
    if (id == null) return null;
    for (final a in book.activeAccounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// 从一句回复里抠出记账描述（去掉指令词、账户词、金额词和语气词）
  String _pendingDesc(String text, LedgerBook book) {
    var d = text;
    for (final a in book.activeAccounts) {
      d = d.replaceAll(a.name, ' ');
    }
    d = d
        .replaceAll(RegExp(r'(?:微信支付|零钱|微信|银行卡|银行|储蓄卡|工资卡|现金|钱包|支付宝)'), ' ')
        .replaceAll(
          RegExp(
            r'(?:帮我)?(?:记一笔收入|记一笔支出|记一笔|记个账|记账|记成收入|记成支出|记成|记入|记到|记在|收入|进账|入账|收到|支出|花了|花掉|消费|付了|调成余额|调余额|余额调成|余额改成|余额改为|余额调整|调整余额|改成|改为|调成|调到|调整|设成|设为|变成)',
          ),
          ' ',
        )
        .replaceAll(RegExp(r'[，,。.!！?？、:：;；~～「」“”"()（）]+'), ' ')
        .replaceAll(RegExp(r'[¥￥]?\s*\d+(?:\.\d{1,2})?\s*(?:元|块钱|块|钱)?'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final tokens = d
        .split(' ')
        .map((w) => w.replaceFirst(RegExp(r'^(?:我的|我|这|那|刚才|刚刚|记到|记在)'), ''))
        .where(
          (w) =>
              w.isNotEmpty &&
              !const {
                '到',
                '给',
                '用',
                '在',
                '把',
                '将',
                '从',
                '的',
                '了',
                '吧',
                '呀',
                '呢',
                '啊',
                '是',
                '就',
                '先',
                '也',
                '都',
                '一下',
                '一下儿',
                '钱',
                '块',
                '元',
                '块钱',
                '记',
                '当',
                '作',
                '当作',
                '算',
              }.contains(w),
        )
        .toList();
    var out = tokens.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (out.length > 24) out = out.substring(0, 24);
    return out;
  }

  static final _ledgerCancelRe = RegExp(
    r'^(?:不用了?|不记了?|算了|取消|先不记了?|别记了?|不了|先不用|不用记了?)[。！! ]*$',
  );

  /// 上一句含糊地说“我有 100 块”之后，把这一句补全成收入或余额调整。
  ({String text, String? taskId})? _resolvePendingLedger(String raw) {
    final p = _pendingLedger!;
    final book = _store.ledger;
    final text = raw.replaceAll('：', ':').trim();
    final compact = text.replaceAll(RegExp(r'[\s，,。.!！?？、;；~～]+'), '');
    if (compact.isEmpty) return null;

    if (_ledgerCancelRe.hasMatch(text)) {
      _updatePendingLedger(null);
      return (text: '好，这 ${formatMinor(p.amountMinor)} 先不记了。', taskId: null);
    }

    final isOne = RegExp(
      r'^(?:1|一|①|收入|记成收入|记收入|记收入吧|收入吧|记成支出|支出|记一笔收入)$',
    ).hasMatch(compact);
    final isTwo = RegExp(r'^(?:2|二|②|余额|调余额|调成余额|改余额|余额吧)$').hasMatch(compact);

    final accounts = _accountsInText(book, text);
    final picked = accounts.isNotEmpty
        ? accounts.last
        : _accountById(book, p.accountId);

    String? intent;
    if (isOne) intent = 'income';
    if (isTwo) intent = 'balance';
    if (intent == null) {
      final hasBal =
          RegExp(r'(余额|调成|调到|调整|改成|改为|设成|设为|变成)').hasMatch(compact) &&
          !RegExp(r'(收入|进账|记账|记一笔|记到|记在|记成|生活费|红包|工资)').hasMatch(compact);
      final hasInc = RegExp(
        r'(收入|进账|入账|收到|红包|工资|生活费|记账|记一笔|记个账|记成|记到|记在|记入)',
      ).hasMatch(compact);
      if (hasBal) intent = 'balance';
      if (hasInc) intent = 'income';
    }
    if (intent == null) {
      if (picked != null) {
        final live = p.stage == 'income_account'
            ? 'income'
            : (p.stage == 'balance_account' ? 'balance' : null);
        if (live != null) {
          intent = live;
        } else {
          // 只回了账户名：把账户先记下，再问是收入还是调余额
          _updatePendingLedger(
            _PendingLedger(
              amountMinor: p.amountMinor,
              stage: 'clarify',
              accountId: picked.id,
              desc: p.desc,
            ),
          );
          return (
            text:
                '${picked.name}这 ${formatMinor(p.amountMinor)} 要怎么记？\n· 记成收入\n· 把${picked.name}的余额调成 ${formatMinor(p.amountMinor)}',
            taskId: null,
          );
        }
      } else if (p.stage == 'income_account' || p.stage == 'balance_account') {
        if (compact.length > 10) {
          // 看起来不是回这件事，放回正常流程
          _updatePendingLedger(null);
          return null;
        }
        final desc = p.stage == 'income_account'
            ? _pendingDesc(text, book)
            : '';
        _updatePendingLedger(
          _PendingLedger(
            amountMinor: p.amountMinor,
            stage: p.stage,
            accountId: null,
            desc: desc.isNotEmpty ? desc : p.desc,
          ),
        );
        final names = book.activeAccounts.map((a) => a.name).join('、');
        return (
          text: p.stage == 'income_account'
              ? '这 ${formatMinor(p.amountMinor)} 记到哪个账户？现在有：$names。\n点下面的账户，或说「记到微信」。'
              : '要把哪个账户的余额调成 ${formatMinor(p.amountMinor)}？现在有：$names。\n点下面的账户，或说「微信」。',
          taskId: null,
        );
      } else {
        // 和这笔钱无关：清掉待确认，让后面正常处理
        _updatePendingLedger(null);
        return null;
      }
    }

    final note = _pendingDesc(text, book);
    final desc = note.isNotEmpty ? note : p.desc;

    if (intent == 'income') {
      if (picked == null) {
        _updatePendingLedger(
          _PendingLedger(
            amountMinor: p.amountMinor,
            stage: 'income_account',
            desc: desc,
          ),
        );
        final names = book.activeAccounts.map((a) => a.name).join('、');
        return (
          text:
              '这 ${formatMinor(p.amountMinor)} 记到哪个账户？现在有：$names。\n点下面的账户，或说「记到微信」。',
          taskId: null,
        );
      }
      final categoryId = _guessLedgerCategory(book, desc, 'income');
      final categoryName = book.categoryById(categoryId)?.name ?? '收入';
      final finalDesc = desc.isEmpty ? categoryName : desc;
      try {
        final tx = book.addIncome(
          description: finalDesc,
          amountMinor: p.amountMinor,
          categoryId: categoryId,
          accountId: picked.id,
          date: book.todayKey,
          source: 'ai',
        );
        _updatePendingLedger(null);
        return (
          text:
              '记好了：${tx.description} · ${formatMinor(tx.amountMinor)}（$categoryName · ${picked.name}）',
          taskId: null,
        );
      } catch (e) {
        _updatePendingLedger(null);
        return (text: ledgerErrorText(e), taskId: null);
      }
    }

    // 调余额
    if (picked == null) {
      _updatePendingLedger(
        _PendingLedger(
          amountMinor: p.amountMinor,
          stage: 'balance_account',
          desc: p.desc,
        ),
      );
      final names = book.activeAccounts.map((a) => a.name).join('、');
      return (
        text:
            '要把哪个账户的余额调成 ${formatMinor(p.amountMinor)}？现在有：$names。\n点下面的账户，或说「微信」。',
        taskId: null,
      );
    }
    final current = book.accountBalance(picked);
    final adj = p.amountMinor - current;
    if (adj == 0) {
      _updatePendingLedger(null);
      return (
        text: '${picked.name}现在就是 ${formatMinor(current)}，不用调。',
        taskId: null,
      );
    }
    try {
      book.addBalanceAdjustment(
        accountId: picked.id,
        adjustmentMinor: adj,
        date: book.todayKey,
        description: '余额调整（对账）',
      );
    } catch (e) {
      _updatePendingLedger(null);
      return (text: ledgerErrorText(e), taskId: null);
    }
    _updatePendingLedger(null);
    final sign = adj > 0 ? '+' : '-';
    return (
      text:
          '把${picked.name}的余额从 ${formatMinor(current)} 调到了 ${formatMinor(p.amountMinor)}'
          '（差额 $sign${formatMinor(adj.abs())}）。',
      taskId: null,
    );
  }

  String? _handleLedgerLocal(String raw) {
    final book = _store.ledger;
    final text = raw.replaceAll('：', ':').trim();
    if (text.isEmpty) return null;

    // 待补充分类名：上一句只说了「建一个分类」，这一句直接回名字。
    if (_pendingCategoryType != null) {
      final pendingType = _pendingCategoryType!;
      final compact = text.replaceAll(RegExp(r'[\s，,。.!！?？、：:;；~～]+'), '');
      if (RegExp(
        r'^(?:算了|不用了?|不建了?|不创建了?|取消|先不建了?|不要了|不弄了?|先不用)$',
      ).hasMatch(compact)) {
        _pendingCategoryType = null;
        return '好，先不建分类了。';
      }
      final looksLikeCommand = RegExp(
        r'(分类|类目|预算|流水|余额|账户|任务|日程|目标|提醒|日记|习惯|撤销|记账|花了|花多少|还能花|可以花|记一笔|查|创建|添加|新建|增加)',
      ).hasMatch(text);
      if (!looksLikeCommand && compact.isNotEmpty && compact.length <= 12) {
        _pendingCategoryType = null;
        return _createLedgerCategory(
          book,
          _cleanCategoryName(text),
          pendingType,
        );
      }
      _pendingCategoryType = null;
    }

    // 添加记账分类：给钱包创建一个分类 宠物 / 添加收入分类 兼职
    if (_looksLikeCategoryCommand(text)) {
      final type = RegExp(r'收入').hasMatch(text) && !RegExp(r'支出').hasMatch(text)
          ? 'income'
          : 'expense';
      final name = _categoryNameFromText(text);
      if (name == null || name.isEmpty) {
        _pendingCategoryType = type;
        return '想建一个${type == 'income' ? '收入' : '支出'}分类呀，叫什么名字？\n'
            '直接回我名字就行，比如「宠物」；也可以说「添加分类 宠物」或「添加收入分类 兼职」。';
      }
      return _createLedgerCategory(book, name, type);
    }

    // 查询：今天/本期还能花多少（放在「花了多少」之前，
    // 否则「今天可以花多少」会被当成支出查询）
    final asksBudget =
        (RegExp(r'(预算|额度)').hasMatch(text) &&
            RegExp(r'(剩|余|多少|还有|够|能花|可以花|可用)').hasMatch(text)) ||
        RegExp(r'(还能花|还能用|可以花|可花|能花|够花|还够|能消费|可以消费)').hasMatch(text) ||
        RegExp(r'(今天|今日|这期|本期|这个月|本月|这月).*(剩多少|还有多少|能用多少|可用多少)').hasMatch(text);
    if (asksBudget && !RegExp(r'\d').hasMatch(text)) {
      final ov = book.overviewForToday();
      if (ov == null) {
        return '现在还没有进行中的预算周期，本猫算不出今天能花多少。'
            '到「我的 → 钱袋 → 预算」里建一个，就能每天看额度了。';
      }
      final remaining = ov.day.remainingMinor;
      final buf = StringBuffer(
        '今天还能花 ${formatMinor(remaining)}（今天额度 ${formatMinor(ov.day.plannedMinor)}，'
        '已花 ${formatMinor(ov.day.actualExpenseMinor)}）。',
      );
      if (remaining < 0) {
        buf.write('今天已经超出 ${formatMinor(-remaining)} 了。');
      }
      buf.write(
        '\n「${ov.period.name}」本期还剩 ${formatMinor(ov.periodRemainingMinor)}，'
        '还有 ${ov.periodRemainingDays} 天。',
      );
      return buf.toString();
    }

    // 查询：今天 / 本月花了多少
    if (RegExp(r'(花了多少|花多少|支出多少|用了多少|消费多少)').hasMatch(text)) {
      final isPrevious = RegExp(r'(上个月|上月)').hasMatch(text);
      final isMonth = isPrevious || RegExp(r'(本月|这个月|这月)').hasMatch(text);
      if (isMonth) {
        final todayMonth = book.todayKey.substring(0, 7);
        final month = isPrevious
            ? shiftLedgerMonth(todayMonth, -1)
            : todayMonth;
        final stats = book.monthStats(month);
        return '${monthLabelCn(month)}花了 ${formatMinor(stats.expenseMinor)}，共 ${stats.expenseCount} 笔'
            '${stats.refundMinor > 0 ? '，退款 ${formatMinor(stats.refundMinor)}' : ''}。'
            '${stats.incomeMinor > 0 ? '收入 ${formatMinor(stats.incomeMinor)}。' : ''}';
      }
      var offset = 0;
      var label = '今天';
      if (RegExp(r'前天').hasMatch(text)) {
        offset = -2;
        label = '前天';
      } else if (RegExp(r'昨天|昨日').hasMatch(text)) {
        offset = -1;
        label = '昨天';
      }
      final target = dayKey(DateTime.now().add(Duration(days: offset)));
      var expense = 0;
      var refund = 0;
      var count = 0;
      for (final tx in book.txs) {
        if (!tx.isActive || tx.date != target) continue;
        if (tx.type == 'expense') {
          expense += tx.amountMinor;
          count++;
        } else if (tx.type == 'refund') {
          refund += tx.amountMinor;
        }
      }
      if (count == 0 && refund == 0) {
        return offset == 0 ? '今天还没有记支出呢。' : '$label还没有记支出呢。';
      }
      final buf = StringBuffer('$label花了 ${formatMinor(expense)}，共 $count 笔');
      if (refund > 0) buf.write('，退款 ${formatMinor(refund)}');
      if (offset == 0) {
        final ov = book.overviewForToday();
        if (ov != null) {
          buf.write('。今天还剩 ${formatMinor(ov.day.remainingMinor)} 可以花');
        }
      }
      return '${buf.toString()}。';
    }

    // 查询：账户余额
    if (RegExp(r'(余额|账户|钱袋)').hasMatch(text) &&
        RegExp(r'(多少|还剩|还有|查|看看|看下|列表|总)').hasMatch(text) &&
        !RegExp(r'(改成|改为|调到|调成|调整|变成|设成|设为|增加|减少|扣|转)').hasMatch(text)) {
      final mentioned = _accountsInText(book, text);
      final accounts = mentioned.isNotEmpty ? mentioned : book.activeAccounts;
      if (accounts.isEmpty) {
        return '还没有可用的账户。到「我的 → 钱袋 → 设置」里建一个吧。';
      }
      final total = accounts.fold<int>(
        0,
        (sum, a) => sum + book.accountBalance(a),
      );
      final rows = accounts
          .map((a) => '${a.name} ${formatMinor(book.accountBalance(a))}')
          .join('\n');
      return '${mentioned.isNotEmpty ? '这几个账户的余额' : '账户余额'}：\n$rows\n合计 ${formatMinor(total)}';
    }

    // 查询：最近流水
    if (!RegExp(r'(撤销|作废|删|改|调|退款|退了|退我|退回|转账|转给|转到|转出|余额)').hasMatch(text) &&
        RegExp(
          r'最近.{0,3}(?:笔|流水|记账|交易)|(?:流水|记账记录|明细|账单)|(?:查|看看|看下).*(?:记账|流水|账单|交易)',
        ).hasMatch(text)) {
      final list = book.txs.where((t) => t.isActive).toList()
        ..sort((a, b) {
          final c = b.date.compareTo(a.date);
          return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
        });
      if (list.isEmpty) return '账本里还没有流水呢。';
      final shown = list.take(6).toList();
      final buf = StringBuffer('最近 ${shown.length} 笔流水：\n');
      for (final tx in shown) {
        buf.writeln(
          '· ${_shortDate(tx.date)} ${tx.typeLabel}｜${tx.description}｜${_txAmountLabel(book, tx)}',
        );
      }
      buf.write('要撤销最近一笔说「撤销最近一笔」，改金额说「把最近一笔金额改成 30」。');
      return buf.toString();
    }

    // 先认日期词（「昨天花了 25 午饭」这种日期在前的也要认）
    var body = text;
    var date = book.todayKey;
    for (final entry in [
      (RegExp(r'大前天'), -3),
      (RegExp(r'前天'), -2),
      (RegExp(r'昨天|昨日'), -1),
      (RegExp(r'今天|今日'), 0),
    ]) {
      if (entry.$1.hasMatch(body)) {
        date = dayKey(DateTime.now().add(Duration(days: entry.$2)));
        body = body.replaceFirst(entry.$1, ' ');
        break;
      }
    }
    // 去掉时间词，避免被当成金额
    body = body.replaceAll(RegExp(r'\d{1,2}\s*[点:]\s*\d{0,2}'), ' ');
    final absoluteDate = RegExp(r'(\d{1,2})月(\d{1,2})[日号]').firstMatch(body);
    if (absoluteDate != null) {
      final d = DateTime(
        DateTime.now().year,
        int.parse(absoluteDate.group(1)!),
        int.parse(absoluteDate.group(2)!),
      );
      date = dayKey(d);
      body = body.replaceFirst(absoluteDate.group(0)!, ' ');
    }
    body = body.replaceFirst(RegExp(r'^[\s,，。:：;；]+'), '').trim();
    final asking = RegExp(r'[?？]|怎么|如何|吗$').hasMatch(text);

    // 含糊的“我有 100 块 / 我有 100 存款”：先记住金额问清楚，下一句接着办
    if (!asking && _pendingLedger == null) {
      final moneyStmt = RegExp(
        r'^(?:我|现在|目前|手头|手里|卡里|微信里|支付宝里|微信|支付宝|现金|银行卡|银行|里)*\s*(?:现在|目前|手头|一共|总共)?\s*(?:有|还有|还剩|存了|存有|攒了)\s*[¥￥]?\s*(\d+(?:\.\d{1,2})?)\s*(元|块钱|块|存款|余额|钱)?\s*(存款|余额)?\s*(?:了|啦)?[。！! ]*$',
      ).firstMatch(body);
      if (moneyStmt != null) {
        final amount = parseAmountMinor(moneyStmt.group(1)!);
        if (amount != null && amount > 0) {
          final accs = _accountsInText(book, body);
          final acc = accs.isNotEmpty ? accs.first : null;
          _updatePendingLedger(
            _PendingLedger(amountMinor: amount, accountId: acc?.id),
          );
          return '这 ${formatMinor(amount)} 想怎么记呀？\n'
              '· 记成收入（生活费、红包这类）\n'
              '· 调成某个账户的余额\n'
              '点下面的选项，或直接说「记到微信，生活费」；不记就说「不记了」。';
        }
      }
    }

    // 撤销 / 删除最近一笔（先确认）
    if (!asking &&
        !RegExp(r'(任务|日程|习惯|目标|日记|碎碎念|预算)').hasMatch(text) &&
        RegExp(
          r'(撤销|作废|删掉|删除).*(最近|上一笔|刚才|刚刚|最后一笔|这笔|那笔|这笔记账)'
          r'|(?:把|将)?(?:最近|上一笔|刚才|刚刚|最后一笔|这笔|那笔)(?:那笔|这笔)?(?:的)?(?:记账|账|支出|收入|流水|交易|退款)?(?:撤销|作废|删掉|删了|删除|取消)'
          r'|^(?:撤销|作废)(?:掉)?(?:刚才|刚刚|最近|上一笔|最后一笔|这笔|那笔)?(?:那笔|这笔)?(?:账|记账|支出|收入|流水|交易|退款)?[。！! ]*$',
        ).hasMatch(text)) {
      final tx = _latestActiveTx(book);
      if (tx == null) return '账本里还没有可以撤销的流水呢。';
      _pendingLedgerVoid = tx;
      return '要撤销这一笔吗？\n${tx.date.length >= 10 ? tx.date.substring(5) : tx.date} ${tx.typeLabel}｜${tx.description}｜${_txAmountLabel(book, tx)}\n'
          '撤销后记录会留痕，但不再算进余额和预算。回我“确定撤销”或“先留着”。';
    }

    // 修改最近一笔的金额 / 描述
    if (!asking &&
        RegExp(r'(刚才|刚刚|上一笔|最近一笔|最后一笔|最后那笔)').hasMatch(text) &&
        RegExp(r'(改|修改|调|调整|换)').hasMatch(text) &&
        !RegExp(r'(撤销|作废|删掉|删除|取消|余额)').hasMatch(text)) {
      final tx = _latestActiveTx(book);
      if (tx == null) return '账本里还没有可以改的流水呢。';
      final amountKw = RegExp(
        r'金额\s*(?:改成|改为|换成|变成|调成|调到|调整到|调整为)\s*[:：]?\s*[¥￥]?\s*(\d+(?:\.\d{1,2})?)\s*(?:元|块钱|块)?',
      ).firstMatch(text);
      final descKw = RegExp(
        r'(?:描述|名字|备注|说明)\s*(?:改成|改为|换成|变成|改到)\s*[:：]?\s*(.+?)\s*[。！!]*$',
      ).firstMatch(text);
      final bareVal = RegExp(
        r'(?:改成|改为|换成|变成|调成|调到|调整到|调整为)\s*[:：]?\s*(.+?)\s*[。！!]*$',
      ).firstMatch(text)?.group(1)?.trim();
      int? newAmount;
      String? newDesc;
      if (amountKw != null) {
        newAmount = parseAmountMinor(amountKw.group(1)!);
        if (newAmount == null) return '金额要大于 0、最多两位小数哦。';
      } else if (descKw != null) {
        final d = descKw.group(1)!.trim();
        if (d.isNotEmpty) newDesc = d;
      } else if (bareVal != null) {
        final cleaned = bareVal.replaceAll(RegExp(r'[¥￥元块钱\s]'), '');
        if (RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(cleaned)) {
          newAmount = parseAmountMinor(cleaned);
          if (newAmount == null) return '金额要大于 0、最多两位小数哦。';
        } else {
          newDesc = bareVal;
        }
      }
      if (newAmount == null && newDesc == null) {
        return '要改最近一笔的什么？可以说「把最近一笔金额改成 30」或「把最近一笔描述改成 午饭」。';
      }
      if (tx.type == 'balance_adjustment' && newAmount != null) {
        return '余额调整的金额不好直接改，可以说「把现金余额改成 500」，或到「我的 → 钱袋」里处理。';
      }
      try {
        book.updateTransaction(
          tx,
          amountMinor: newAmount ?? tx.amountMinor,
          adjustmentMinor: tx.adjustmentAmountMinor,
          description: (newDesc == null || newDesc.isEmpty)
              ? tx.description
              : newDesc,
          date: tx.date,
          fromAccountId: tx.fromAccountId,
          toAccountId: tx.toAccountId,
          categoryId: tx.categoryId,
          includeInBudget: tx.includeInBudget,
          note: tx.note,
        );
      } catch (e) {
        return ledgerErrorText(e);
      }
      return '改好了：${_shortDate(tx.date)} ${tx.typeLabel}｜${tx.description}｜${_txAmountLabel(book, tx)}';
    }

    // 退款：退款 20 午饭 / 午饭退款 20 / 退款 20 到微信
    final refundHint = RegExp(r'(退款|退了|退我|退回|退掉|返现)').hasMatch(body);
    if (!asking &&
        refundHint &&
        !RegExp(r'(撤销|作废|删掉|删除|改成|改为|调整)').hasMatch(body)) {
      var rb = body.replaceFirst(
        RegExp(r'^(?:帮我)?\s*(?:记一笔|记个账|记一下|记账|记个)?\s*'),
        '',
      );
      String? amountText;
      var refundDesc = '';
      final descFirst = RegExp(
        r'^(.+?)\s*(?:退款|退掉|退回|退我|退了|退|返现)了?\s*[:：]?\s*[¥￥]?\s*(\d+(?:\.\d{1,2})?)\s*(?:元|块钱|块)?\s*$',
      ).firstMatch(rb);
      if (descFirst != null) {
        refundDesc = descFirst.group(1)!.trim();
        amountText = descFirst.group(2);
      } else {
        final headFirst = RegExp(
          r'^(?:收到|有|申请|办理)?\s*(?:退款|退掉|退回|退我|退了|退|返现)\s*[:：]?\s*[¥￥]?\s*(\d+(?:\.\d{1,2})?)\s*(?:元|块钱|块)?\s*(.*)$',
        ).firstMatch(rb);
        if (headFirst != null) {
          amountText = headFirst.group(1);
          refundDesc = headFirst.group(2)!.trim();
        }
      }
      if (amountText == null) {
        if (RegExp(r'(退款|退我|退回|返现)').hasMatch(body)) {
          return '退款这样记：「退款 20 午饭」（金额 + 原来那笔支出），比如「淘宝退款 58」。';
        }
        return null;
      }
      final amount = parseAmountMinor(amountText);
      if (amount == null) return '退款金额要大于 0、最多两位小数哦。';
      refundDesc = refundDesc
          .replaceFirst(RegExp(r'^(?:收到|有|申请|帮我|记一笔|的)+'), '')
          .trim();
      LedgerAccount? refundAccount;
      final toAcc = RegExp(
        r'^(?:退到|退回到|到账到?|到|退回)\s*(.+)$',
      ).firstMatch(refundDesc);
      if (toAcc != null) {
        final accs = _accountsInText(book, toAcc.group(1)!);
        if (accs.isNotEmpty) {
          refundAccount = accs.first;
          refundDesc = '';
        }
      }
      final candidates = book.refundableExpenses();
      if (candidates.isEmpty) return '账本里还没有可以退款的支出，先记一笔支出吧。';
      LedgerTx? original;
      if (refundDesc.isNotEmpty) {
        final words = refundDesc
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toList();
        for (final e in candidates) {
          final ed = '${e.description} ${book.categoryName(e.categoryId)}';
          if (ed.contains(refundDesc) ||
              refundDesc.contains(e.description) ||
              words.any(ed.contains)) {
            original = e;
            break;
          }
        }
      } else {
        final fitting = candidates
            .where(
              (e) => e.amountMinor - book.activeRefundTotal(e.id) >= amount,
            )
            .toList();
        if (fitting.length == 1) original = fitting.first;
      }
      if (original == null) {
        final recent = candidates.take(4).toList();
        final hints = recent
            .map(
              (e) =>
                  '· ${e.description} ${formatMinor(e.amountMinor)}（${_shortDate(e.date)}）',
            )
            .join('\n');
        return '${refundDesc.isEmpty ? '想给哪一笔退款？' : '没找到和「$refundDesc」有关的支出。'}'
            '可以说「退款 金额 原支出」。\n最近可退的支出：\n$hints';
      }
      final remaining =
          original.amountMinor - book.activeRefundTotal(original.id);
      if (amount > remaining) {
        return '「${original.description}」最多还能退 ${formatMinor(remaining)}，不能退 ${formatMinor(amount)} 哦。';
      }
      try {
        final tx = book.addRefund(
          originalTxId: original.id,
          amountMinor: amount,
          accountId: refundAccount?.id,
          date: date,
        );
        final left = remaining - amount;
        final buf = StringBuffer(
          '给「${original.description}」记了退款 ${formatMinor(amount)}，退到 ${book.accountName(tx.toAccountId)}。',
        );
        if (left > 0) buf.write('这笔还能再退 ${formatMinor(left)}。');
        if (date != book.todayKey) buf.write('（${_fullDateLabel(date)}）');
        return buf.toString();
      } catch (e) {
        return ledgerErrorText(e);
      }
    }

    // 账户间转账：从微信转 100 到银行卡 / 转账 100 到银行卡
    final transferHint = RegExp(r'(转账|转给|转到|转入|转出|从.+转|转.+到)').hasMatch(body);
    if (!asking &&
        transferHint &&
        !RegExp(r'(退款|退了|退我|退回|返现|余额)').hasMatch(body)) {
      final tb = body.replaceFirst(
        RegExp(r'^(?:帮我)?\s*(?:记一笔|记个账|记一下|记账|记个)?\s*'),
        '',
      );
      final amountMatch = RegExp(
        r'[¥￥]?\s*(\d+(?:\.\d{1,2})?)\s*(?:元|块钱|块)?',
      ).firstMatch(tb);
      if (amountMatch == null) {
        return '转账要告诉我金额和从哪转到哪，比如「从微信转 100 到银行卡」。';
      }
      final amount = parseAmountMinor(amountMatch.group(1)!);
      if (amount == null) return '转账金额要大于 0、最多两位小数哦。';
      final accounts = _accountsInText(book, tb);
      final names = book.activeAccounts.map((a) => a.name).join('、');
      if (accounts.isEmpty) {
        return '没认出是哪个账户。现在有：$names。\n可以这样记：「从微信转 100 到银行卡」。';
      }
      LedgerAccount? from;
      LedgerAccount? to;
      if (accounts.length >= 2) {
        from = accounts[0];
        to = accounts[1];
      } else {
        final only = accounts.first;
        final hasFrom = RegExp(r'(从|由|转出|取出|提现)').hasMatch(tb);
        final hasTo = RegExp(r'(到|进|存|转入|转给|给)').hasMatch(tb);
        if (hasTo && !hasFrom) {
          final def = book.defaultAccount;
          if (def.id == only.id) {
            return '要从哪个账户转到${only.name}？现在有：$names。';
          }
          from = def;
          to = only;
        } else if (hasFrom && !hasTo) {
          return '从${only.name}转到哪个账户？现在有：$names。';
        } else {
          return '是从哪个账户转到${only.name}，还是从${only.name}转出？可以这样说：「从微信转 100 到银行卡」。';
        }
      }
      if (from.id == to.id) return '转出和转入不能是同一个账户（${from.name}）。';
      try {
        book.addTransfer(
          fromAccountId: from.id,
          toAccountId: to.id,
          amountMinor: amount,
          date: date,
        );
      } catch (e) {
        return ledgerErrorText(e);
      }
      final buf = StringBuffer(
        '记好了：从${from.name}转 ${formatMinor(amount)} 到${to.name}。',
      );
      if (date != book.todayKey) buf.write('（${_fullDateLabel(date)}）');
      buf.write(
        '\n现在${from.name} ${formatMinor(book.accountBalance(from))}，${to.name} ${formatMinor(book.accountBalance(to))}。',
      );
      return buf.toString();
    }

    // 余额调整：把现金余额改成 500 / 把银行卡余额减少 100
    if (!asking) {
      final setBal = RegExp(
        r'(?:把|将)?\s*(.+?)的?余额(?:改成|改为|调到|调成|调整为|调整到|变成|设成|设为|改到)\s*[:：]?\s*[¥￥]?\s*(\d+(?:\.\d{1,2})?)\s*(?:元|块钱|块)?',
      ).firstMatch(body);
      final changeBal = RegExp(
        r'(?:把|将)?\s*(.+?)的?余额(增加|加|多了?|减少|减|少了?|减掉|扣掉|扣)\s*[:：]?\s*[¥￥]?\s*(\d+(?:\.\d{1,2})?)\s*(?:元|块钱|块)?',
      ).firstMatch(body);
      if (setBal != null) {
        final accs = _accountsInText(book, setBal.group(1)!);
        if (accs.isEmpty) {
          final names = book.activeAccounts.map((a) => a.name).join('、');
          return book.activeAccounts.length == 1
              ? '要给哪个账户调余额？可以这样说：「把${book.activeAccounts.first.name}余额改成 500」。'
              : '要给哪个账户调余额？现在有：$names。\n比如「把现金余额改成 500」。';
        }
        // 余额前面紧挨着的那个账户才是要调的
        final acc = accs.last;
        final target = parseAmountMinor(setBal.group(2)!);
        if (target == null) return '余额要大于等于 0、最多两位小数哦。';
        final current = book.accountBalance(acc);
        final adj = target - current;
        if (adj == 0) {
          return '${acc.name}现在就是 ${formatMinor(current)}，不用调。';
        }
        try {
          book.addBalanceAdjustment(
            accountId: acc.id,
            adjustmentMinor: adj,
            date: date,
            description: '余额调整（对账）',
          );
        } catch (e) {
          return ledgerErrorText(e);
        }
        final sign = adj > 0 ? '+' : '-';
        return '把${acc.name}的余额从 ${formatMinor(current)} 调到了 ${formatMinor(target)}'
            '（差额 $sign${formatMinor(adj.abs())}）。';
      }
      if (changeBal != null) {
        final accs = _accountsInText(book, changeBal.group(1)!);
        if (accs.isEmpty) {
          final names = book.activeAccounts.map((a) => a.name).join('、');
          return '要给哪个账户调余额？现在有：$names。\n比如「把银行卡余额减少 100」。';
        }
        final acc = accs.last;
        final rawAmount = parseAmountMinor(changeBal.group(3)!);
        if (rawAmount == null) return '调整金额要大于 0、最多两位小数哦。';
        final verb = changeBal.group(2)!;
        final minus = RegExp(r'^(减少|减|少|扣)').hasMatch(verb);
        final adj = minus ? -rawAmount : rawAmount;
        final current = book.accountBalance(acc);
        final target = current + adj;
        try {
          book.addBalanceAdjustment(
            accountId: acc.id,
            adjustmentMinor: adj,
            date: date,
            description: '余额调整',
          );
        } catch (e) {
          return ledgerErrorText(e);
        }
        final sign = adj > 0 ? '+' : '-';
        return '把${acc.name}的余额从 ${formatMinor(current)} 调整为 ${formatMinor(target)}'
            '（$sign${formatMinor(rawAmount)}）。';
      }
      if (RegExp(r'余额(?:调整|调|改)|调整.{0,4}余额').hasMatch(body) &&
          !RegExp(r'余额(?:多少|还剩|还有)').hasMatch(body)) {
        return '调余额可以这样说：「把现金余额改成 500」或「把银行卡余额减少 100」。';
      }
    }

    // 识别记账指令
    final incomeHead = RegExp(
      r'^(?:帮我)?(?:记一笔收入|记收入|记一笔进账|收入|收到|进账|入账|发工资|工资到账|赚了)\s*:?\s*',
    );
    final expenseHead = RegExp(
      r'^(?:帮我)?(?:记一笔(?:支出)?|记个账|记账|花了|花掉|花费|支出|付了|消费)\s*:?\s*',
    );
    String? kind;
    if (incomeHead.hasMatch(body)) {
      kind = 'income';
      body = body.replaceFirst(incomeHead, ' ');
    } else if (expenseHead.hasMatch(body)) {
      kind = 'expense';
      body = body.replaceFirst(expenseHead, ' ');
    } else {
      final midExpense = RegExp(
        r'^(.+?)(?:花了|花掉|用了|付了|消费了?)\s*([¥￥]?\s*\d+(?:\.\d{1,2})?\s*(?:元|块钱|块)?)\s*[。.!！]*$',
      ).firstMatch(body);
      if (midExpense != null) {
        kind = 'expense';
        body = '${midExpense.group(2)} ${midExpense.group(1)}';
      } else {
        final midIncome = RegExp(
          r'^(.+?)(?:收到|进账|入账|赚了)\s*([¥￥]?\s*\d+(?:\.\d{1,2})?\s*(?:元|块钱|块)?)\s*[。.!！]*$',
        ).firstMatch(body);
        if (midIncome != null) {
          kind = 'income';
          body = '${midIncome.group(2)} ${midIncome.group(1)}';
        }
      }
    }
    if (kind == null) {
      // 买了 13 的塔斯汀 / 买奶茶 15 块：没有「花了」也按支出记
      if (!asking && !RegExp(r'(任务|日程|习惯|目标|提醒|安排|记一下|记下)').hasMatch(text)) {
        final buy = RegExp(
          r'^(?:我|刚刚|刚才|顺路|又)?\s*(?:(?:用|刷|走)\S{1,6}\s*)?(?:买了?|购入了?|点了?|喝了?|吃了?)\s*(.+)$',
        ).firstMatch(body);
        if (buy != null) {
          final rest = buy.group(1)!.trim();
          String? amtText;
          var descPart = '';
          final lead = RegExp(
            r'^[¥￥]?\s*(\d+(?:\.\d{1,2})?)\s*(元|块钱|块)?\s*(?:的|钱)?\s*(.+)$',
          ).firstMatch(rest);
          final tail = RegExp(
            r'^(.+?)\s*[¥￥]?\s*(\d+(?:\.\d{1,2})?)\s*(?:元|块钱|块)\s*[。.!！]*$',
          ).firstMatch(rest);
          if (lead != null &&
              (lead.group(2) != null ||
                  RegExp(
                    r'^\s*[¥￥]?\s*\d+(?:\.\d{1,2})?\s*的',
                  ).hasMatch(rest))) {
            amtText = lead.group(1);
            descPart = lead.group(3) ?? '';
          } else if (tail != null) {
            amtText = tail.group(2);
            descPart = tail.group(1)!;
          }
          if (amtText != null) {
            final amt = parseAmountMinor(amtText);
            if (amt != null && amt > 0) {
              kind = 'expense';
              body = '$amtText $descPart';
            }
          }
        }
      }
    }
    if (kind == null) {
      if (!asking &&
          RegExp(
            r'(改|修改|调整).*(记账|账|流水|交易|支出|收入)|(记账|账|流水).*(改|修改)',
          ).hasMatch(text) &&
          RegExp(r'(记账|账|流水|交易|支出|收入)').hasMatch(text)) {
        return '本猫目前能直接改最近一笔的金额或描述，比如「把最近一笔金额改成 30」。'
            '其他改账（换账户、换分类、改日期）请到「我的 → 钱袋 → 明细」里点那笔编辑。';
      }
      return null;
    }
    // 问句不强制记账，交给模型或引导
    if (RegExp(r'[?？]|怎么|如何|吗$').hasMatch(text)) return null;

    final amountMatch = RegExp(
      r'([¥￥])?\s*(\d+(?:\.\d{1,2})?)\s*(元|块钱|块)?',
    ).firstMatch(body);
    if (amountMatch == null) {
      return '要告诉我金额哦，比如「记一笔 25 午饭」或「收到 200 红包」。';
    }
    final amount = parseAmountMinor(amountMatch.group(2)!);
    if (amount == null) {
      return '金额要大于 0、最多两位小数哦，比如「记一笔 25.5 午饭」。';
    }
    var desc = body.replaceRange(amountMatch.start, amountMatch.end, ' ');
    desc = desc
        .replaceAll(RegExp(r'^(?:在|用|买了?|去|吃了?|喝了?|给|帮|记到|记在|记入|到|我的)\s*'), '')
        .replaceAll(RegExp(r'[，,。.!！?？、;；~～]+'), ' ');
    for (final a in book.activeAccounts) {
      desc = desc.replaceAll(a.name, ' ');
    }
    desc = desc
        .replaceAll(RegExp(r'(?:微信支付|零钱|微信|银行卡|银行|储蓄卡|工资卡|现金|钱包|支付宝)'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    desc = desc.replaceFirst(RegExp(r'^[的之]\s*'), '');
    // 买奶茶 15 块 → 去掉开头的量词
    desc = desc.replaceFirst(RegExp(r'^[杯个份瓶袋本张只件盒包双斤串碗盘碟条支根颗把套台部](?=.)'), '');
    if (desc.length > 40) desc = desc.substring(0, 40);

    final categoryId = _guessLedgerCategory(book, desc, kind);
    final categoryName = book.categoryById(categoryId)?.name;
    final mentionedAccs = _accountsInText(book, text);
    final account = mentionedAccs.isNotEmpty
        ? mentionedAccs.last
        : book.defaultAccount;
    if (desc.isEmpty) {
      desc = kind == 'expense'
          ? (categoryName ?? '支出')
          : (categoryName ?? '收入');
    }
    try {
      final tx = kind == 'expense'
          ? book.addExpense(
              description: desc,
              amountMinor: amount,
              categoryId: categoryId,
              accountId: account.id,
              date: date,
              source: 'ai',
            )
          : book.addIncome(
              description: desc,
              amountMinor: amount,
              categoryId: categoryId,
              accountId: account.id,
              date: date,
              source: 'ai',
            );
      final buf = StringBuffer(
        '记好了：${tx.description} · ${formatMinor(tx.amountMinor)}'
        '（${categoryName ?? '未分类'} · ${account.name}）',
      );
      final dayNote = date == book.todayKey
          ? ''
          : '${date.substring(5, 7)} 月 ${date.substring(8, 10)} 日';
      if (dayNote.isNotEmpty) buf.write(' · $dayNote');
      if (kind == 'expense') {
        buf.write('\n${_ledgerDayOverview(book, date)}');
      }
      return buf.toString();
    } catch (e) {
      return ledgerErrorText(e);
    }
  }

  /// 记账后给出一段当天概览：今天记了哪些支出，以及预算内今天还能花多少。
  String _ledgerDayOverview(LedgerBook book, String date) {
    final label = date == book.todayKey ? '今天' : _fullDateLabel(date);
    final txs = book.txs.where((t) => t.isActive && t.date == date).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final expenses = txs.where((t) => t.type == 'expense').toList();
    final refunds = txs.where((t) => t.type == 'refund').toList();
    final buf = StringBuffer();
    if (expenses.isEmpty) {
      buf.write('$label还没有记支出。');
    } else {
      final total = expenses.fold<int>(0, (sum, t) => sum + t.amountMinor);
      final refundTotal = refunds.fold<int>(0, (sum, t) => sum + t.amountMinor);
      final shown = expenses.length > 6
          ? expenses.sublist(expenses.length - 6)
          : expenses;
      buf.write('$label支出 ${expenses.length} 笔，共 ${formatMinor(total)}');
      if (refundTotal > 0) buf.write('（退款 ${formatMinor(refundTotal)}）');
      buf.writeln('：');
      for (final t in shown) {
        final cat = book.categoryById(t.categoryId)?.name;
        buf.writeln(
          '· ${t.description} ${formatMinor(t.amountMinor)}${cat == null ? '' : '（$cat）'}',
        );
      }
      if (expenses.length > shown.length) {
        buf.writeln('（只列了最近 ${shown.length} 笔）');
      }
    }
    if (date == book.todayKey) {
      final ov = book.overviewForToday();
      if (ov != null) {
        final rem = ov.day.remainingMinor;
        if (rem < 0) {
          buf.write('今天还能花 ${formatMinor(rem)}（已超出 ${formatMinor(-rem)}）');
        } else {
          buf.write(
            '今天还能花 ${formatMinor(rem)}（额度 ${formatMinor(ov.day.plannedMinor)}，'
            '已花 ${formatMinor(ov.day.actualExpenseMinor)}）',
          );
        }
      }
    }
    return buf.toString().trimRight();
  }

  /* ---------------- 任务 / 专注概览 ---------------- */

  int _focusMinutes(FocusSession s) {
    if (!s.running) return s.min;
    if (s.min > 0) return s.min;
    final ms = DateTime.now().millisecondsSinceEpoch - s.startAt;
    return ms <= 0 ? 0 : ms ~/ 60000;
  }

  String _focusSessionLine(FocusSession s) {
    final mins = _focusMinutes(s);
    final dur = mins <= 0 ? '不到 1 分钟' : '$mins 分钟';
    final span = s.running ? '${s.start} 开始（进行中）' : '${s.start}–${s.end ?? ''}';
    return '专注 $dur，$span';
  }

  String _focusSessionContextLine(FocusSession s) {
    final base = '- ${s.title}：${_focusSessionLine(s)}';
    final answers = s.checkIns
        .map((c) => (c['a'] ?? '').toString().trim())
        .where((a) => a.isNotEmpty)
        .toList();
    if (answers.isEmpty) return base;
    return '$base；查岗回答：${answers.map((a) => '「$a」').join('、')}';
  }

  /// 某次任务相关专注里的查岗回答，写评价时作为参考。
  String _taskCheckInDigest(Task task) {
    final answers = <String>[];
    final list =
        _store.sessions
            .where(
              (s) =>
                  s.taskId == task.id ||
                  (s.taskId == null && s.title == task.title),
            )
            .toList()
          ..sort((a, b) => a.startAt.compareTo(b.startAt));
    for (final s in list) {
      for (final c in s.checkIns) {
        final a = (c['a'] ?? '').toString().trim();
        if (a.isNotEmpty) answers.add(a);
      }
    }
    if (answers.isEmpty) return '';
    final recent = answers.length > 3
        ? answers.sublist(answers.length - 3)
        : answers;
    return recent.map((a) => '「$a」').join('、');
  }

  String _reviewWithCheckIns(Task task, String base) {
    final digest = _taskCheckInDigest(task);
    return digest.isEmpty ? base : '$base\n查岗时你说过：$digest。';
  }

  /// 某一天的安排：任务列表 + 每项任务对应的专注时长/时间段，
  /// 没有挂到任务上的自由专注也会单独列出来。
  String _scheduleOverview(String date, {String? emptyHint}) {
    final store = _store;
    final label = date == store.today ? '今天' : _fullDateLabel(date);
    final tasks =
        store.tasks
            .where((t) => t.date == date && !t.isRepeatDef && !t.dropped)
            .toList()
          ..sort((a, b) {
            if (a.time.isEmpty != b.time.isEmpty) {
              return a.time.isEmpty ? 1 : -1;
            }
            return a.time.compareTo(b.time);
          });
    final sessions = store
        .sessionsOn(date)
        .where((s) => _focusMinutes(s) > 0)
        .toList();
    if (tasks.isEmpty && sessions.isEmpty) {
      return emptyHint ?? '$label还没有排任务。';
    }
    final matched = <String>{};
    final buf = StringBuffer();
    if (tasks.isEmpty) {
      buf.writeln('$label还没有排任务。');
    } else {
      buf.writeln('$label有 ${tasks.length} 项安排：');
      for (final task in tasks) {
        final check = task.done ? '✓' : '○';
        final time = task.time.isEmpty ? '待安排' : task.time;
        buf.write('$check $time  ${task.title}');
        final related = sessions
            .where(
              (s) =>
                  s.taskId == task.id ||
                  (s.taskId == null && s.title == task.title),
            )
            .toList();
        if (related.isNotEmpty) {
          for (final s in related) {
            matched.add(s.id);
          }
          final parts = related.map(_focusSessionLine).join('；');
          final total = related.fold<int>(
            0,
            (sum, s) => sum + _focusMinutes(s),
          );
          buf.write(
            '\n   ↳ $parts${related.length > 1 ? '（共 $total 分钟）' : ''}',
          );
        }
        buf.writeln();
      }
    }
    final loose = sessions.where((s) => !matched.contains(s.id)).toList();
    if (loose.isNotEmpty) {
      buf.writeln('$label专注：');
      for (final s in loose) {
        buf.writeln('· ${s.title}  ${_focusSessionLine(s)}');
      }
    }
    return buf.toString().trimRight();
  }

  bool _looksLikeCategoryCommand(String text) {
    if (!RegExp(r'(分类|类目)').hasMatch(text)) return false;
    if (RegExp(r'(怎么|如何|在哪|哪里|为什么|为啥)').hasMatch(text)) return false;
    return RegExp(
      r'(创建|新建|添加|增加|新增|加一个|加个|加一项|加项|建一个|建个|弄一个|弄个|设一个|设个|来一个|来个)',
    ).hasMatch(text);
  }

  String _cleanCategoryName(String raw) {
    var s = raw.trim();
    s = s.replaceAll(RegExp(r'^[\s:：,，、]+'), '');
    s = s.replaceAll(RegExp(r'[。.!！?？~～]+$'), '');
    s = s.replaceAll(RegExp(r'(?:吧|呀|哦|喔|哈|啦|呗|呢)+$'), '');
    s = s.replaceAll(RegExp(r'''^[「『“"'‘]+|[」』”"'’]+$'''), '');
    s = s.replaceAll(RegExp(r'\s+'), '');
    return s.trim();
  }

  String? _categoryNameFromText(String text) {
    String? raw;
    final quoted = RegExp(
      r'''[「『“"'‘]([^」』”"'’]{1,16})[」』”"'’]''',
    ).firstMatch(text);
    if (quoted != null) raw = quoted.group(1);
    raw ??= RegExp(
      r'(?:叫做?|名字(?:叫做?|是)?|名为)\s*[:：]?\s*(.+)$',
    ).firstMatch(text)?.group(1);
    raw ??= RegExp(
      r'(?:分类|类目)\s*(?:叫做?|名字(?:叫|是)?|为|是)?\s*[:：]?\s*(.+)$',
    ).firstMatch(text)?.group(1);
    raw ??= RegExp(
      r'(?:创建|新建|添加|增加|新增|加|建|弄|设|来)(?:一个|个|一项|项)?\s*(?:新的?)?\s*(?:支出|收入)?\s*(?:分类|类目)?\s*([^\s，,。.!！?？]{1,12}?)\s*(?:支出|收入)?\s*(?:分类|类目)$',
    ).firstMatch(text)?.group(1);
    if (raw == null) return null;
    var name = _cleanCategoryName(raw);
    name = name.replaceFirst(
      RegExp(
        r'^(?:里|中|内|里面|下面)?(?:再)?(?:添加|增加|新增|创建|新建|加|建|弄|设|来)(?:一个|个|一项|项)?(?:新的?)?',
      ),
      '',
    );
    name = name.replaceFirst(RegExp(r'(?:分类|类目)$'), '');
    name = name.replaceFirst(RegExp(r'^(?:分类|类目)'), '');
    name = _cleanCategoryName(name);
    if (name.isEmpty) return null;
    if (RegExp(r'^(?:一个|个|新的?|分类|类目|支出|收入|吧|呀|哦|呢)$').hasMatch(name)) {
      return null;
    }
    return name;
  }

  String _createLedgerCategory(LedgerBook book, String name, String type) {
    final label = type == 'income' ? '收入分类' : '支出分类';
    final clean = name.trim();
    if (clean.isEmpty) {
      return '分类名不能是空的，再告诉我一次？比如「宠物」。';
    }
    if (clean.length > 12) {
      return '分类名短一点，12 字以内哦。';
    }
    if (book.categoriesOf(type).any((c) => c.name == clean)) {
      return '钱袋里已经有「$clean」这个$label了，不用重复建。';
    }
    try {
      final created = book.addCategory(
        name: clean,
        type: type,
        emoji: _categoryEmojiFor(clean, type),
        color: _categoryColorFor(clean, type),
      );
      return '给钱袋加好了$label「${created.name}」${created.emoji}。\n'
          '在「我的 → 钱袋 → 设置 → $label」里能看到，也能继续改图标和颜色；记一笔时就能选它了。';
    } catch (e) {
      return ledgerErrorText(e);
    }
  }

  String _categoryEmojiFor(String name, String type) {
    final rules = <(String, String)>[
      (r'(宠物|猫|狗|主子|毛孩子)', '🐾'),
      (r'(奶茶|咖啡|饮品|饮料)', '🧋'),
      (r'(健身|运动|跑步|瑜伽|游泳)', '🏃'),
      (r'(旅行|旅游|出行|机票|酒店)', '✈️'),
      (r'(美妆|护肤|化妆|美容)', '💄'),
      (r'(游戏|电竞)', '🎮'),
      (r'(书|学习|课程|培训|考试)', '📚'),
      (r'(房租|住房|物业|水电)', '🏠'),
      (r'(医疗|健康|药|看病)', '💊'),
      (r'(人情|礼物|红包|份子)', '🎁'),
      (r'(副业|兼职|外快)', '💼'),
      (r'(工资|薪水|薪资)', '💰'),
    ];
    for (final rule in rules) {
      if (RegExp(rule.$1).hasMatch(name)) return rule.$2;
    }
    return type == 'income' ? '💰' : '🏷️';
  }

  int _categoryColorFor(String name, String type) {
    final palette = type == 'income'
        ? const [0xFF6FA287, 0xFF7BA7BC, 0xFFD98CAE, 0xFFE0B354]
        : const [
            0xFFE8A87C,
            0xFF7BA7BC,
            0xFFD98CAE,
            0xFF9B8EC4,
            0xFFE0B354,
            0xFF8AB98F,
            0xFFC98B8B,
          ];
    var sum = 0;
    for (final c in name.codeUnits) {
      sum += c;
    }
    return palette[sum % palette.length];
  }

  String? _guessLedgerCategory(LedgerBook book, String desc, String kind) {
    final list = book.categoriesOf(kind);
    if (list.isEmpty) return null;
    String? byName(String name) {
      for (final c in list) {
        if (c.name == name) return c.id;
      }
      return null;
    }

    if (kind == 'income') {
      if (RegExp(r'(工资|薪水|薪资|奖金|绩效)').hasMatch(desc)) {
        return byName('劳动收入') ?? list.first.id;
      }
      if (RegExp(r'(红包|礼金|礼物|压岁|生日)').hasMatch(desc)) {
        return byName('礼金收入') ?? list.first.id;
      }
      if (RegExp(r'(补|报销|退)').hasMatch(desc)) {
        return byName('资金补充') ?? byName('其他收入') ?? list.first.id;
      }
      return byName('其他收入') ?? list.first.id;
    }

    final rules = <(String, String)>[
      (
        r'(饭|餐|早|午|晚|夜宵|外卖|咖啡|奶茶|饮料|水果|零食|吃|喝|面|粉|火锅|烧烤|食堂|汉堡|塔斯汀|肯德基|麦当劳|华莱士|披萨|炸鸡|面包|蛋糕|包子|饺子|米线|麻辣烫|串)',
        '餐饮美食',
      ),
      (r'(地铁|公交|打车|滴滴|出租|火车|高铁|机票|车费|油费|停车|单车|交通)', '交通出行'),
      (r'(书|课|学习|考试|培训|教材|文具|报名)', '学习教育'),
      (r'(电影|游戏|娱乐|ktv|唱歌|演出|门票|会员|追剧)', '娱乐休闲'),
      (r'(药|医院|看病|体检|挂号|牙|诊所|保健)', '医疗健康'),
      (r'(洗衣|纸巾|房租|水电|电费|水费|燃气|话费|宽带|理发|家居|日用|生活)', '生活用品'),
      (r'(买|购物|淘宝|京东|拼多多|超市|商场|衣服|鞋|包|快递)', '日常购物'),
    ];
    for (final rule in rules) {
      if (RegExp(rule.$1, caseSensitive: false).hasMatch(desc)) {
        return byName(rule.$2) ?? list.first.id;
      }
    }
    return byName('其他') ?? list.first.id;
  }

  Future<({String text, String? taskId})?> _handleLocal(String raw) async {
    final text = raw.trim();
    if (_pendingDelete != null) {
      final task = _pendingDelete!;
      _pendingDelete = null;
      if (_isYes(text)) {
        _store.deleteTask(task);
        return (text: '删掉「${task.title}」了。本猫记好了。', taskId: null);
      }
      if (_isNo(text)) return (text: '好，先留着它。', taskId: null);
      _pendingDelete = task;
      return (text: '回我“确定删除”或“先留着”就好。', taskId: null);
    }
    if (_pendingMemoryDelete != null) {
      final m = _pendingMemoryDelete!;
      final yes = RegExp(
        r'^\s*(?:忘掉|忘记|确定|确定删除|确定忘掉|删|删除|删掉|好|是|对|确认|嗯)[。！! ]*$',
      ).hasMatch(text);
      final no = RegExp(r'(先留着|不要|不忘|不删|取消|算了|保留)').hasMatch(text);
      if (yes) {
        _pendingMemoryDelete = null;
        _store.deleteMemory(m);
        return (text: '好，忘掉这一条了。', taskId: null);
      }
      if (no) {
        _pendingMemoryDelete = null;
        return (text: '好，先留着它。', taskId: null);
      }
      _pendingMemoryDelete = null;
    }
    if (_pendingLedgerVoid != null) {
      final tx = _pendingLedgerVoid!;
      final yes = RegExp(
        r'^\s*(?:确定撤销|确定删除|确定|撤销|删掉|删除|删吧|删|好|是|对|确认|嗯)[。！! ]*$',
      ).hasMatch(text);
      final no = RegExp(r'(先留着|不要|不撤销|不删|取消|算了|保留)').hasMatch(text);
      if (yes) {
        _pendingLedgerVoid = null;
        try {
          _store.ledger.voidTransaction(tx);
          return (
            text:
                '撤销好了：${tx.typeLabel}「${tx.description}」${formatMinor(tx.amountMinor)}。记录还留着痕迹，但不再算进余额和预算。',
            taskId: null,
          );
        } catch (e) {
          return (text: ledgerErrorText(e), taskId: null);
        }
      }
      if (no) {
        _pendingLedgerVoid = null;
        return (text: '好，先留着这笔。', taskId: null);
      }
      _pendingLedgerVoid = null;
    }
    if (_pendingLedger != null) {
      final pendingReply = _resolvePendingLedger(text);
      if (pendingReply != null) return pendingReply;
    }
    final finishReply = _handleFinishFollowUp(text);
    if (finishReply != null) return (text: finishReply, taskId: null);

    final diary = RegExp(
      r'^\s*日记\s*[:：]\s*(.+)$',
      dotAll: true,
    ).firstMatch(text);
    if (diary != null) {
      _store.addLifeRecord(kind: 'diary', content: diary.group(1)!);
      return (text: '写下来了。今天的感受有地方安放了。', taskId: null);
    }
    final memo = RegExp(
      r'^\s*(?:碎碎念|记一下|记一条)\s*[:：]\s*(.+)$',
      dotAll: true,
    ).firstMatch(text);
    if (memo != null) {
      _store.addLifeRecord(kind: 'memo', content: memo.group(1)!);
      return (text: '记下这点小念头了。以后也可以用 #标签 开头，方便找回来。', taskId: null);
    }
    final hashMemo = RegExp(
      r'^\s*#([^\s#]+)\s+(.+)$',
      dotAll: true,
    ).firstMatch(text);
    if (hashMemo != null) {
      _store.addLifeRecord(kind: 'memo', content: text);
      return (text: '收到，帮你放进碎碎念里了。', taskId: null);
    }

    final memoryReply = _handleMemoryLocal(text);
    if (memoryReply != null) return (text: memoryReply, taskId: null);

    final ledgerReply = _handleLedgerLocal(text);
    if (ledgerReply != null) return (text: ledgerReply, taskId: null);

    final goalReply = _handleGoalLocal(text);
    if (goalReply != null) return (text: goalReply, taskId: null);

    final splitTarget = _splitRequest(text);
    if (splitTarget != null) {
      Task? task;
      final target = splitTarget.trim();
      if (target.isEmpty ||
          target == '它' ||
          target == '这个' ||
          target == '这件' ||
          target == '最近那件') {
        final open = _store.openTasks;
        task = _lastTaskId == null ? null : _store.byId(_lastTaskId);
        if (task == null || !task.isOpen || task.isRepeatDef) {
          task = open.isEmpty ? null : open.first;
        }
      } else {
        task =
            _store.findTaskByText(target, openOnly: false) ??
            _findTask(target, openOnly: false);
      }
      if (task == null) {
        return (
          text:
              '本猫没找到「${target.isEmpty ? '要做的那件事' : target}」。'
              '告诉我任务名，或者先建一件？',
          taskId: null,
        );
      }
      _lastTaskId = task.id;
      if (task.steps.isNotEmpty) {
        final rows = [
          for (var i = 0; i < task.steps.length; i++)
            '${i + 1}. ${task.steps[i]}',
        ].join('\n');
        return (
          text:
              '「${task.title}」已经拆成 ${task.steps.length} 步啦：\n$rows\n'
              '想换掉的话，到任务详情里点「编辑任务」重拆。',
          taskId: task.id,
        );
      }
      final steps = suggestSteps(task.title);
      _store.updateTask(task, steps: steps);
      final rows = [
        for (var i = 0; i < steps.length; i++) '${i + 1}. ${steps[i]}',
      ].join('\n');
      return (
        text:
            '好，把「${task.title}」拆成 ${steps.length} 步：\n$rows\n'
            '先做第一步就行，做完在任务里点一下。',
        taskId: task.id,
      );
    }

    if (RegExp(
      r'(专注|计时).*(多久|多长时间|多长|记录|情况|统计|几次|什么时候|时间段)'
      r'|(今天|今日).*(专注|计时).*(了吗|多少|没|记录|情况)',
    ).hasMatch(text)) {
      return (
        text: _scheduleOverview(
          _store.today,
          emptyHint: '今天还没有专注记录。想开始的话，说「开始专注」就行。',
        ),
        taskId: null,
      );
    }

    if (_isScheduleQuery(text)) {
      return (
        text: _scheduleOverview(
          _store.today,
          emptyHint: '今天还没有排任务。要不要直接告诉本猫一件要做的事？',
        ),
        taskId: null,
      );
    }

    final deleteRequest = _deleteTarget(text);
    if (deleteRequest != null) {
      final task = _findTask(deleteRequest, openOnly: false);
      if (task == null) {
        return (text: '本猫没找到「$deleteRequest」。要不要说一下任务名？', taskId: null);
      }
      _pendingDelete = task;
      return (
        text: '要删除「${task.title}」吗？这件事删掉后不会进任务列表。回我“确定删除”或“先留着”。',
        taskId: null,
      );
    }

    final edit = _editRequest(text);
    if (edit != null) {
      final task = _findTask(edit.target, openOnly: false);
      if (task == null) {
        return (text: '本猫没找到「${edit.target}」。你可以把任务名再说完整一点。', taskId: null);
      }
      if (edit.time != null || edit.date != null) {
        _store.updateTask(task, time: edit.time, date: edit.date);
        return (
          text:
              '把「${task.title}」的安排改好了。${task.time.isEmpty ? '这项没有具体时间，不会按时提醒。' : '现在是 ${task.date} ${task.time}。'}',
          taskId: task.id,
        );
      }
      _store.updateTask(task, title: edit.newTitle);
      return (text: '名字改好啦：${task.title}', taskId: task.id);
    }

    if (_looksLikeCompletion(text)) {
      final task = _findTask(text, openOnly: false);
      if (task == null) return (text: '本猫没找到要勾掉的那件事。告诉我任务名就行。', taskId: null);
      if (task.done) {
        return (text: '这件「${task.title}」已经记成完成啦，给你留个小爪印。', taskId: task.id);
      }
      if (_store.active?.taskId == task.id) {
        _store.endFocus(completed: true, grace: true);
      }
      final verdict = _store.finishTask(task);
      final mins = task.focusMin;
      if (mins <= 0) {
        return (text: '好哒，我给「${task.title}」打勾啦。没计时也算完成。', taskId: task.id);
      }
      _pendingFinish = task;
      _finishMinutes = mins;
      _finishDistracted = false;
      if (mins < 20) {
        _finishStage = 'quick';
      } else {
        _finishStage = 'slip';
      }
      final digest = _taskCheckInDigest(task);
      final checkInLine = digest.isEmpty ? '' : '\n本猫查岗时你说过：$digest。';
      return (
        text: mins < 20
            ? '${verdict.say}\n「${task.title}」已经给你记下啦。$checkInLine\n小声问一句：有没有溜号？'
            : '${verdict.say}$checkInLine\n小声问一句：有没有溜号？',
        taskId: task.id,
      );
    }

    if (_isStartFocus(text)) {
      final task = _findTask(text, openOnly: true);
      if (task == null && _store.openTasks.isEmpty) {
        widget.onFocus(null);
        return (text: '好呀，本猫陪你专注一段。', taskId: null);
      }
      final target = task ?? _recentOpenTask();
      if (target == null) return (text: '先告诉本猫这段时间要做什么吧。', taskId: null);
      _lastTaskId = target.id;
      widget.onFocus(target);
      return (
        text: '真是个棒棒的人类，本猫陪你做「${target.title}」。先从最小的一步开始吧。',
        taskId: target.id,
      );
    }

    final parsed = _parseTask(text);
    if (parsed != null) {
      final task = _store.addTask(
        title: parsed.title,
        date: parsed.date,
        time: parsed.time,
        tag: _guessTag(parsed.title),
        steps: suggestSteps(parsed.title),
      );
      _lastTaskId = task.id;
      final head =
          '好啦！我把「${task.title}」记进日程了。${task.time.isEmpty ? '' : '\n${task.date} · ${task.time}'}\n'
          '本猫顺手拆成了 ${task.steps.length} 步，先做第一步就行。';
      final hasFocus = _store
          .sessionsOn(task.date)
          .any((s) => _focusMinutes(s) > 0);
      if (!hasFocus) {
        return (text: '$head\n\n准备好开干了吗？想现在开始就说「开始专注」。', taskId: task.id);
      }
      final overview = _scheduleOverview(task.date);
      return (
        text: '$head\n\n$overview\n\n准备好开干了吗？想现在开始就说「开始专注」。',
        taskId: task.id,
      );
    }

    return null;
  }

  String? _handleFinishFollowUp(String text) {
    final task = _pendingFinish;
    final stage = _finishStage;
    if (task == null || stage == null) return null;
    if (stage == 'quick') {
      final distracted = _slipAnswer(text);
      if (distracted == null) return '本猫是在问有没有溜号啦～回“有”或“没有”就行。';
      _finishDistracted = distracted;
      _store.updateTask(
        task,
        review: _reviewWithCheckIns(task, distracted ? '溜号了，扣一分。' : '棒棒哒！'),
      );
      _pendingFinish = null;
      _finishStage = null;
      return distracted
          ? '哼哼哼，被本猫发现啦。不过题目不难也算本事，完成就很棒。'
          : '好哒，那本猫给你记下了。完成就很棒，棒棒哒！';
    }
    if (stage == 'slip') {
      final distracted = _slipAnswer(text);
      if (distracted == null) return '老实告诉猫嘛～有没有溜号？回“有”或“没有”就好。';
      _finishDistracted = distracted;
      _store.updateTask(
        task,
        review: _reviewWithCheckIns(task, distracted ? '溜号了，扣一分。' : '非常不错'),
      );
      _finishStage = 'feeling';
      return '${distracted ? '哼哼哼~不过完成任务就很棒了。' : '棒棒哒！'}感觉怎么样，累不累？';
    }
    if (stage == 'feeling') {
      final tired = RegExp(r'(累|疲惫|困|想休息|休息一下)').hasMatch(text);
      if (tired) {
        final review = _finishDistracted
            ? '溜号了，不过能完成还是很棒啦，快休息吧。'
            : (_finishMinutes >= 60 ? '恐怖如斯的专注力，快休息吧。' : '专注了一段时间，辛苦啦，休息一下吧。');
        _store.updateTask(
          task,
          note: '任务完成，但人累了',
          review: _reviewWithCheckIns(task, review),
        );
      } else {
        _store.updateTask(
          task,
          note: '',
          review: _reviewWithCheckIns(
            task,
            _finishDistracted ? '溜号了，扣一分。' : '非常不错',
          ),
        );
      }
      final rest = (_finishMinutes * .2).round().clamp(1, 60);
      _pendingFinish = null;
      _finishStage = null;
      return tired
          ? '那就歇一会儿吧。本猫 $rest 分钟后来找你，先喝口水、伸个懒腰。'
          : '好哒，状态还不错就慢慢来，不用一下子做很多。';
    }
    return null;
  }

  bool? _slipAnswer(String text) {
    if (RegExp(r'(没有|没溜号|没分心|没走神|没骗猫|不难|没有啦)').hasMatch(text)) {
      return false;
    }
    if (RegExp(r'(溜号|分心|走神|有一点|有的|骗猫)').hasMatch(text) ||
        RegExp(r'^\s*(有|嗯|是的)[。！!？? ]*$').hasMatch(text)) {
      return true;
    }
    return null;
  }

  bool _isYes(String text) =>
      RegExp(r'^\s*(确定删除|确定|删吧|删除|好|是|对|确认|嗯)[。！! ]*$').hasMatch(text);

  bool _isNo(String text) => RegExp(r'(先留着|不要删|不删|取消|算了|保留)').hasMatch(text);

  bool _isStartFocus(String text) =>
      RegExp(r'^\s*(开始|开始吧|开始专注|开计时|专注一下|陪我专注)[。！! ]*$').hasMatch(text);

  bool _isScheduleQuery(String text) =>
      RegExp(
        r'^(今天|明天|后天)?\s*(日程|安排|任务)(是什么|有哪些|列表)?[吗呢？?。 ]*$',
      ).hasMatch(text) ||
      RegExp(r'(今天|明天).*(日程|安排)').hasMatch(text);

  bool _looksLikeCompletion(String text) =>
      RegExp(r'(完成了|做完了|搞定了|做好了|办好了|已完成|完成任务)').hasMatch(text) ||
      RegExp(r'^\s*(完成|做完|搞定)[。！! ]*$').hasMatch(text);

  String? _deleteTarget(String text) {
    final match = RegExp(
      r'^\s*(?:帮我)?(?:删掉|删除|移除|取消)(?:任务)?\s*(.+?)\s*[。！!]*$',
    ).firstMatch(text);
    if (match == null) return null;
    final target = match.group(1)!.trim();
    return target == '它' || target == '这个' ? _lastTaskTitle() : target;
  }

  ({String target, String? newTitle, String? time, String? date})? _editRequest(
    String text,
  ) {
    // 截止日期属于「目标」，不能当成任务安排来改。
    if (RegExp(r'(截止日期|截止时间|截止日|到期日|到期时间|结束这个目标)').hasMatch(text)) {
      return null;
    }
    final match = RegExp(
      r'^\s*(?:把)?(.+?)(改到|推迟到|改成|改为|改名为|改名成)(.+?)\s*[。！!]*$',
    ).firstMatch(text);
    if (match == null) return null;
    var target = match.group(1)!.trim();
    target = target.replaceFirst(RegExp(r'^(?:任务)?'), '').trim();
    final replacement = match.group(3)!.trim();
    final parsed = _parseDateAndTime(replacement);
    if (parsed.time != null || parsed.date != null) {
      return (
        target: target,
        newTitle: null,
        time: parsed.time,
        date: parsed.date,
      );
    }
    return (target: target, newTitle: replacement, time: null, date: null);
  }

  /// 识别「帮我拆一下」「把写论文拆一下」「帮我拆一下写论文」。
  /// 返回 null 表示不是拆步骤；返回空串表示拆当前/最近那件事。
  String? _splitRequest(String raw) {
    var text = raw.trim();
    if (!text.contains('拆')) return null;
    text = text.replaceFirst(RegExp(r'^(?:请|麻烦|帮我)\s*'), '');
    // 「拆一下写论文」
    final after = RegExp(
      r'^拆(?:一下|成几步|步骤|解一下|解)\s*(.*?)[。！!？? ]*$',
    ).firstMatch(text);
    if (after != null) {
      final target = after
          .group(1)!
          .trim()
          .replaceFirst(RegExp(r'^把'), '')
          .replaceFirst(RegExp(r'[吧呗]$'), '')
          .trim();
      return target;
    }
    // 「把写论文拆一下」/「写论文拆成几步」
    final before = RegExp(
      r'^(?:把)?(.+?)\s*拆(?:一下|成几步|步骤|解一下|解)[。！!？? ]*$',
    ).firstMatch(text);
    if (before != null) {
      return before.group(1)!.trim();
    }
    return null;
  }

  Task? _findTask(String text, {required bool openOnly}) {
    final cleaned = text
        .replaceAll(
          RegExp(
            r'(帮我|请|把|任务|日程|完成了|做完了|搞定了|做好了|办好了|已完成|完成|做完|搞定|了|吧|一下|现在|开始专注|开始|专注)',
          ),
          ' ',
        )
        .replaceAll(RegExp(r'[，。！？、,.!?]'), ' ')
        .trim();
    final found = _store.findTaskByText(cleaned, openOnly: openOnly);
    if (found != null) return found;
    if (_lastTaskId != null) {
      final recent = _store.byId(_lastTaskId);
      if (recent != null && (!openOnly || recent.isOpen)) return recent;
    }
    return openOnly ? _recentOpenTask() : null;
  }

  Task? _recentOpenTask() {
    for (final task in _store.tasks.reversed) {
      if (task.isOpen && !task.isRepeatDef) return task;
    }
    return null;
  }

  String _lastTaskTitle() => _store.byId(_lastTaskId)?.title ?? '最近那件事';

  _ParsedTask? _parseTask(String text) {
    final hasCommand = RegExp(
      r'^\s*(?:帮我)?(?:添加|新建|创建|安排|记下|记一下|加上|加个|新增)(?:一个|一条)?(?:任务|日程)?\s*',
    ).hasMatch(text);
    final timeMatch = _timePattern.firstMatch(text);
    final hasTime =
        timeMatch != null &&
        (timeMatch.group(3) != null || timeMatch.group(4) != null);
    final dateWords = RegExp(
      r'(今天|明天|后天|大后天|下周[一二三四五六日天]|下星期[一二三四五六日天]|\d{1,2}月\d{1,2}[日号])',
    );
    final hasDate = dateWords.hasMatch(text);
    if (!hasCommand && !hasTime && !hasDate) return null;
    // 目标是长期方向，不是日程任务。带「目标」的新建/查询/截止日期交给目标指令处理。
    if (RegExp(r'目标').hasMatch(text) &&
        RegExp(
          r'(添加|新建|创建|设|定|立|增加|加|我的|看看|查查|列出|有哪些|进度|截止|到期|结束)',
        ).hasMatch(text)) {
      return null;
    }
    // 花钱 / 记账类的话不要被当成任务（比如「今天买了 13 的塔斯汀」）
    if (RegExp(r'(花了|花掉|付了|付款|消费|买了)').hasMatch(text) ||
        (RegExp(r'(记账|记一笔|支出|收入|退款|转账|余额|红包|工资)').hasMatch(text) &&
            RegExp(r'\d').hasMatch(text))) {
      return null;
    }
    if (RegExp(r'[?？]\s*$|吗[。！! ]*$').hasMatch(text)) return null;
    if (!hasCommand && !hasTime) {
      // 只有日期、没有时间或指令时，要有「要做某件事」的意思才建任务
      if (RegExp(
        r'^(?:我)?(?:今天|明天|后天)?\s*(?:好|很|真|太|有点|超|巨)?(?:累|困|开心|高兴|难过|烦|无聊|饿|饱|冷|热|难受|焦虑|紧张|舒服|爽|崩溃|emo)',
      ).hasMatch(text)) {
        return null;
      }
      final plan = RegExp(
        r'(要|得|需要|准备|计划|打算|记得|别忘|提醒|安排|去|见|开会|上课|考试|交|写|做|复习|预习|打卡|运动|跑步|健身|看书|读完|完成|处理|预约|面试|体检|值班|接|送|取|拿|买)',
      );
      if (!plan.hasMatch(text)) return null;
    }

    var title = text.replaceFirst(
      RegExp(
        r'^\s*(?:帮我)?(?:添加|新建|创建|安排|记下|记一下|加上|加个|新增)(?:一个|一条)?(?:任务|日程)?\s*',
      ),
      '',
    );
    title = title.replaceAll(dateWords, ' ');
    final timeRange = RegExp(
      r'(?:上午|下午|晚上)?\s*\d{1,2}(?::\d{2}|点(?:半|\d{1,2}分?)?)\s*(?:-|–|到|至)\s*(?:上午|下午|晚上)?\s*\d{1,2}(?::\d{2}|点(?:半|\d{1,2}分?)?)',
    );
    if (timeRange.hasMatch(title)) {
      title = title.replaceAll(timeRange, ' ');
    } else if (timeMatch != null && hasTime) {
      title = title.replaceFirst(timeMatch.group(0)!, ' ');
    }
    title = title
        .replaceAll(RegExp(r'(提醒我|到点提醒|记得提醒|安排在|安排到)'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[：:，,、\- ]+|[，,。！？!?\- ]+$'), '')
        .trim();
    title = title.replaceFirst(RegExp(r'^(?:要|想要|准备|计划去)\s*'), '');
    if (title.isEmpty) {
      title = text
          .replaceFirst(
            RegExp(
              r'^\s*(?:帮我)?(?:添加|新建|创建|安排|记下|记一下|加上|加个|新增)(?:一个|一条)?(?:任务|日程)?\s*',
            ),
            '',
          )
          .trim();
    }
    if (title.isEmpty) return null;
    final parsed = _parseDateAndTime(text);
    return _ParsedTask(
      title: title,
      date: parsed.date ?? _store.today,
      time: parsed.time,
    );
  }

  static final _timePattern = RegExp(
    r'(上午|早上|清晨|中午|下午|晚上)?\s*(\d{1,2})(?::(\d{2})|(点|时)(半|(\d{1,2})分?)?)',
  );

  ({String? date, String? time}) _parseDateAndTime(String text) {
    final now = DateTime.now();
    DateTime? day;
    if (text.contains('大后天')) {
      day = now.add(const Duration(days: 3));
    } else if (text.contains('后天')) {
      day = now.add(const Duration(days: 2));
    } else if (text.contains('明天')) {
      day = now.add(const Duration(days: 1));
    } else if (text.contains('今天')) {
      day = now;
    } else {
      final week = RegExp(r'下周([一二三四五六日天])|下星期([一二三四五六日天])').firstMatch(text);
      if (week != null) {
        const weekdays = {
          '一': 0,
          '二': 1,
          '三': 2,
          '四': 3,
          '五': 4,
          '六': 5,
          '日': 6,
          '天': 6,
        };
        final label = week.group(1) ?? week.group(2)!;
        day = startOfWeek(now).add(Duration(days: 7 + weekdays[label]!));
      } else {
        final absolute = RegExp(r'(\d{1,2})月(\d{1,2})[日号]').firstMatch(text);
        if (absolute != null) {
          var year = now.year;
          day = DateTime(
            year,
            int.parse(absolute.group(1)!),
            int.parse(absolute.group(2)!),
          );
          if (day.isBefore(DateTime(now.year, now.month, now.day))) {
            day = DateTime(++year, day.month, day.day);
          }
        }
      }
    }

    String? time;
    final match = _timePattern.firstMatch(text);
    if (match != null && (match.group(3) != null || match.group(4) != null)) {
      var hour = int.tryParse(match.group(2)!) ?? 0;
      final period = match.group(1);
      var minute = 0;
      if (match.group(3) != null) {
        minute = int.tryParse(match.group(3)!) ?? 0;
      } else if (match.group(5) == '半') {
        minute = 30;
      } else if (match.group(6) != null) {
        minute = int.tryParse(match.group(6)!) ?? 0;
      }
      if ((period == '下午' || period == '晚上' || period == '中午') && hour < 12) {
        hour += 12;
      } else if ((period == '上午' || period == '早上' || period == '清晨') &&
          hour == 12) {
        hour = 0;
      }
      if (hour < 24 && minute < 60) time = '${pad2(hour)}:${pad2(minute)}';
    }
    return (date: day == null ? null : dayKey(day), time: time);
  }

  String _guessTag(String title) {
    if (RegExp(r'(学习|读书|阅读|复习|考试|背|练习|英语|数学|题)').hasMatch(title)) {
      return '学习';
    }
    if (RegExp(r'(买|洗|收拾|做饭|吃饭|运动|跑步|遛|家里|生活)').hasMatch(title)) {
      return '生活';
    }
    return '工作';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_store, AiSettings.I]),
      builder: (context, _) => _buildChat(context),
    );
  }

  Widget _buildChat(BuildContext context) {
    final aiReady = AiSettings.I.ready;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 14, 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: YC.catBorder, width: 2),
                    color: YC.cream,
                    boxShadow: YC.shadowSoft,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset(
                      catFace,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '橘岁满',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: .3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        aiReady ? '本猫在呢，今天想做什么？' : '本地任务可用 · AI 对话待配置',
                        style: TextStyle(fontSize: 10.5, color: YC.ink3),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '模型设置',
                  onPressed: () => openCatSettings(context),
                  icon: Icon(Icons.tune_rounded, size: 20, color: YC.ink2),
                ),
                PopupMenuButton<String>(
                  tooltip: '更多',
                  onSelected: (value) {
                    if (value == 'clear') _clearHistory();
                    if (value == 'data') openDataPage(context, _store);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'data', child: Text('查看本地数据')),
                    PopupMenuItem(value: 'clear', child: Text('清空聊天记录')),
                  ],
                  child: Icon(Icons.more_horiz_rounded, color: YC.ink2),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: YC.line),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
              itemCount:
                  (_messages.isEmpty ? 1 : 0) +
                  _messages.length +
                  (_sending ? 1 : 0),
              itemBuilder: (context, index) {
                if (_messages.isEmpty) {
                  return _Welcome(onPick: (text) => _send(text));
                }
                if (_sending && index == _messages.length) {
                  return const _TypingBubble();
                }
                final message = _messages[index];
                final taskId = message['taskId']?.toString();
                final stickerName = message['kind'] == 'sticker'
                    ? message['sticker']?.toString()
                    : null;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _MessageBubble(
                      text: message['content'] as String,
                      user: message['role'] == 'user',
                      sticker: stickerName,
                    ),
                    if (taskId != null && _store.byId(taskId) != null)
                      _ChatTaskCard(
                        task: _store.byId(taskId)!,
                        onFocus: widget.onFocus,
                        onDone: () {
                          final task = _store.byId(taskId);
                          if (task == null || task.done) return;
                          final v = _store.finishTask(task);
                          _append('assistant', v.say, taskId: task.id);
                        },
                      ),
                  ],
                );
              },
            ),
          ),
          if (_quickReplies.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final label in _quickReplies)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: _sending ? null : () => _send(label),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: YC.card,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: YC.catBorder),
                              boxShadow: YC.shadowSoft,
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: YC.sageDeep,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (_showStickers)
            _StickerPanel(
              onPick: _sendSticker,
              onClose: () => setState(() => _showStickers = false),
            ),
          _Composer(
            controller: _input,
            sending: _sending,
            stickerOpen: _showStickers,
            onSticker: _toggleStickers,
            onSend: _send,
          ),
        ],
      ),
    );
  }

  Future<void> _clearHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: YC.cream2,
        title: const Text('清空聊天记录？', style: TextStyle(fontSize: 16)),
        content: Text(
          '只会清除本机对话，不会删除日程、专注记录或生活记录。',
          style: TextStyle(fontSize: 12, color: YC.ink2),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('清空', style: TextStyle(color: YC.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _messages.clear();
      _lastTaskId = null;
      _zipCount = 0;
    });
    _updatePendingLedger(null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
    await _persistZipCount();
  }
}

/// 含糊的记账表达（“我有 100 块”）留下的待确认状态，下一句继续补全。
class _PendingLedger {
  _PendingLedger({
    required this.amountMinor,
    this.stage = 'clarify',
    this.accountId,
    this.desc = '',
  });

  final int amountMinor;

  /// clarify 还没定收入还是调余额；income_account / balance_account 只差账户
  final String stage;
  final String? accountId;
  final String desc;

  Map<String, dynamic> toJson() => {
    'amountMinor': amountMinor,
    'stage': stage,
    if (accountId != null) 'accountId': accountId,
    'desc': desc,
  };

  static _PendingLedger? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final amount = raw['amountMinor'];
    if (amount is! int || amount <= 0) return null;
    return _PendingLedger(
      amountMinor: amount,
      stage: (raw['stage'] ?? 'clarify').toString(),
      accountId: raw['accountId']?.toString(),
      desc: (raw['desc'] ?? '').toString(),
    );
  }
}

class _ParsedTask {
  const _ParsedTask({required this.title, required this.date, this.time});

  final String title;
  final String date;
  final String? time;
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 24),
      Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          color: YC.sageTint,
          borderRadius: BorderRadius.circular(26),
          boxShadow: YC.shadowSoft,
        ),
        padding: const EdgeInsets.all(7),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Image.asset(sticker('wave'), fit: BoxFit.contain),
        ),
      ),
      const SizedBox(height: 14),
      const Text(
        '喵～人类你好，我是橘岁满。',
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 7),
      Text(
        '想安排事情、开始专注，或者记下心情，直接告诉本猫就好。',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11.5, color: YC.ink3, height: 1.7),
      ),
      const SizedBox(height: 21),
      Align(
        alignment: Alignment.centerLeft,
        child: Text(
          '试着这样说',
          style: TextStyle(fontSize: 10.5, color: YC.ink3, letterSpacing: .4),
        ),
      ),
      const SizedBox(height: 8),
      _Suggestion(text: '明天下午3点开会', onTap: () => onPick('明天下午3点开会')),
      _Suggestion(text: '创建软件工程选择题', onTap: () => onPick('创建软件工程选择题')),
      _Suggestion(text: '日记：今天终于开始写报告了', onTap: () => onPick('日记：今天终于开始写报告了')),
      _Suggestion(text: '今天日程', onTap: () => onPick('今天日程')),
    ],
  );
}

class _Suggestion extends StatelessWidget {
  const _Suggestion({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: YC.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: YC.line),
        ),
        child: Row(
          children: [
            Icon(Icons.arrow_outward_rounded, size: 14, color: YC.sageDeep),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 11.5, color: YC.ink2),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.text, required this.user, this.sticker});

  final String text;
  final bool user;
  final String? sticker;

  @override
  Widget build(BuildContext context) {
    if (sticker != null) return _StickerBubble(name: sticker!);
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .82,
        ),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: user ? YC.sageSoft : YC.card,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(17),
            topRight: const Radius.circular(17),
            bottomLeft: Radius.circular(user ? 17 : 5),
            bottomRight: Radius.circular(user ? 5 : 17),
          ),
          border: Border.all(color: YC.line),
          boxShadow: YC.shadowSoft,
        ),
        child: Text(
          text,
          style: TextStyle(fontSize: 13, color: YC.ink, height: 1.65),
        ),
      ),
    );
  }
}

class _StickerBubble extends StatelessWidget {
  const _StickerBubble({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final label = stickerLabel(name);
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Image.asset(
                catFace,
                width: 26,
                height: 26,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => Container(
                  width: 26,
                  height: 26,
                  color: YC.sageSoft,
                  child: Icon(Icons.pets_rounded, size: 14, color: YC.sageDeep),
                ),
              ),
            ),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
              decoration: BoxDecoration(
                color: YC.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: YC.line),
                boxShadow: YC.shadowSoft,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    sticker(name),
                    width: 112,
                    height: 112,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => SizedBox(
                      width: 112,
                      height: 112,
                      child: Center(
                        child: Icon(
                          Icons.pets_rounded,
                          size: 34,
                          color: YC.sage,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(label, style: TextStyle(fontSize: 9.5, color: YC.ink3)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StickerPanel extends StatelessWidget {
  const _StickerPanel({required this.onPick, required this.onClose});

  final ValueChanged<String> onPick;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: YC.cream,
        border: Border(top: BorderSide(color: YC.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                '戳一张 · 橘岁满回你 15 张表情之一',
                style: TextStyle(
                  fontSize: 10,
                  color: YC.ink3,
                  letterSpacing: .6,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: onClose,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: YC.ink3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          GridView.count(
            crossAxisCount: 8,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 2,
            crossAxisSpacing: 2,
            childAspectRatio: .78,
            children: [
              for (final name in stickerOrder)
                GestureDetector(
                  onTap: () => onPick(name),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(3, 4, 3, 2),
                    decoration: BoxDecoration(
                      color: YC.card,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: YC.line),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: Image.asset(
                            sticker(name),
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.pets_rounded,
                              size: 18,
                              color: YC.sage,
                            ),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          stickerLabel(name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 7.5, color: YC.ink3),
                        ),
                      ],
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

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: YC.line),
      ),
      child: SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2, color: YC.sage),
      ),
    ),
  );
}

class _ChatTaskCard extends StatelessWidget {
  const _ChatTaskCard({
    required this.task,
    required this.onFocus,
    required this.onDone,
  });

  final Task task;
  final void Function(Task?) onFocus;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 14, right: 12, bottom: 14),
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: YC.cream2,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: YC.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.event_note_rounded, size: 17, color: YC.sageDeep),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                '已记进日程',
                style: TextStyle(fontSize: 10.5, color: YC.sageDeep),
              ),
            ),
            if (task.done)
              Pill('已完成', color: YC.sageDeep, background: YC.sageSoft),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          task.title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          '${task.date.isEmpty ? '待定日期' : task.date} · ${task.time.isEmpty ? '待安排时间' : task.time} · ${task.tag}',
          style: TextStyle(fontSize: 10.5, color: YC.ink3),
        ),
        if (task.steps.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (var i = 0; i < task.steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 17,
                    height: 17,
                    margin: const EdgeInsets.only(top: 1),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: YC.sageSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: 9.5,
                        color: YC.sageDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      task.steps[i],
                      style: TextStyle(
                        fontSize: 11.5,
                        color: YC.ink2,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (task.note.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(task.note, style: TextStyle(fontSize: 10.5, color: YC.ink2)),
        ],
        if (!task.done) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ActionButton(
                  label: '开始专注',
                  icon: Icons.play_arrow_rounded,
                  onTap: () => onFocus(task),
                  primary: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionButton(
                  label: '标记完成',
                  icon: Icons.check_rounded,
                  onTap: onDone,
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
      decoration: BoxDecoration(
        color: primary ? YC.sageDeep : YC.card,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: primary ? YC.sageDeep : YC.line),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: primary ? Colors.white : YC.ink2),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: primary ? Colors.white : YC.ink2,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.sending,
    required this.stickerOpen,
    required this.onSticker,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final bool stickerOpen;
  final VoidCallback onSticker;
  final Future<void> Function([String?]) onSend;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      10,
      9,
      10,
      9 + MediaQuery.paddingOf(context).bottom,
    ),
    decoration: BoxDecoration(
      color: YC.barBg,
      border: Border(top: BorderSide(color: YC.line)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        GestureDetector(
          onTap: onSticker,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 39,
            height: 39,
            margin: const EdgeInsets.only(bottom: 2),
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: stickerOpen ? YC.sageTint : YC.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: stickerOpen ? YC.sage : YC.line),
              boxShadow: YC.shadowSoft,
            ),
            child: Image.asset(
              sticker('paw'),
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) =>
                  Icon(Icons.pets_rounded, size: 20, color: YC.sageDeep),
            ),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 3),
            decoration: BoxDecoration(
              color: YC.card,
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: YC.line),
              boxShadow: YC.shadowSoft,
            ),
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: '和橘岁满说点什么…',
                hintStyle: TextStyle(fontSize: 12.5, color: YC.muted),
                isDense: true,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: sending ? null : () => onSend(),
          child: Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: sending ? YC.ink3 : YC.sageDeep,
              borderRadius: BorderRadius.circular(15),
            ),
            child: sending
                ? const Padding(
                    padding: EdgeInsets.all(13),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(
                    Icons.arrow_upward_rounded,
                    size: 21,
                    color: Colors.white,
                  ),
          ),
        ),
      ],
    ),
  );
}
