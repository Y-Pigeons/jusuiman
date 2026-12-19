import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'widgets.dart';

/* ------------------------------------------------------------------ *
 * 记账相关弹层：记一笔 / 账户 / 分类 / 预算周期 / 固定支出 / 储蓄
 * ------------------------------------------------------------------ */

const _expenseColors = [
  0xFFE8A87C,
  0xFF7BA7BC,
  0xFFD98CAE,
  0xFF9B8EC4,
  0xFFE0B354,
  0xFF8AB98F,
  0xFFC98B8B,
  0xFFA9A29B,
  0xFF6FA287,
  0xFF5C728C,
];

const _categoryEmojis = [
  '🍜',
  '🚌',
  '🛍️',
  '📚',
  '🎮',
  '🧴',
  '💊',
  '📦',
  '💼',
  '💰',
  '🎁',
  '🪙',
  '🏠',
  '☕',
  '🎬',
  '🐱',
  '🧾',
  '🚗',
  '✈️',
  '💡',
  '📱',
  '🏷️',
];

String _today() => dayKey(DateTime.now());

String accountEmoji(String type) {
  switch (type) {
    case 'bank':
      return '🏦';
    case 'payment':
      return '📱';
    case 'custom':
      return '💳';
    default:
      return '💵';
  }
}

Color ledgerColor(int value) => Color(value);

/* ---------------- 通用小组件 ---------------- */

Future<bool> confirmLedgerAction(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: YC.cream2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title, style: const TextStyle(fontSize: 16)),
      content: Text(
        body,
        style: TextStyle(fontSize: 12.5, color: YC.ink2, height: 1.7),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('算了', style: TextStyle(color: YC.ink3)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(
            action,
            style: TextStyle(
              color: danger ? YC.danger : YC.sageDeep,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
  return ok == true;
}

Future<String?> _pickDate(BuildContext context, String initial) async {
  final init = DateTime.tryParse(initial) ?? DateTime.now();
  final picked = await showDatePicker(
    context: context,
    initialDate: init,
    firstDate: DateTime(init.year - 5),
    lastDate: DateTime(init.year + 5),
    locale: const Locale('zh', 'CN'),
  );
  return picked == null ? null : dayKey(picked);
}

class _SheetShell extends StatelessWidget {
  const _SheetShell({
    required this.title,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .92,
        ),
        decoration: BoxDecoration(
          color: YC.cream2,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          boxShadow: [
            BoxShadow(
              color: YC.sheetShadow,
              blurRadius: 40,
              offset: const Offset(0, -18),
            ),
          ],
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          16 + MediaQuery.paddingOf(context).bottom,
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle!,
                          style: TextStyle(fontSize: 11, color: YC.ink3),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 12, 2, 6),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            color: YC.ink3,
            letterSpacing: .3,
          ),
        ),
      );
}

class _BoxedField extends StatelessWidget {
  const _BoxedField({
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.prefix,
    this.maxLines = 1,
    this.maxLength,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final String? prefix;
  final int maxLines;
  final int? maxLength;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: YC.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (prefix != null) ...[
            Text(
              prefix!,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: YC.ink3,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: keyboardType,
              maxLines: maxLines,
              maxLength: maxLength,
              autofocus: autofocus,
              style: TextStyle(fontSize: 14, color: YC.ink, height: 1.35),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                counterText: '',
                contentPadding: EdgeInsets.zero,
                hintText: hint,
                hintStyle: TextStyle(fontSize: 13, color: YC.muted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickChip extends StatelessWidget {
  const _PickChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? leading;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? YC.sageSoft : YC.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? YC.sage : YC.line,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Text(
          leading == null ? label : '$leading $label',
          style: TextStyle(
            fontSize: 12,
            color: selected ? YC.sageDeep : YC.ink,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _Warp extends StatelessWidget {
  const _Warp({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: children,
      );
}

Widget _dateField({
  required BuildContext context,
  required String date,
  required ValueChanged<String> onPicked,
}) {
  final label = date == _today()
      ? '今天 · $date'
      : '${date.substring(5, 7)} 月 ${date.substring(8, 10)} 日 · ${date.substring(0, 4)}';
  return GestureDetector(
    onTap: () async {
      final picked = await _pickDate(context, date);
      if (picked != null) onPicked(picked);
    },
    behavior: HitTestBehavior.opaque,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: YC.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: YC.line),
      ),
      child: Row(
        children: [
          Icon(Icons.calendar_today_outlined, size: 15, color: YC.ink3),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 13, color: YC.ink)),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: YC.ink3),
        ],
      ),
    ),
  );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.text,
    required this.onTap,
    this.ghost = false,
    this.danger = false,
  });

  final String text;
  final VoidCallback? onTap;
  final bool ghost;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final bg = ghost ? YC.card : (danger ? YC.danger : YC.sageDeep);
    final fg = ghost ? (danger ? YC.danger : YC.ink2) : Colors.white;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: enabled ? 1 : .5,
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: ghost
                ? Border.all(color: danger ? YC.dangerBorder : YC.line)
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                text,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _toast(BuildContext context, String text) => showToast(context, text);

/* ---------------- 选交易类型 ---------------- */

Future<String?> showLedgerTxTypePicker(BuildContext context) {
  final options = <(String, String, String, String)>[
    ('expense', '🍜', '支出', '花出去的钱：吃饭、交通、买东西'),
    ('income', '💰', '收入', '收到的钱：工资、兼职、红包'),
    ('refund', '↩️', '退款', '关联一笔支出，退回到账户'),
    ('transfer', '🔁', '转账', '从一个账户挪到另一个账户'),
    ('balance_adjustment', '⚖️', '余额调整', '对一下账，把差额补上'),
  ];
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (ctx) => _SheetShell(
      title: '记一笔',
      subtitle: '选一下这笔钱是什么类型',
      children: [
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GestureDetector(
              onTap: () => Navigator.of(ctx).pop(o.$1),
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: YC.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: YC.line),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: YC.sageTint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(o.$2, style: const TextStyle(fontSize: 18)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.$3,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            o.$4,
                            style: TextStyle(fontSize: 11, color: YC.ink3),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 18, color: YC.ink3),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/* ---------------- 记一笔 / 编辑流水 ---------------- */

Future<void> showLedgerTxSheet(
  BuildContext context,
  Store store, {
  required String type,
  LedgerTx? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _TxSheet(store: store, type: type, existing: existing),
  );
}

class _TxSheet extends StatefulWidget {
  const _TxSheet({required this.store, required this.type, this.existing});

  final Store store;
  final String type;
  final LedgerTx? existing;

  @override
  State<_TxSheet> createState() => _TxSheetState();
}

class _TxSheetState extends State<_TxSheet> {
  late final TextEditingController _amount;
  late final TextEditingController _desc;
  late final TextEditingController _note;
  late String _type;
  late String _date;
  String? _fromId;
  String? _toId;
  String? _categoryId;
  String? _originalId;
  bool _includeInBudget = true;

  LedgerBook get book => widget.store.ledger;
  bool get editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final tx = widget.existing;
    _type = tx?.type ?? widget.type;
    _date = tx?.date ?? _today();
    final active = book.activeAccounts;
    _fromId = tx?.fromAccountId ??
        (active.isNotEmpty ? active.first.id : book.defaultAccount.id);
    _toId = tx?.toAccountId ??
        (active.length > 1
            ? active[1].id
            : (active.isNotEmpty ? active.first.id : null));
    _categoryId = tx?.categoryId ?? _defaultCategoryId(_type);
    _originalId = tx?.originalTxId;
    _includeInBudget = tx?.includeInBudget ?? true;
    if (!editing && _type == 'transfer' && _fromId == _toId) {
      final other = active.where((a) => a.id != _fromId).toList();
      if (other.isNotEmpty) _toId = other.first.id;
    }
    final amountText = tx == null
        ? ''
        : tx.type == 'balance_adjustment'
            ? ((tx.adjustmentAmountMinor ?? 0) / 100).toStringAsFixed(2)
            : minorToInput(tx.amountMinor);
    _amount = TextEditingController(text: amountText);
    _desc = TextEditingController(text: tx?.description ?? '');
    _note = TextEditingController(text: tx?.note ?? '');
  }

  String? _defaultCategoryId(String type) {
    if (type == 'expense' || type == 'income') {
      final list = book.categoriesOf(type);
      return list.isEmpty ? null : list.first.id;
    }
    return null;
  }

  @override
  void dispose() {
    _amount.dispose();
    _desc.dispose();
    _note.dispose();
    super.dispose();
  }

  String get _title {
    if (editing) return '编辑${_txLabel(_type)}';
    switch (_type) {
      case 'income':
        return '记一笔收入';
      case 'refund':
        return '记一笔退款';
      case 'transfer':
        return '记一笔转账';
      case 'balance_adjustment':
        return '调整账户余额';
      default:
        return '记一笔支出';
    }
  }

  String _txLabel(String type) {
    switch (type) {
      case 'income':
        return '收入';
      case 'refund':
        return '退款';
      case 'transfer':
        return '转账';
      case 'balance_adjustment':
        return '余额调整';
      default:
        return '支出';
    }
  }

  Future<void> _pickOriginal() async {
    final picked = await _pickOriginalExpense(context, book);
    if (picked == null || !mounted) return;
    setState(() {
      _originalId = picked.id;
      _toId = picked.fromAccountId ?? _toId;
      if (_desc.text.trim().isEmpty) {
        _desc.text = '退款：${picked.description}';
      }
      if (_amount.text.trim().isEmpty) {
        _amount.text = minorToInput(picked.amountMinor);
      }
    });
  }

  Future<void> _save() async {
    final rawAmount = _amount.text.trim();
    int? amountMinor;
    int? adjustmentMinor;
    if (_type == 'balance_adjustment') {
      adjustmentMinor = parseSignedAmountMinor(rawAmount);
      if (adjustmentMinor == null) {
        _toast(context, '填一个不为 0 的金额，支出差额写负数，比如 -12.50');
        return;
      }
      amountMinor = adjustmentMinor.abs();
    } else {
      amountMinor = parseAmountMinor(rawAmount);
      if (amountMinor == null) {
        _toast(context, '金额要大于 0，最多两位小数');
        return;
      }
    }
    final desc = _desc.text.trim().isEmpty && _type != 'transfer'
        ? (_type == 'balance_adjustment' ? '余额调整' : '')
        : _desc.text.trim();
    if (_type != 'balance_adjustment' &&
        _type != 'transfer' &&
        desc.isEmpty) {
      _toast(context, '给这笔钱写个描述吧');
      return;
    }

    try {
      final tx = widget.existing;
      if (tx == null) {
        switch (_type) {
          case 'expense':
            book.addExpense(
              description: desc,
              amountMinor: amountMinor,
              categoryId: _categoryId,
              accountId: _fromId,
              date: _date,
              note: _note.text,
              includeInBudget: _includeInBudget,
            );
            break;
          case 'income':
            book.addIncome(
              description: desc,
              amountMinor: amountMinor,
              categoryId: _categoryId,
              accountId: _toId,
              date: _date,
              note: _note.text,
              includeInBudget: _includeInBudget,
            );
            break;
          case 'refund':
            if (_originalId == null) {
              _toast(context, '退款要先选一笔原来的支出');
              return;
            }
            book.addRefund(
              originalTxId: _originalId,
              amountMinor: amountMinor,
              accountId: _toId,
              date: _date,
              description: desc.isEmpty ? '' : desc,
              note: _note.text,
              includeInBudget: _includeInBudget,
            );
            break;
          case 'transfer':
            book.addTransfer(
              fromAccountId: _fromId!,
              toAccountId: _toId!,
              amountMinor: amountMinor,
              date: _date,
              description: desc.isEmpty ? '转账' : desc,
              note: _note.text,
            );
            break;
          case 'balance_adjustment':
            book.addBalanceAdjustment(
              accountId: _fromId!,
              adjustmentMinor: adjustmentMinor!,
              date: _date,
              description: desc.isEmpty ? '余额调整' : desc,
              note: _note.text,
            );
            break;
        }
        HapticFeedback.lightImpact();
        if (!mounted) return;
        Navigator.of(context).pop();
        _toast(context, '记好了');
      } else {
        book.updateTransaction(
          tx,
          amountMinor: amountMinor,
          adjustmentMinor: adjustmentMinor,
          description: _type == 'transfer' && desc.isEmpty ? '转账' : desc,
          date: _date,
          fromAccountId:
              _type == 'income' || _type == 'refund' ? null : _fromId,
          toAccountId:
              _type == 'expense' || _type == 'balance_adjustment' ? null : _toId,
          categoryId:
              _type == 'expense' || _type == 'income' ? _categoryId : null,
          includeInBudget: _includeInBudget,
          note: _note.text,
        );
        if (!mounted) return;
        Navigator.of(context).pop();
        _toast(context, '改好了');
      }
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  Future<void> _void() async {
    final tx = widget.existing;
    if (tx == null) return;
    final ok = await confirmLedgerAction(
      context,
      title: '撤销这笔${_txLabel(tx.type)}？',
      body: '撤销后它会从余额和预算里退出来，记录会标成「已撤销」保留着。',
      action: '撤销这笔',
      danger: true,
    );
    if (ok != true || !mounted) return;
    try {
      book.voidTransaction(tx);
      if (!mounted) return;
      Navigator.of(context).pop();
      _toast(context, '撤销了');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = (_type == 'expense' || _type == 'income')
        ? book.categoriesOf(_type)
        : const <LedgerCategory>[];
    final accounts = book.activeAccounts;
    if (accounts.isEmpty) {
      accounts.add(book.defaultAccount);
    }
    final period = book.activePeriodOn(_date);
    final isRefund = _type == 'refund';
    final original = book.txById(_originalId);

    return _SheetShell(
      title: _title,
      subtitle: period != null && _type != 'transfer' && _type != 'balance_adjustment'
          ? '当前周期：${period.name}'
          : null,
      children: [
        _FieldLabel(_type == 'balance_adjustment' ? '调整金额（正数加钱，负数减钱）' : '金额'),
        _BoxedField(
          controller: _amount,
          hint: _type == 'balance_adjustment' ? '例如 -12.50 或 100' : '0.00',
          prefix: '¥',
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          autofocus: !editing,
        ),
        if (editing && widget.existing != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
            child: Text(
              '${widget.existing!.typeLabel} · ${widget.existing!.date} 记下',
              style: TextStyle(fontSize: 10.5, color: YC.ink3),
            ),
          ),

        if (isRefund && !editing) ...[
          const _FieldLabel('退的是哪一笔支出'),
          GestureDetector(
            onTap: _pickOriginal,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: YC.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: YC.line),
              ),
              child: Row(
                children: [
                  Text(
                    original == null ? '📝' : book.categoryEmoji(original.categoryId),
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      original == null
                          ? '选一笔可以退的支出'
                          : '${original.description} · ${formatMinor(original.amountMinor)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: original == null ? YC.ink3 : YC.ink,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: YC.ink3),
                ],
              ),
            ),
          ),
          if (original != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
              child: Text(
                '最多还能退 ${formatMinor(original.amountMinor - book.activeRefundTotal(original.id))}',
                style: TextStyle(fontSize: 10.5, color: YC.ink3),
              ),
            ),
        ],
        if (isRefund && editing && original != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
            child: Text(
              '关联原支出：${original.description}（${formatMinor(original.amountMinor)}）',
              style: TextStyle(fontSize: 11, color: YC.ink3),
            ),
          ),

        if (_type == 'expense' || _type == 'transfer' || _type == 'balance_adjustment') ...[
          _FieldLabel(_type == 'transfer' ? '从哪个账户转出' : '从哪个账户'),
          _Warp(
            children: [
              for (final a in accounts)
                _PickChip(
                  label: a.name,
                  leading: accountEmoji(a.type),
                  selected: _fromId == a.id,
                  onTap: () => setState(() {
                    _fromId = a.id;
                    if (_type == 'transfer' && _toId == a.id) {
                      final other = accounts.where((x) => x.id != a.id).toList();
                      if (other.isNotEmpty) _toId = other.first.id;
                    }
                  }),
                ),
            ],
          ),
        ],
        if (_type == 'income' || _type == 'transfer' || isRefund) ...[
          _FieldLabel(
            _type == 'transfer'
                ? '转到哪个账户'
                : (isRefund ? '退到哪个账户' : '收到哪个账户'),
          ),
          _Warp(
            children: [
              for (final a in accounts)
                _PickChip(
                  label: a.name,
                  leading: accountEmoji(a.type),
                  selected: _toId == a.id,
                  onTap: () => setState(() {
                    _toId = a.id;
                    if (_type == 'transfer' && _fromId == a.id) {
                      final other = accounts.where((x) => x.id != a.id).toList();
                      if (other.isNotEmpty) _fromId = other.first.id;
                    }
                  }),
                ),
            ],
          ),
        ],

        if (categories.isNotEmpty) ...[
          _FieldLabel(_type == 'income' ? '收入分类' : '支出分类'),
          _Warp(
            children: [
              for (final c in categories)
                _PickChip(
                  label: c.name,
                  leading: c.emoji,
                  selected: _categoryId == c.id,
                  onTap: () => setState(() => _categoryId = c.id),
                ),
            ],
          ),
        ],

        if (_type != 'balance_adjustment') ...[
          const _FieldLabel('描述'),
          _BoxedField(
            controller: _desc,
            hint: _type == 'transfer'
                ? '转账（可不填）'
                : (_type == 'refund' ? '退款说明' : '这笔钱是做什么的'),
            maxLength: 60,
          ),
        ],

        const _FieldLabel('日期'),
        _dateField(
          context: context,
          date: _date,
          onPicked: (d) => setState(() => _date = d),
        ),

        if (_type == 'expense' || _type == 'income' || isRefund) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: YC.card,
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
                        '计入预算',
                        style: TextStyle(fontSize: 13, color: YC.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        period == null
                            ? '这天不在预算周期里，只记流水'
                            : (_type == 'income'
                                ? '收入并进「${period.name}」的可用池'
                                : (_type == 'refund'
                                    ? '退款冲回「${period.name}」的预算'
                                    : '从「${period.name}」的预算里扣')),
                        style: TextStyle(fontSize: 10.5, color: YC.ink3),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _includeInBudget && period != null,
                  onChanged: period == null
                      ? null
                      : (v) => setState(() => _includeInBudget = v),
                  activeTrackColor: YC.sage,
                ),
              ],
            ),
          ),
        ],

        const _FieldLabel('备注（可不填）'),
        _BoxedField(
          controller: _note,
          hint: '补一句当时的情况',
          maxLines: 2,
          maxLength: 120,
        ),

        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: _PrimaryButton(
            text: editing ? '保存修改' : '记下来',
            onTap: _save,
          ),
        ),
        if (editing) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: _PrimaryButton(
              text: '撤销这笔${_txLabel(_type)}',
              ghost: true,
              danger: true,
              onTap: _void,
            ),
          ),
        ],
      ],
    );
  }
}

Future<LedgerTx?> _pickOriginalExpense(
  BuildContext context,
  LedgerBook book,
) {
  final list = book.refundableExpenses();
  return showModalBottomSheet<LedgerTx>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (ctx) => _SheetShell(
      title: '选一笔支出退款',
      subtitle: list.isEmpty ? '还没有可以退款的支出' : '最多退到原支出金额',
      children: [
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(
              '先记一笔支出，之后就能对它记退款了。',
              style: TextStyle(fontSize: 12, color: YC.ink3),
            ),
          )
        else
          for (final tx in list.take(60))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GestureDetector(
                onTap: () => Navigator.of(ctx).pop(tx),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(
                    color: YC.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: YC.line),
                  ),
                  child: Row(
                    children: [
                      Text(
                        book.categoryEmoji(tx.categoryId),
                        style: const TextStyle(fontSize: 18),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tx.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: YC.ink),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${tx.date} · ${book.accountName(tx.fromAccountId)} · 可退 ${formatMinor(tx.amountMinor - book.activeRefundTotal(tx.id))}',
                              style: TextStyle(fontSize: 10.5, color: YC.ink3),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        formatMinor(tx.amountMinor),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: YC.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    ),
  );
}

/* ---------------- 账户编辑 ---------------- */

Future<void> showAccountSheet(
  BuildContext context,
  Store store, {
  LedgerAccount? account,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _AccountSheet(store: store, account: account),
  );
}

class _AccountSheet extends StatefulWidget {
  const _AccountSheet({required this.store, this.account});

  final Store store;
  final LedgerAccount? account;

  @override
  State<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<_AccountSheet> {
  late final TextEditingController _name;
  late final TextEditingController _initial;
  late final TextEditingController _note;
  late String _type;

  LedgerBook get book => widget.store.ledger;
  bool get editing => widget.account != null;

  @override
  void initState() {
    super.initState();
    final a = widget.account;
    _name = TextEditingController(text: a?.name ?? '');
    _initial = TextEditingController(
      text: a == null ? '0' : minorToInput(a.initialMinor),
    );
    _note = TextEditingController(text: a?.note ?? '');
    _type = a?.type ?? 'cash';
  }

  @override
  void dispose() {
    _name.dispose();
    _initial.dispose();
    _note.dispose();
    super.dispose();
  }

  int? _parseInitial() {
    final raw = _initial.text.trim();
    if (raw.isEmpty || raw == '0' || raw == '0.0' || raw == '0.00') return 0;
    return parseAmountMinor(raw);
  }

  void _save() {
    final initial = _parseInitial();
    if (initial == null) {
      _toast(context, '初始余额填 0 或一个正数，最多两位小数');
      return;
    }
    try {
      final a = widget.account;
      if (a == null) {
        book.addAccount(
          name: _name.text,
          type: _type,
          initialMinor: initial,
          note: _note.text,
        );
      } else {
        book.updateAccount(
          a,
          name: _name.text,
          type: _type,
          initialMinor: initial,
          note: _note.text,
        );
      }
      Navigator.of(context).pop();
      _toast(context, editing ? '账户改好了' : '账户加好了');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  Future<void> _delete() async {
    final a = widget.account;
    if (a == null) return;
    final ok = await confirmLedgerAction(
      context,
      title: '删除账户「${a.name}」？',
      body: '账户里还没有交易记录才会被删掉；余额记录会一起消失。',
      action: '删除账户',
      danger: true,
    );
    if (ok != true || !mounted) return;
    try {
      book.deleteAccount(a);
      if (!mounted) return;
      Navigator.of(context).pop();
      _toast(context, '删掉了');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  Future<void> _setDefault() async {
    final a = widget.account;
    if (a == null) return;
    try {
      book.setDefaultAccount(a);
      if (!mounted) return;
      Navigator.of(context).pop();
      _toast(context, '「${a.name}」设成默认账户了');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  void _toggleActive() {
    final a = widget.account;
    if (a == null) return;
    try {
      book.setAccountActive(a, !a.active);
      setState(() {});
      _toast(context, a.active ? '账户启用了' : '账户停用了，记录都还在');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.account;
    return _SheetShell(
      title: editing ? '编辑账户' : '添加账户',
      subtitle: editing
          ? '当前余额 ${formatMinor(book.accountBalance(a!))}'
          : '现金、银行卡、微信支付宝都行',
      children: [
        const _FieldLabel('账户名称'),
        _BoxedField(controller: _name, hint: '例如 微信支付', maxLength: 20),
        const _FieldLabel('账户类型'),
        _Warp(
          children: [
            for (final item in const [
              ('cash', '💵', '现金'),
              ('bank', '🏦', '银行卡'),
              ('payment', '📱', '电子钱包'),
              ('custom', '💳', '自定义'),
            ])
              _PickChip(
                label: item.$3,
                leading: item.$2,
                selected: _type == item.$1,
                onTap: () => setState(() => _type = item.$1),
              ),
          ],
        ),
        _FieldLabel(editing ? '初始余额（改了会影响现在余额）' : '初始余额'),
        _BoxedField(
          controller: _initial,
          hint: '0.00',
          prefix: '¥',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const _FieldLabel('备注（可不填）'),
        _BoxedField(controller: _note, hint: '例如 工资卡', maxLength: 60),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: _PrimaryButton(text: editing ? '保存修改' : '添加账户', onTap: _save),
        ),
        if (editing) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              if (a!.active && !a.isDefault)
                Expanded(
                  child: _PrimaryButton(
                    text: '设为默认',
                    ghost: true,
                    onTap: _setDefault,
                  ),
                ),
              if (a.active && !a.isDefault) const SizedBox(width: 8),
              Expanded(
                child: _PrimaryButton(
                  text: a.active ? '停用账户' : '启用账户',
                  ghost: true,
                  onTap: _toggleActive,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: _PrimaryButton(
              text: '删除账户',
              ghost: true,
              danger: true,
              onTap: _delete,
            ),
          ),
        ],
      ],
    );
  }
}

/* ---------------- 分类编辑 ---------------- */

Future<void> showCategorySheet(
  BuildContext context,
  Store store, {
  LedgerCategory? category,
  String defaultType = 'expense',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _CategorySheet(
      store: store,
      category: category,
      defaultType: defaultType,
    ),
  );
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({
    required this.store,
    this.category,
    required this.defaultType,
  });

  final Store store;
  final LedgerCategory? category;
  final String defaultType;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  late final TextEditingController _name;
  late String _type;
  late String _emoji;
  late int _color;

  LedgerBook get book => widget.store.ledger;
  bool get editing => widget.category != null;

  @override
  void initState() {
    super.initState();
    final c = widget.category;
    _name = TextEditingController(text: c?.name ?? '');
    _type = c?.type ?? widget.defaultType;
    _emoji = c?.emoji ?? '🏷️';
    _color = c?.color ?? _expenseColors.first;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    try {
      final c = widget.category;
      if (c == null) {
        book.addCategory(
          name: _name.text,
          type: _type,
          emoji: _emoji,
          color: _color,
        );
      } else {
        book.updateCategory(c, name: _name.text, emoji: _emoji, color: _color);
      }
      Navigator.of(context).pop();
      _toast(context, editing ? '分类改好了' : '分类加好了');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  Future<void> _delete() async {
    final c = widget.category;
    if (c == null) return;
    final used = book.txs.where((t) => t.categoryId == c.id).length;
    final ok = await confirmLedgerAction(
      context,
      title: '删除分类「${c.name}」？',
      body: used > 0
          ? '有 $used 笔流水用了这个分类，删掉后它们会变成「未分类」，金额不变。'
          : '删掉后新建流水时就选不到它了。',
      action: '删除分类',
      danger: true,
    );
    if (ok != true || !mounted) return;
    book.deleteCategory(c);
    if (!mounted) return;
    Navigator.of(context).pop();
    _toast(context, '删掉了');
  }

  @override
  Widget build(BuildContext context) {
    return _SheetShell(
      title: editing ? '编辑分类' : '添加分类',
      children: [
        const _FieldLabel('分类名称'),
        _BoxedField(controller: _name, hint: '例如 宠物', maxLength: 12),
        if (!editing) ...[
          const _FieldLabel('类型'),
          _Warp(
            children: [
              _PickChip(
                label: '支出分类',
                selected: _type == 'expense',
                onTap: () => setState(() => _type = 'expense'),
              ),
              _PickChip(
                label: '收入分类',
                selected: _type == 'income',
                onTap: () => setState(() => _type = 'income'),
              ),
            ],
          ),
        ],
        const _FieldLabel('图标'),
        _Warp(
          children: [
            for (final e in _categoryEmojis)
              GestureDetector(
                onTap: () => setState(() => _emoji = e),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _emoji == e ? YC.sageSoft : YC.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _emoji == e ? YC.sage : YC.line,
                      width: _emoji == e ? 1.4 : 1,
                    ),
                  ),
                  child: Text(e, style: const TextStyle(fontSize: 18)),
                ),
              ),
          ],
        ),
        const _FieldLabel('颜色'),
        _Warp(
          children: [
            for (final c in _expenseColors)
              GestureDetector(
                onTap: () => setState(() => _color = c),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _color == c ? YC.ink : Colors.transparent,
                      width: 2.2,
                    ),
                  ),
                  child: _color == c
                      ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                      : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: _PrimaryButton(text: editing ? '保存修改' : '添加分类', onTap: _save),
        ),
        if (editing) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: _PrimaryButton(
              text: '删除分类',
              ghost: true,
              danger: true,
              onTap: _delete,
            ),
          ),
        ],
      ],
    );
  }
}

/* ---------------- 新建预算周期 ---------------- */

Future<void> showPeriodSheet(BuildContext context, Store store) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _PeriodSheet(store: store),
  );
}

class _PeriodSheet extends StatefulWidget {
  const _PeriodSheet({required this.store});

  final Store store;

  @override
  State<_PeriodSheet> createState() => _PeriodSheetState();
}

class _PeriodSheetState extends State<_PeriodSheet> {
  late final TextEditingController _name;
  late final TextEditingController _initial;
  late final TextEditingController _savings;
  late String _start;
  late String _end;
  late String _carry;

  LedgerBook get book => widget.store.ledger;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final last = DateTime(now.year, now.month + 1, 0);
    _start = dayKey(first);
    _end = dayKey(last);
    _name = TextEditingController(text: '${now.month} 月生活预算');
    _initial = TextEditingController();
    _savings = TextEditingController(text: '0');
    _carry = 'rollover';
  }

  @override
  void dispose() {
    _name.dispose();
    _initial.dispose();
    _savings.dispose();
    super.dispose();
  }

  void _save() {
    final initial = parseAmountMinor(_initial.text);
    if (initial == null) {
      _toast(context, '填一下初始预算，要大于 0');
      return;
    }
    int savings = 0;
    final savingsRaw = _savings.text.trim();
    if (savingsRaw.isNotEmpty &&
        savingsRaw != '0' &&
        savingsRaw != '0.0' &&
        savingsRaw != '0.00') {
      final parsed = parseAmountMinor(savingsRaw);
      if (parsed == null) {
        _toast(context, '计划储蓄填 0 或一个正数');
        return;
      }
      savings = parsed;
    }
    try {
      book.createPeriod(
        name: _name.text,
        startDate: _start,
        endDate: _end,
        initialFundsMinor: initial,
        savingsTargetMinor: savings,
        carryMode: _carry,
      );
      Navigator.of(context).pop();
      _toast(context, '预算周期开始了');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SheetShell(
      title: '新建预算周期',
      subtitle: '先定这一期能花多少、想存多少',
      children: [
        const _FieldLabel('这一期叫什么'),
        _BoxedField(controller: _name, hint: '例如 12 月生活预算', maxLength: 30),
        const _FieldLabel('开始日期'),
        _dateField(
          context: context,
          date: _start,
          onPicked: (d) => setState(() {
            _start = d;
            if (_end.compareTo(_start) < 0) _end = _start;
          }),
        ),
        const _FieldLabel('结束日期'),
        _dateField(
          context: context,
          date: _end,
          onPicked: (d) => setState(() {
            _end = d;
            if (_end.compareTo(_start) < 0) _start = _end;
          }),
        ),
        const _FieldLabel('初始预算（这期一共能用的钱）'),
        _BoxedField(
          controller: _initial,
          hint: '例如 6000',
          prefix: '¥',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const _FieldLabel('计划储蓄（可以填 0）'),
        _BoxedField(
          controller: _savings,
          hint: '0.00',
          prefix: '¥',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const _FieldLabel('每天没花完的结余怎么办'),
        _Warp(
          children: [
            _PickChip(
              label: '结余滚存',
              selected: _carry == 'rollover',
              onTap: () => setState(() => _carry = 'rollover'),
            ),
            _PickChip(
              label: '结余平摊',
              selected: _carry == 'spread',
              onTap: () => setState(() => _carry = 'spread'),
            ),
            _PickChip(
              label: '固定额度',
              selected: _carry == 'fixed',
              onTap: () => setState(() => _carry = 'fixed'),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
          child: Text(
            switch (_carry) {
              'spread' => '每天把剩余的钱平均摊到剩下的日子，每天额度更平稳。',
              'fixed' => '每天只花当天分到的额度，没花完不滚到明天，也不重摊。',
              _ => '今天没花完的额度整笔滚到明天，适合攒着买大件。',
            },
            style: TextStyle(fontSize: 11, color: YC.ink3, height: 1.5),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: _PrimaryButton(text: '开始这一期', onTap: _save),
        ),
      ],
    );
  }
}

/* ---------------- 追加 / 扣减预算 ---------------- */

Future<void> showFundsSheet(
  BuildContext context,
  Store store, {
  required LedgerPeriod period,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _FundsSheet(store: store, period: period),
  );
}

class _FundsSheet extends StatefulWidget {
  const _FundsSheet({required this.store, required this.period});

  final Store store;
  final LedgerPeriod period;

  @override
  State<_FundsSheet> createState() => _FundsSheetState();
}

class _FundsSheetState extends State<_FundsSheet> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  bool _addition = true;

  LedgerBook get book => widget.store.ledger;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _save() {
    final amount = parseAmountMinor(_amount.text);
    if (amount == null) {
      _toast(context, '金额要大于 0，最多两位小数');
      return;
    }
    if (!_addition && amount > book.availableBudgetOf(widget.period)) {
      _toast(context, '可支配预算只有 ${formatMinor(book.availableBudgetOf(widget.period))}');
      return;
    }
    try {
      book.addFunds(
        widget.period,
        amountMinor: amount,
        addition: _addition,
        reason: _reason.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      _toast(context, _addition ? '加到预算里了' : '从预算里扣掉了');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = book.availableBudgetOf(widget.period);
    return _SheetShell(
      title: '调整本期预算',
      subtitle: '当前可支配 ${formatMinor(available)}',
      children: [
        const _FieldLabel('调整方式'),
        _Warp(
          children: [
            _PickChip(
              label: '追加预算',
              selected: _addition,
              onTap: () => setState(() => _addition = true),
            ),
            _PickChip(
              label: '扣减预算',
              selected: !_addition,
              onTap: () => setState(() => _addition = false),
            ),
          ],
        ),
        const _FieldLabel('金额'),
        _BoxedField(
          controller: _amount,
          hint: '0.00',
          prefix: '¥',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
        ),
        const _FieldLabel('原因（可不填）'),
        _BoxedField(controller: _reason, hint: '例如 发了奖金 / 交了一笔押金', maxLength: 60),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: _PrimaryButton(text: _addition ? '加到预算' : '从预算扣掉', onTap: _save),
        ),
      ],
    );
  }
}

/* ---------------- 固定支出 ---------------- */

Future<void> showFixedExpenseSheet(
  BuildContext context,
  Store store, {
  required LedgerPeriod period,
  LedgerFixedExpense? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _FixedSheet(
      store: store,
      period: period,
      existing: existing,
    ),
  );
}

class _FixedSheet extends StatefulWidget {
  const _FixedSheet({
    required this.store,
    required this.period,
    this.existing,
  });

  final Store store;
  final LedgerPeriod period;
  final LedgerFixedExpense? existing;

  @override
  State<_FixedSheet> createState() => _FixedSheetState();
}

class _FixedSheetState extends State<_FixedSheet> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late String _date;
  String? _categoryId;

  LedgerBook get book => widget.store.ledger;
  bool get editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final f = widget.existing;
    _name = TextEditingController(text: f?.name ?? '');
    _amount = TextEditingController(
      text: f == null ? '' : minorToInput(f.amountMinor),
    );
    _date = f?.plannedDate ?? widget.period.endDate;
    if (_date.compareTo(widget.period.startDate) < 0 ||
        _date.compareTo(widget.period.endDate) > 0) {
      _date = _today().compareTo(widget.period.endDate) > 0
          ? widget.period.endDate
          : (_today().compareTo(widget.period.startDate) < 0
              ? widget.period.startDate
              : _today());
    }
    _categoryId = f?.categoryId;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final amount = parseAmountMinor(_amount.text);
    if (amount == null) {
      _toast(context, '金额要大于 0，最多两位小数');
      return;
    }
    try {
      final f = widget.existing;
      if (f == null) {
        book.addFixedExpense(
          periodId: widget.period.id,
          name: _name.text,
          amountMinor: amount,
          plannedDate: _date,
          categoryId: _categoryId,
        );
      } else {
        book.updateFixedExpense(
          f,
          name: _name.text,
          amountMinor: amount,
          plannedDate: _date,
          categoryId: _categoryId,
        );
      }
      Navigator.of(context).pop();
      _toast(context, editing ? '固定支出改好了' : '先预留出来了');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  Future<void> _delete() async {
    final f = widget.existing;
    if (f == null) return;
    final ok = await confirmLedgerAction(
      context,
      title: '删除「${f.name}」？',
      body: '它不再占用本期预算预留，${formatMinor(f.amountMinor)} 会回到可支配预算里。',
      action: '删除',
      danger: true,
    );
    if (ok != true || !mounted) return;
    try {
      book.deleteFixedExpense(f);
      if (!mounted) return;
      Navigator.of(context).pop();
      _toast(context, '删掉了');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = book.categoriesOf('expense');
    return _SheetShell(
      title: editing ? '编辑固定支出' : '添加固定支出',
      subtitle: '房租、话费、订阅这类每期固定的钱，先从预算里预留出来',
      children: [
        const _FieldLabel('名称'),
        _BoxedField(controller: _name, hint: '例如 房租 / 话费 / 会员订阅', maxLength: 20),
        const _FieldLabel('金额'),
        _BoxedField(
          controller: _amount,
          hint: '0.00',
          prefix: '¥',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const _FieldLabel('大概哪天付'),
        _dateField(
          context: context,
          date: _date,
          onPicked: (d) => setState(() => _date = d),
        ),
        const _FieldLabel('分类（可不选）'),
        _Warp(
          children: [
            _PickChip(
              label: '不分类',
              selected: _categoryId == null,
              onTap: () => setState(() => _categoryId = null),
            ),
            for (final c in categories)
              _PickChip(
                label: c.name,
                leading: c.emoji,
                selected: _categoryId == c.id,
                onTap: () => setState(() => _categoryId = c.id),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
          child: Text(
            '预留会先占掉可支配预算；真正支付时只从账户扣钱，不会再扣一次每日预算。',
            style: TextStyle(fontSize: 11, color: YC.ink3, height: 1.5),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: _PrimaryButton(text: editing ? '保存修改' : '预留这笔', onTap: _save),
        ),
        if (editing) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: _PrimaryButton(
              text: '删除固定支出',
              ghost: true,
              danger: true,
              onTap: _delete,
            ),
          ),
        ],
      ],
    );
  }
}

/* ---------------- 支付固定支出 ---------------- */

Future<void> showPayFixedSheet(
  BuildContext context,
  Store store, {
  required LedgerFixedExpense item,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _PayFixedSheet(store: store, item: item),
  );
}

class _PayFixedSheet extends StatefulWidget {
  const _PayFixedSheet({required this.store, required this.item});

  final Store store;
  final LedgerFixedExpense item;

  @override
  State<_PayFixedSheet> createState() => _PayFixedSheetState();
}

class _PayFixedSheetState extends State<_PayFixedSheet> {
  late String _date;
  String? _accountId;

  LedgerBook get book => widget.store.ledger;

  @override
  void initState() {
    super.initState();
    _date = _today();
    _accountId = book.defaultAccount.id;
  }

  void _pay() {
    if (_accountId == null) {
      _toast(context, '先选一个付款账户');
      return;
    }
    try {
      book.payFixedExpense(widget.item, _accountId!, date: _date);
      if (!mounted) return;
      Navigator.of(context).pop();
      _toast(context, '付好了，只动了账户余额，不重复扣预算');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = book.activeAccounts;
    return _SheetShell(
      title: '支付「${widget.item.name}」',
      subtitle: '${formatMinor(widget.item.amountMinor)} · 这笔钱在周期初已经预留过了',
      children: [
        const _FieldLabel('付款日期'),
        _dateField(
          context: context,
          date: _date,
          onPicked: (d) => setState(() => _date = d),
        ),
        const _FieldLabel('从哪个账户付'),
        for (final a in accounts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GestureDetector(
              onTap: () => setState(() => _accountId = a.id),
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  color: _accountId == a.id ? YC.sageSoft : YC.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _accountId == a.id ? YC.sage : YC.line,
                    width: _accountId == a.id ? 1.4 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Text(accountEmoji(a.type), style: const TextStyle(fontSize: 18)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        a.name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _accountId == a.id ? YC.sageDeep : YC.ink,
                        ),
                      ),
                    ),
                    Text(
                      formatMinor(book.accountBalance(a)),
                      style: TextStyle(fontSize: 12, color: YC.ink3),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: _PrimaryButton(
            text: '确认支付 ${formatMinor(widget.item.amountMinor)}',
            onTap: _pay,
          ),
        ),
      ],
    );
  }
}

/* ---------------- 储蓄记录 ---------------- */

Future<void> showSavingsSheet(
  BuildContext context,
  Store store, {
  required LedgerPeriod period,
  bool deposit = true,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x57302C26),
    builder: (_) => _SavingsSheet(store: store, period: period, deposit: deposit),
  );
}

class _SavingsSheet extends StatefulWidget {
  const _SavingsSheet({
    required this.store,
    required this.period,
    required this.deposit,
  });

  final Store store;
  final LedgerPeriod period;
  final bool deposit;

  @override
  State<_SavingsSheet> createState() => _SavingsSheetState();
}

class _SavingsSheetState extends State<_SavingsSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late bool _deposit;

  LedgerBook get book => widget.store.ledger;

  @override
  void initState() {
    super.initState();
    _deposit = widget.deposit;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final amount = parseAmountMinor(_amount.text);
    if (amount == null) {
      _toast(context, '金额要大于 0，最多两位小数');
      return;
    }
    try {
      book.addSavings(
        widget.period.id,
        amount,
        _deposit ? 'deposit' : 'withdrawal',
        note: _note.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      _toast(context, _deposit ? '存下一笔' : '取出一笔');
    } catch (e) {
      _toast(context, ledgerErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = book.savingsTotalOf(widget.period.id);
    return _SheetShell(
      title: '储蓄记录',
      subtitle: '只是记账：已存 ${formatMinor(saved)} / 目标 ${formatMinor(widget.period.savingsTargetMinor)}',
      children: [
        const _FieldLabel('类型'),
        _Warp(
          children: [
            _PickChip(
              label: '存一笔',
              selected: _deposit,
              onTap: () => setState(() => _deposit = true),
            ),
            _PickChip(
              label: '取一笔',
              selected: !_deposit,
              onTap: () => setState(() => _deposit = false),
            ),
          ],
        ),
        const _FieldLabel('金额'),
        _BoxedField(
          controller: _amount,
          hint: '0.00',
          prefix: '¥',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
        ),
        const _FieldLabel('备注（可不填）'),
        _BoxedField(controller: _note, hint: '例如 先存一点 / 急用取出', maxLength: 60),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
          child: Text(
            '储蓄记录不会动账户余额，只是看着自己存下了多少。',
            style: TextStyle(fontSize: 11, color: YC.ink3, height: 1.5),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: _PrimaryButton(text: _deposit ? '存下来' : '取出来', onTap: _save),
        ),
      ],
    );
  }
}
