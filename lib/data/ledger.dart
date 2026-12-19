import 'dart:math' as math;

import '../util/time.dart';

/* ------------------------------------------------------------------ *
 * 记账：模型 + 本地业务逻辑
 *
 * 口径和 pocket-ledger 保持一致：
 * - 金额一律用「分」的整数存，避免浮点误差；
 * - 交易是流水：撤销 = 状态改为 voided，不物理删除；
 * - 预算周期：初始预算 - 计划储蓄 - 固定支出预留 + 追加/扣减 = 可支配预算；
 * - 固定支出在周期初就预留掉，支付时只扣账户，不再重复扣预算；
 * - 每日额度支持 rollover（结余滚到次日）/ spread（结余平摊到剩下每天）/
 *   fixed（固定额度，不滚存不平摊）；
 * - 储蓄记录只是记账，不动账户余额。
 * ------------------------------------------------------------------ */

/* ---------------- 金额工具 ---------------- */

/// 123456 → ¥1,234.56
String formatMinor(int minor, {bool symbol = true}) {
  final neg = minor < 0;
  final abs = minor.abs();
  final yuan = (abs ~/ 100).toString();
  final cents = (abs % 100).toString().padLeft(2, '0');
  final buf = StringBuffer();
  for (var i = 0; i < yuan.length; i++) {
    if (i > 0 && (yuan.length - i) % 3 == 0) buf.write(',');
    buf.write(yuan[i]);
  }
  return '${neg ? '-' : ''}${symbol ? '¥' : ''}$buf.$cents';
}

/// +¥12.00 / -¥12.00
String formatMinorSigned(int minor) =>
    minor < 0 ? '-${formatMinor(minor.abs())}' : '+${formatMinor(minor)}';

/// 用户输入的金额（元）→ 分；最多两位小数，必须大于 0。不合法返回 null。
int? parseAmountMinor(String input) {
  final normalized = input.trim().replaceAll(RegExp(r'[¥￥,\s]'), '');
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(normalized)) return null;
  final parts = normalized.split('.');
  final yuan = int.tryParse(parts[0]);
  if (yuan == null) return null;
  final cents = parts.length > 1
      ? int.parse('${parts[1]}00'.substring(0, 2))
      : 0;
  final minor = yuan * 100 + cents;
  if (minor <= 0 || minor > 99999999999) return null;
  return minor;
}

/// 带符号金额（余额调整用），可为负，不能为 0。
int? parseSignedAmountMinor(String input) {
  final normalized = input.trim().replaceAll(RegExp(r'[¥￥,\s]'), '');
  if (!RegExp(r'^-?\d+(\.\d{1,2})?$').hasMatch(normalized)) return null;
  final negative = normalized.startsWith('-');
  final body = negative ? normalized.substring(1) : normalized;
  final parts = body.split('.');
  final yuan = int.tryParse(parts[0]);
  if (yuan == null) return null;
  final cents = parts.length > 1
      ? int.parse('${parts[1]}00'.substring(0, 2))
      : 0;
  final minor = yuan * 100 + cents;
  if (minor == 0 || minor > 99999999999) return null;
  return negative ? -minor : minor;
}

/// 输入框里回显金额：1234.5 → 12.34
String minorToInput(int minor) => (minor / 100).toStringAsFixed(2);

/* ---------------- 异常 ---------------- */

class LedgerException implements Exception {
  LedgerException(this.message);

  final String message;

  @override
  String toString() => message;
}

String ledgerErrorText(Object error) =>
    error is LedgerException ? error.message : '操作没成功，再试一次';

/* ---------------- 日期工具 ---------------- */

final _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

bool _isDate(String s) => _datePattern.hasMatch(s) && DateTime.tryParse(s) != null;

DateTime _parseDate(String s) => DateTime.parse(s);

String _addDays(String date, int days) {
  final d = _parseDate(date);
  return dayKey(DateTime(d.year, d.month, d.day + days));
}

int _diffDays(String from, String to) {
  final a = _parseDate(from);
  final b = _parseDate(to);
  return DateTime(b.year, b.month, b.day)
      .difference(DateTime(a.year, a.month, a.day))
      .inDays;
}

List<String> _datesBetween(String start, String end) {
  final list = <String>[];
  var cursor = start;
  var guard = 0;
  while (cursor.compareTo(end) <= 0 && guard < 800) {
    guard++;
    list.add(cursor);
    cursor = _addDays(cursor, 1);
  }
  return list;
}

int _monthDays(String month) {
  final parts = month.split('-');
  final y = int.parse(parts[0]);
  final m = int.parse(parts[1]);
  return DateTime(y, m + 1, 0).day;
}

String _shiftMonth(String month, int delta) {
  final parts = month.split('-');
  final d = DateTime(int.parse(parts[0]), int.parse(parts[1]) + delta, 1);
  return '${d.year}-${pad2(d.month)}';
}

String monthLabelCn(String month) {
  final parts = month.split('-');
  return '${parts[0]} 年 ${int.parse(parts[1])} 月';
}

String monthShortCn(String month) {
  final parts = month.split('-');
  return '${int.parse(parts[1])} 月';
}

/// 月份前后挪动，例如 2026-12 + 1 → 2027-01
String shiftLedgerMonth(String month, int delta) => _shiftMonth(month, delta);

/* ---------------- 模型 ---------------- */

class LedgerAccount {
  LedgerAccount({
    required this.id,
    required this.name,
    this.type = 'cash',
    this.initialMinor = 0,
    this.isDefault = false,
    this.active = true,
    this.note = '',
    this.createdAt = 0,
  });

  String id;
  String name;

  /// cash / bank / payment / custom
  String type;
  int initialMinor;
  bool isDefault;
  bool active;
  String note;
  int createdAt;

  String get typeLabel {
    switch (type) {
      case 'bank':
        return '银行卡';
      case 'payment':
        return '电子钱包';
      case 'custom':
        return '自定义';
      default:
        return '现金';
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'initialMinor': initialMinor,
        'isDefault': isDefault,
        'active': active,
        'note': note,
        'createdAt': createdAt,
      };

  factory LedgerAccount.fromJson(Map<String, dynamic> j) => LedgerAccount(
        id: j['id'] as String,
        name: (j['name'] ?? '账户') as String,
        type: (j['type'] ?? 'cash') as String,
        initialMinor: (j['initialMinor'] as num?)?.toInt() ?? 0,
        isDefault: j['isDefault'] as bool? ?? false,
        active: j['active'] as bool? ?? true,
        note: (j['note'] ?? '') as String,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class LedgerCategory {
  LedgerCategory({
    required this.id,
    required this.name,
    required this.type,
    this.emoji = '📦',
    this.color = 0xFFA9A29B,
    this.isSystem = false,
    this.sortOrder = 0,
  });

  String id;
  String name;

  /// expense / income
  String type;
  String emoji;
  int color;
  bool isSystem;
  int sortOrder;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'emoji': emoji,
        'color': color,
        'isSystem': isSystem,
        'sortOrder': sortOrder,
      };

  factory LedgerCategory.fromJson(Map<String, dynamic> j) => LedgerCategory(
        id: j['id'] as String,
        name: (j['name'] ?? '未分类') as String,
        type: (j['type'] ?? 'expense') as String,
        emoji: (j['emoji'] ?? '📦') as String,
        color: (j['color'] as num?)?.toInt() ?? 0xFFA9A29B,
        isSystem: j['isSystem'] as bool? ?? false,
        sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
      );
}

class LedgerTx {
  LedgerTx({
    required this.id,
    required this.type,
    required this.amountMinor,
    this.categoryId,
    required this.description,
    required this.date,
    this.fromAccountId,
    this.toAccountId,
    this.originalTxId,
    this.fixedExpenseId,
    this.includeInBudget = true,
    this.budgetPeriodId,
    this.budgetEffectMinor = 0,
    this.adjustmentAmountMinor,
    this.note = '',
    this.source = 'manual',
    this.status = 'active',
    this.createdAt = 0,
    this.voidedAt,
  });

  String id;

  /// expense / income / refund / transfer / balance_adjustment
  String type;
  int amountMinor;
  String? categoryId;
  String description;

  /// 业务日期 YYYY-MM-DD
  String date;
  String? fromAccountId;
  String? toAccountId;
  String? originalTxId;
  String? fixedExpenseId;
  bool includeInBudget;
  String? budgetPeriodId;

  /// 对预算的影响：支出为正、收入/退款为负、转账/调整为 0
  int budgetEffectMinor;

  /// 仅余额调整使用，带正负号
  int? adjustmentAmountMinor;
  String note;
  String source;

  /// active / voided
  String status;
  int createdAt;
  int? voidedAt;

  bool get isActive => status == 'active';
  bool get isVoided => status == 'voided';

  String get typeLabel {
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

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'amountMinor': amountMinor,
        'categoryId': categoryId,
        'description': description,
        'date': date,
        'fromAccountId': fromAccountId,
        'toAccountId': toAccountId,
        'originalTxId': originalTxId,
        'fixedExpenseId': fixedExpenseId,
        'includeInBudget': includeInBudget,
        'budgetPeriodId': budgetPeriodId,
        'budgetEffectMinor': budgetEffectMinor,
        'adjustmentAmountMinor': adjustmentAmountMinor,
        'note': note,
        'source': source,
        'status': status,
        'createdAt': createdAt,
        'voidedAt': voidedAt,
      };

  factory LedgerTx.fromJson(Map<String, dynamic> j) => LedgerTx(
        id: j['id'] as String,
        type: (j['type'] ?? 'expense') as String,
        amountMinor: (j['amountMinor'] as num?)?.toInt() ?? 0,
        categoryId: j['categoryId'] as String?,
        description: (j['description'] ?? '') as String,
        date: (j['date'] ?? dayKey(DateTime.now())) as String,
        fromAccountId: j['fromAccountId'] as String?,
        toAccountId: j['toAccountId'] as String?,
        originalTxId: j['originalTxId'] as String?,
        fixedExpenseId: j['fixedExpenseId'] as String?,
        includeInBudget: j['includeInBudget'] as bool? ?? true,
        budgetPeriodId: j['budgetPeriodId'] as String?,
        budgetEffectMinor: (j['budgetEffectMinor'] as num?)?.toInt() ?? 0,
        adjustmentAmountMinor: (j['adjustmentAmountMinor'] as num?)?.toInt(),
        note: (j['note'] ?? '') as String,
        source: (j['source'] ?? 'manual') as String,
        status: (j['status'] ?? 'active') as String,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
        voidedAt: (j['voidedAt'] as num?)?.toInt(),
      );
}

class LedgerPeriod {
  LedgerPeriod({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.initialFundsMinor,
    this.savingsTargetMinor = 0,
    this.extraFundsMinor = 0,
    this.status = 'active',
    this.carryMode = 'rollover',
    this.createdAt = 0,
  });

  String id;
  String name;
  String startDate;
  String endDate;
  int initialFundsMinor;
  int savingsTargetMinor;

  /// 追加为正、扣减为负
  int extraFundsMinor;

  /// active / ended
  String status;

  /// rollover / spread / fixed
  String carryMode;
  int createdAt;

  bool get isActive => status == 'active';

  String get carryLabel => switch (carryMode) {
        'spread' => '结余平摊',
        'fixed' => '固定额度',
        _ => '结余滚存',
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'startDate': startDate,
        'endDate': endDate,
        'initialFundsMinor': initialFundsMinor,
        'savingsTargetMinor': savingsTargetMinor,
        'extraFundsMinor': extraFundsMinor,
        'status': status,
        'carryMode': carryMode,
        'createdAt': createdAt,
      };

  factory LedgerPeriod.fromJson(Map<String, dynamic> j) => LedgerPeriod(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        startDate: (j['startDate'] ?? '') as String,
        endDate: (j['endDate'] ?? '') as String,
        initialFundsMinor: (j['initialFundsMinor'] as num?)?.toInt() ?? 0,
        savingsTargetMinor: (j['savingsTargetMinor'] as num?)?.toInt() ?? 0,
        extraFundsMinor: (j['extraFundsMinor'] as num?)?.toInt() ?? 0,
        status: (j['status'] ?? 'active') as String,
        carryMode: (j['carryMode'] ?? 'rollover') as String,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class LedgerFixedExpense {
  LedgerFixedExpense({
    required this.id,
    required this.periodId,
    required this.name,
    required this.amountMinor,
    this.categoryId,
    required this.plannedDate,
    this.status = 'planned',
    this.transactionId,
    this.createdAt = 0,
  });

  String id;
  String periodId;
  String name;
  int amountMinor;
  String? categoryId;
  String plannedDate;

  /// planned / paid / cancelled
  String status;
  String? transactionId;
  int createdAt;

  String get statusLabel {
    switch (status) {
      case 'paid':
        return '已支付';
      case 'cancelled':
        return '已取消';
      default:
        return '待支付';
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'periodId': periodId,
        'name': name,
        'amountMinor': amountMinor,
        'categoryId': categoryId,
        'plannedDate': plannedDate,
        'status': status,
        'transactionId': transactionId,
        'createdAt': createdAt,
      };

  factory LedgerFixedExpense.fromJson(Map<String, dynamic> j) =>
      LedgerFixedExpense(
        id: j['id'] as String,
        periodId: (j['periodId'] ?? '') as String,
        name: (j['name'] ?? '') as String,
        amountMinor: (j['amountMinor'] as num?)?.toInt() ?? 0,
        categoryId: j['categoryId'] as String?,
        plannedDate: (j['plannedDate'] ?? '') as String,
        status: (j['status'] ?? 'planned') as String,
        transactionId: j['transactionId'] as String?,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class LedgerSavingsRecord {
  LedgerSavingsRecord({
    required this.id,
    required this.periodId,
    required this.amountMinor,
    required this.type,
    required this.date,
    this.note = '',
    this.createdAt = 0,
  });

  String id;
  String periodId;
  int amountMinor;

  /// deposit / withdrawal
  String type;
  String date;
  String note;
  int createdAt;

  bool get isDeposit => type == 'deposit';

  Map<String, dynamic> toJson() => {
        'id': id,
        'periodId': periodId,
        'amountMinor': amountMinor,
        'type': type,
        'date': date,
        'note': note,
        'createdAt': createdAt,
      };

  factory LedgerSavingsRecord.fromJson(Map<String, dynamic> j) =>
      LedgerSavingsRecord(
        id: j['id'] as String,
        periodId: (j['periodId'] ?? '') as String,
        amountMinor: (j['amountMinor'] as num?)?.toInt() ?? 0,
        type: (j['type'] ?? 'deposit') as String,
        date: (j['date'] ?? '') as String,
        note: (j['note'] ?? '') as String,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class LedgerFundRecord {
  LedgerFundRecord({
    required this.id,
    required this.periodId,
    required this.amountMinor,
    required this.date,
    this.reason = '',
    this.createdAt = 0,
  });

  String id;
  String periodId;

  /// 正数 = 追加，负数 = 扣减
  int amountMinor;
  String date;
  String reason;
  int createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'periodId': periodId,
        'amountMinor': amountMinor,
        'date': date,
        'reason': reason,
        'createdAt': createdAt,
      };

  factory LedgerFundRecord.fromJson(Map<String, dynamic> j) => LedgerFundRecord(
        id: j['id'] as String,
        periodId: (j['periodId'] ?? '') as String,
        amountMinor: (j['amountMinor'] as num?)?.toInt() ?? 0,
        date: (j['date'] ?? '') as String,
        reason: (j['reason'] ?? '') as String,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      );
}

/* ---------------- 派生数据结构 ---------------- */

class LedgerDay {
  const LedgerDay({
    required this.date,
    required this.baseMinor,
    required this.plannedMinor,
    required this.carryInMinor,
    required this.availableMinor,
    required this.actualExpenseMinor,
    required this.remainingMinor,
  });

  final String date;
  final int baseMinor;
  final int plannedMinor;
  final int carryInMinor;
  final int availableMinor;
  final int actualExpenseMinor;
  final int remainingMinor;
}

class LedgerTodayOverview {
  const LedgerTodayOverview({
    required this.period,
    required this.day,
    required this.periodRemainingMinor,
    required this.periodRemainingDays,
    required this.availableBudgetMinor,
  });

  final LedgerPeriod period;
  final LedgerDay day;
  final int periodRemainingMinor;
  final int periodRemainingDays;
  final int availableBudgetMinor;
}

class LedgerCategorySlice {
  const LedgerCategorySlice({
    required this.categoryId,
    required this.name,
    required this.emoji,
    required this.color,
    required this.amountMinor,
    required this.count,
    required this.share,
  });

  final String? categoryId;
  final String name;
  final String emoji;
  final int color;
  final int amountMinor;
  final int count;
  final double share;
}

class LedgerMonthStats {
  const LedgerMonthStats({
    required this.month,
    required this.days,
    required this.elapsedDays,
    required this.expenseMinor,
    required this.incomeMinor,
    required this.refundMinor,
    required this.netSpendMinor,
    required this.expenseCount,
    required this.transactionCount,
    required this.activeDays,
    required this.avgDailyMinor,
    required this.largestMinor,
    required this.largestDesc,
    required this.largestCategoryName,
    required this.largestDate,
    required this.categories,
    required this.daily,
    required this.hasPrevious,
    required this.previousExpenseMinor,
    required this.expenseChange,
  });

  final String month;
  final int days;
  final int elapsedDays;
  final int expenseMinor;
  final int incomeMinor;
  final int refundMinor;
  final int netSpendMinor;
  final int expenseCount;
  final int transactionCount;
  final int activeDays;
  final int avgDailyMinor;
  final int largestMinor;
  final String largestDesc;
  final String? largestCategoryName;
  final String largestDate;
  final List<LedgerCategorySlice> categories;

  /// 每天支出（下标 0 = 1 号）
  final List<int> daily;
  final bool hasPrevious;
  final int previousExpenseMinor;
  final double? expenseChange;
}

class LedgerTrendPoint {
  const LedgerTrendPoint({
    required this.month,
    required this.label,
    required this.expenseMinor,
    required this.netSpendMinor,
  });

  final String month;
  final String label;
  final int expenseMinor;
  final int netSpendMinor;
}

/* ---------------- 账本 ---------------- */

class LedgerBook {
  LedgerBook({
    List<LedgerAccount>? accounts,
    List<LedgerCategory>? categories,
    List<LedgerTx>? txs,
    List<LedgerPeriod>? periods,
    List<LedgerFixedExpense>? fixedExpenses,
    List<LedgerSavingsRecord>? savings,
    List<LedgerFundRecord>? funds,
  })  : accounts = accounts ?? [],
        categories = categories ?? [],
        txs = txs ?? [],
        periods = periods ?? [],
        fixedExpenses = fixedExpenses ?? [],
        savings = savings ?? [],
        funds = funds ?? [];

  List<LedgerAccount> accounts;
  List<LedgerCategory> categories;
  List<LedgerTx> txs;
  List<LedgerPeriod> periods;
  List<LedgerFixedExpense> fixedExpenses;
  List<LedgerSavingsRecord> savings;
  List<LedgerFundRecord> funds;

  /// 每次改动后回调，Store 用它落盘 + 通知界面
  void Function()? onChange;

  static int _idSeq = 0;

  String _newId(String prefix) {
    _idSeq++;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idSeq';
  }

  void _touch() {
    onChange?.call();
  }

  String get todayKey => dayKey(DateTime.now());

  /* ---------------- 默认 / 演示数据 ---------------- */

  static const expenseCategorySeeds = [
    ('cat_food', '餐饮美食', '🍜', 0xFFE8A87C),
    ('cat_transport', '交通出行', '🚌', 0xFF7BA7BC),
    ('cat_shopping', '日常购物', '🛍️', 0xFFD98CAE),
    ('cat_study', '学习教育', '📚', 0xFF9B8EC4),
    ('cat_fun', '娱乐休闲', '🎮', 0xFFE0B354),
    ('cat_living', '生活用品', '🧴', 0xFF8AB98F),
    ('cat_health', '医疗健康', '💊', 0xFFC98B8B),
    ('cat_other', '其他', '📦', 0xFFA9A29B),
  ];

  static const incomeCategorySeeds = [
    ('cat_salary', '劳动收入', '💼', 0xFF6FA287),
    ('cat_funding', '资金补充', '💰', 0xFF7BA7BC),
    ('cat_gift', '礼金收入', '🎁', 0xFFD98CAE),
    ('cat_income_other', '其他收入', '🪙', 0xFFA9A29B),
  ];

  static List<LedgerCategory> _defaultCategories() {
    var order = 0;
    final list = <LedgerCategory>[];
    for (final seed in expenseCategorySeeds) {
      list.add(
        LedgerCategory(
          id: seed.$1,
          name: seed.$2,
          type: 'expense',
          emoji: seed.$3,
          color: seed.$4,
          isSystem: true,
          sortOrder: order++,
        ),
      );
    }
    for (final seed in incomeCategorySeeds) {
      list.add(
        LedgerCategory(
          id: seed.$1,
          name: seed.$2,
          type: 'income',
          emoji: seed.$3,
          color: seed.$4,
          isSystem: true,
          sortOrder: order++,
        ),
      );
    }
    return list;
  }

  static List<LedgerAccount> _defaultAccounts({bool demo = false}) => [
        LedgerAccount(
          id: 'acc_cash',
          name: '现金',
          type: 'cash',
          initialMinor: demo ? 32000 : 0,
          isDefault: true,
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
        LedgerAccount(
          id: 'acc_wechat',
          name: '微信支付',
          type: 'payment',
          initialMinor: demo ? 185050 : 0,
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
        LedgerAccount(
          id: 'acc_bank',
          name: '银行卡',
          type: 'bank',
          initialMinor: demo ? 1250000 : 0,
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
      ];

  /// 干净的起点：默认账户 + 默认分类，没有流水 / 预算 / 储蓄。
  factory LedgerBook.defaults() => LedgerBook(
        accounts: _defaultAccounts(),
        categories: _defaultCategories(),
      );

  /// 带一点当月示例流水的账本，给「重置演示数据」和首次体验用。
  factory LedgerBook.demo() {
    final now = DateTime.now();
    final book = LedgerBook.defaults();
    book.accounts = _defaultAccounts(demo: true);

    final month = '${now.year}-${pad2(now.month)}';
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    String d(int day) => '$month-${pad2(day.clamp(1, daysInMonth))}';
    final todayDay = now.day;
    final d0 = d(todayDay);
    final d1 = d(todayDay - 1);
    final d2 = d(todayDay - 2);
    final d3 = d(todayDay - 3);
    final d5 = d(todayDay - 5);
    final d8 = math.max(1, todayDay - 8);

    final period = LedgerPeriod(
      id: 'period_demo',
      name: '${now.month} 月生活预算',
      startDate: '$month-01',
      endDate: '$month-${pad2(daysInMonth)}',
      initialFundsMinor: 600000,
      savingsTargetMinor: 80000,
      status: 'active',
      carryMode: 'rollover',
      createdAt: now.millisecondsSinceEpoch,
    );
    book.periods.add(period);

    final rentDay = math.max(todayDay, math.min(25, daysInMonth));
    book.fixedExpenses.add(
      LedgerFixedExpense(
        id: 'fixed_rent',
        periodId: period.id,
        name: '房租',
        amountMinor: 220000,
        categoryId: 'cat_living',
        plannedDate: d(rentDay),
        createdAt: now.millisecondsSinceEpoch,
      ),
    );
    final phoneFee = LedgerFixedExpense(
      id: 'fixed_phone',
      periodId: period.id,
      name: '话费',
      amountMinor: 5900,
      categoryId: 'cat_living',
      plannedDate: d3,
      createdAt: now.millisecondsSinceEpoch,
    );
    book.fixedExpenses.add(phoneFee);

    // 本月流水
    book.addIncome(
      description: '工资',
      amountMinor: 850000,
      categoryId: 'cat_salary',
      accountId: 'acc_bank',
      date: d5,
      includeInBudget: false,
    );
    book.addIncome(
      description: '兼职收入',
      amountMinor: 30000,
      categoryId: 'cat_salary',
      accountId: 'acc_wechat',
      date: d3,
    );
    book.addExpense(
      description: '午饭·牛肉面',
      amountMinor: 3250,
      categoryId: 'cat_food',
      accountId: 'acc_cash',
      date: d0,
    );
    book.addExpense(
      description: '地铁通勤',
      amountMinor: 400,
      categoryId: 'cat_transport',
      accountId: 'acc_wechat',
      date: d0,
    );
    book.addExpense(
      description: '咖啡',
      amountMinor: 1800,
      categoryId: 'cat_food',
      accountId: 'acc_wechat',
      date: d1,
    );
    book.addExpense(
      description: '超市采购',
      amountMinor: 8640,
      categoryId: 'cat_shopping',
      accountId: 'acc_wechat',
      date: d1,
    );
    book.addExpense(
      description: '洗衣液',
      amountMinor: 2990,
      categoryId: 'cat_living',
      accountId: 'acc_wechat',
      date: d2,
    );
    book.addTransfer(
      fromAccountId: 'acc_bank',
      toAccountId: 'acc_wechat',
      amountMinor: 50000,
      date: d2,
      description: '转到微信零花',
    );
    final movie = book.addExpense(
      description: '电影票',
      amountMinor: 4500,
      categoryId: 'cat_fun',
      accountId: 'acc_wechat',
      date: d3,
    );
    book.addExpense(
      description: '买书',
      amountMinor: 5800,
      categoryId: 'cat_study',
      accountId: 'acc_wechat',
      date: d(d8),
    );
    book.addRefund(
      originalTxId: movie.id,
      amountMinor: 1500,
      accountId: 'acc_wechat',
      date: d0,
      note: '临时改场次退了差价',
    );
    book.payFixedExpense(phoneFee, 'acc_wechat', date: d3);
    book.addSavings(period.id, 20000, 'deposit', date: d1, note: '先存一点');

    // 上个月的几笔，用来看趋势
    final prevMonth = _shiftMonth(month, -1);
    final prevDays = _monthDays(prevMonth);
    book.addExpense(
      description: '上月聚餐',
      amountMinor: 12600,
      categoryId: 'cat_food',
      accountId: 'acc_wechat',
      date: '$prevMonth-${pad2(math.min(12, prevDays))}',
    );
    book.addExpense(
      description: '上月交通',
      amountMinor: 5200,
      categoryId: 'cat_transport',
      accountId: 'acc_wechat',
      date: '$prevMonth-${pad2(math.min(20, prevDays))}',
    );
    book.addExpense(
      description: '上月购物',
      amountMinor: 23800,
      categoryId: 'cat_shopping',
      accountId: 'acc_wechat',
      date: '$prevMonth-${pad2(math.min(26, prevDays))}',
    );
    return book;
  }

  Map<String, dynamic> toJson() => {
        'version': 1,
        'accounts': accounts.map((e) => e.toJson()).toList(),
        'categories': categories.map((e) => e.toJson()).toList(),
        'txs': txs.map((e) => e.toJson()).toList(),
        'periods': periods.map((e) => e.toJson()).toList(),
        'fixedExpenses': fixedExpenses.map((e) => e.toJson()).toList(),
        'savings': savings.map((e) => e.toJson()).toList(),
        'funds': funds.map((e) => e.toJson()).toList(),
      };

  static Map<String, dynamic> _map(dynamic value) =>
      Map<String, dynamic>.from(value as Map);

  static List<T> _list<T>(
    dynamic raw,
    T Function(Map<String, dynamic>) parse,
  ) {
    if (raw is! List) return [];
    final list = <T>[];
    for (final item in raw) {
      if (item is Map) list.add(parse(_map(item)));
    }
    return list;
  }

  /// 读备份 / 本地存档；没有或坏了就从默认账本开始（不丢默认账户和分类）。
  static LedgerBook fromJson(dynamic raw) {
    if (raw is! Map) return LedgerBook.defaults();
    try {
      final j = _map(raw);
      final book = LedgerBook(
        accounts: _list(j['accounts'], LedgerAccount.fromJson),
        categories: _list(j['categories'], LedgerCategory.fromJson),
        txs: _list(j['txs'], LedgerTx.fromJson),
        periods: _list(j['periods'], LedgerPeriod.fromJson),
        fixedExpenses: _list(j['fixedExpenses'], LedgerFixedExpense.fromJson),
        savings: _list(j['savings'], LedgerSavingsRecord.fromJson),
        funds: _list(j['funds'], LedgerFundRecord.fromJson),
      );
      if (book.accounts.isEmpty) book.accounts = _defaultAccounts();
      if (book.categories.isEmpty) book.categories = _defaultCategories();
      if (!book.accounts.any((a) => a.isDefault)) {
        book.accounts.first.isDefault = true;
      }
      return book;
    } catch (_) {
      return LedgerBook.defaults();
    }
  }

  /* ---------------- 查找 ---------------- */

  LedgerAccount? accountById(String? id) {
    if (id == null) return null;
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  LedgerCategory? categoryById(String? id) {
    if (id == null) return null;
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  LedgerTx? txById(String? id) {
    if (id == null) return null;
    for (final t in txs) {
      if (t.id == id) return t;
    }
    return null;
  }

  LedgerPeriod? periodById(String? id) {
    if (id == null) return null;
    for (final p in periods) {
      if (p.id == id) return p;
    }
    return null;
  }

  LedgerFixedExpense? fixedById(String? id) {
    if (id == null) return null;
    for (final f in fixedExpenses) {
      if (f.id == id) return f;
    }
    return null;
  }

  List<LedgerAccount> get activeAccounts =>
      accounts.where((a) => a.active).toList();

  LedgerAccount get defaultAccount {
    final active = activeAccounts;
    for (final a in active) {
      if (a.isDefault) return a;
    }
    if (active.isNotEmpty) return active.first;
    if (accounts.isNotEmpty) return accounts.first;
    // 理论上不会走到这里；兜底补一个现金账户
    final fallback = LedgerAccount(
      id: _newId('acc'),
      name: '现金',
      isDefault: true,
    );
    accounts.add(fallback);
    return fallback;
  }

  List<LedgerCategory> categoriesOf(String type) {
    final list = categories.where((c) => c.type == type).toList();
    list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }

  String accountName(String? id) => accountById(id)?.name ?? '未知账户';

  String categoryName(String? id) => categoryById(id)?.name ?? '未分类';

  String categoryEmoji(String? id) => categoryById(id)?.emoji ?? '📝';

  /* ---------------- 账户 ---------------- */

  int accountBalance(LedgerAccount account) {
    var sum = account.initialMinor;
    for (final tx in txs) {
      if (!tx.isActive) continue;
      switch (tx.type) {
        case 'expense':
          if (tx.fromAccountId == account.id) sum -= tx.amountMinor;
          break;
        case 'income':
        case 'refund':
          if (tx.toAccountId == account.id) sum += tx.amountMinor;
          break;
        case 'transfer':
          if (tx.fromAccountId == account.id) sum -= tx.amountMinor;
          if (tx.toAccountId == account.id) sum += tx.amountMinor;
          break;
        case 'balance_adjustment':
          if (tx.fromAccountId == account.id) {
            sum += tx.adjustmentAmountMinor ?? 0;
          }
          break;
      }
    }
    return sum;
  }

  int get totalBalance => accounts
      .where((a) => a.active)
      .fold<int>(0, (sum, a) => sum + accountBalance(a));

  /// 这个账户有没有任何流水（撤销的也算，避免账户余额口径悄悄变掉）
  bool accountInUse(String accountId) =>
      txs.any((t) => t.fromAccountId == accountId || t.toAccountId == accountId);

  LedgerAccount addAccount({
    required String name,
    String type = 'cash',
    int initialMinor = 0,
    String note = '',
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw LedgerException('给账户起个名字吧');
    if (trimmed.length > 20) throw LedgerException('账户名短一点，20 字以内');
    if (accounts.any((a) => a.active && a.name == trimmed)) {
      throw LedgerException('已经有叫「$trimmed」的账户了');
    }
    final account = LedgerAccount(
      id: _newId('acc'),
      name: trimmed,
      type: type,
      initialMinor: initialMinor,
      note: note.trim(),
      isDefault: accounts.isEmpty,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    accounts.add(account);
    _touch();
    return account;
  }

  void updateAccount(
    LedgerAccount account, {
    required String name,
    required String type,
    required int initialMinor,
    String note = '',
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw LedgerException('给账户起个名字吧');
    if (accounts.any((a) => a.id != account.id && a.name == trimmed)) {
      throw LedgerException('已经有叫「$trimmed」的账户了');
    }
    account.name = trimmed;
    account.type = type;
    account.initialMinor = initialMinor;
    account.note = note.trim();
    _touch();
  }

  void setDefaultAccount(LedgerAccount account) {
    if (!account.active) throw LedgerException('停用的账户不能设为默认');
    for (final a in accounts) {
      a.isDefault = a.id == account.id;
    }
    _touch();
  }

  void setAccountActive(LedgerAccount account, bool active) {
    if (!active && account.isDefault) {
      throw LedgerException('默认账户先别停用，换一个默认账户再试');
    }
    account.active = active;
    _touch();
  }

  void deleteAccount(LedgerAccount account) {
    if (accountInUse(account.id)) {
      throw LedgerException('这个账户还有交易记录，先撤销或改到别的账户');
    }
    accounts.removeWhere((a) => a.id == account.id);
    if (accounts.isNotEmpty && !accounts.any((a) => a.isDefault)) {
      accounts.first.isDefault = true;
    }
    _touch();
  }

  /* ---------------- 分类 ---------------- */

  LedgerCategory addCategory({
    required String name,
    required String type,
    String emoji = '🏷️',
    int color = 0xFFA9A29B,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw LedgerException('给分类起个名字吧');
    if (trimmed.length > 12) throw LedgerException('分类名短一点，12 字以内');
    if (categories.any((c) => c.type == type && c.name == trimmed)) {
      throw LedgerException('已经有了「$trimmed」这个分类');
    }
    final maxOrder = categories.fold<int>(
      -1,
      (prev, c) => c.sortOrder > prev ? c.sortOrder : prev,
    );
    final category = LedgerCategory(
      id: _newId('cat'),
      name: trimmed,
      type: type,
      emoji: emoji,
      color: color,
      sortOrder: maxOrder + 1,
    );
    categories.add(category);
    _touch();
    return category;
  }

  void updateCategory(
    LedgerCategory category, {
    required String name,
    required String emoji,
    required int color,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw LedgerException('给分类起个名字吧');
    if (trimmed.length > 12) throw LedgerException('分类名短一点，12 字以内');
    if (categories.any(
      (c) => c.id != category.id && c.type == category.type && c.name == trimmed,
    )) {
      throw LedgerException('已经有了「$trimmed」这个分类');
    }
    category.name = trimmed;
    category.emoji = emoji;
    category.color = color;
    _touch();
  }

  void deleteCategory(LedgerCategory category) {
    categories.removeWhere((c) => c.id == category.id);
    for (final tx in txs) {
      if (tx.categoryId == category.id) tx.categoryId = null;
    }
    for (final fe in fixedExpenses) {
      if (fe.categoryId == category.id) fe.categoryId = null;
    }
    _touch();
  }

  /* ---------------- 预算周期 ---------------- */

  LedgerPeriod? activePeriodOn(String date) {
    final list = periods
        .where(
          (p) =>
              p.status == 'active' &&
              date.compareTo(p.startDate) >= 0 &&
              date.compareTo(p.endDate) <= 0,
        )
        .toList();
    if (list.isEmpty) return null;
    list.sort((a, b) => b.startDate.compareTo(a.startDate));
    return list.first;
  }

  LedgerPeriod? get currentPeriod => activePeriodOn(todayKey);

  int fixedReserveOf(LedgerPeriod period) => fixedExpenses
      .where((f) => f.periodId == period.id && f.status != 'cancelled')
      .fold<int>(0, (sum, f) => sum + f.amountMinor);

  /// 初始预算 - 计划储蓄 - 固定支出预留 + 追加/扣减
  int availableBudgetOf(LedgerPeriod period) =>
      period.initialFundsMinor -
      period.savingsTargetMinor -
      fixedReserveOf(period) +
      period.extraFundsMinor;

  /// 本期剩余 = 可支配预算 - 本期流水对预算的净影响
  int periodRemainingOf(LedgerPeriod period) {
    var spent = 0;
    for (final tx in txs) {
      if (tx.isActive && tx.budgetPeriodId == period.id) {
        spent += tx.budgetEffectMinor;
      }
    }
    return availableBudgetOf(period) - spent;
  }

  LedgerPeriod createPeriod({
    required String name,
    required String startDate,
    required String endDate,
    required int initialFundsMinor,
    int savingsTargetMinor = 0,
    String carryMode = 'rollover',
  }) {
    if (!_isDate(startDate) || !_isDate(endDate)) {
      throw LedgerException('日期格式不对');
    }
    if (startDate.compareTo(endDate) > 0) {
      throw LedgerException('结束日期不能早于开始日期');
    }
    if (_diffDays(startDate, endDate) + 1 > 400) {
      throw LedgerException('单个预算周期最长 400 天');
    }
    if (initialFundsMinor <= 0) throw LedgerException('初始预算要大于 0');
    if (savingsTargetMinor < 0) throw LedgerException('计划储蓄不能为负');
    if (savingsTargetMinor > initialFundsMinor) {
      throw LedgerException('计划储蓄不能超过初始预算');
    }
    final overlap = periods.any(
      (p) =>
          p.status == 'active' &&
          !(p.endDate.compareTo(startDate) < 0 ||
              p.startDate.compareTo(endDate) > 0),
    );
    if (overlap) throw LedgerException('这段时间已经有进行中的预算周期了');
    final period = LedgerPeriod(
      id: _newId('period'),
      name: name.trim().isEmpty ? '$startDate ~ $endDate' : name.trim(),
      startDate: startDate,
      endDate: endDate,
      initialFundsMinor: initialFundsMinor,
      savingsTargetMinor: savingsTargetMinor,
      carryMode: carryMode == 'spread'
          ? 'spread'
          : (carryMode == 'fixed' ? 'fixed' : 'rollover'),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    periods.add(period);
    _touch();
    return period;
  }

  void endPeriod(LedgerPeriod period) {
    if (!period.isActive) return;
    period.status = 'ended';
    _touch();
  }

  void addFunds(
    LedgerPeriod period, {
    required int amountMinor,
    required bool addition,
    String reason = '',
  }) {
    if (!period.isActive) throw LedgerException('只能调整进行中的周期');
    if (amountMinor <= 0) throw LedgerException('金额要大于 0');
    if (!addition && amountMinor > availableBudgetOf(period)) {
      throw LedgerException(
        '可支配预算只剩 ${formatMinor(availableBudgetOf(period))}，扣不了这么多',
      );
    }
    period.extraFundsMinor += addition ? amountMinor : -amountMinor;
    funds.add(
      LedgerFundRecord(
        id: _newId('fund'),
        periodId: period.id,
        amountMinor: addition ? amountMinor : -amountMinor,
        date: todayKey,
        reason: reason.trim(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    _touch();
  }

  /* ---------------- 固定支出 ---------------- */

  LedgerFixedExpense addFixedExpense({
    required String periodId,
    required String name,
    required int amountMinor,
    required String plannedDate,
    String? categoryId,
  }) {
    final period = periodById(periodId);
    if (period == null || !period.isActive) {
      throw LedgerException('只能往进行中的预算周期里添加固定支出');
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw LedgerException('给固定支出起个名字吧');
    if (amountMinor <= 0) throw LedgerException('金额要大于 0');
    if (!_isDate(plannedDate) ||
        plannedDate.compareTo(period.startDate) < 0 ||
        plannedDate.compareTo(period.endDate) > 0) {
      throw LedgerException('预留日期要落在本期内');
    }
    if (amountMinor > availableBudgetOf(period)) {
      throw LedgerException(
        '可支配预算只剩 ${formatMinor(availableBudgetOf(period))}，不够预留这笔',
      );
    }
    final item = LedgerFixedExpense(
      id: _newId('fixed'),
      periodId: period.id,
      name: trimmed,
      amountMinor: amountMinor,
      categoryId: categoryId,
      plannedDate: plannedDate,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    fixedExpenses.add(item);
    _touch();
    return item;
  }

  void updateFixedExpense(
    LedgerFixedExpense item, {
    required String name,
    required int amountMinor,
    required String plannedDate,
    String? categoryId,
  }) {
    if (item.status != 'planned') throw LedgerException('已经支付过的固定支出不能改');
    final period = periodById(item.periodId);
    if (period == null) throw LedgerException('预算周期不存在');
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw LedgerException('给固定支出起个名字吧');
    if (amountMinor <= 0) throw LedgerException('金额要大于 0');
    if (!_isDate(plannedDate) ||
        plannedDate.compareTo(period.startDate) < 0 ||
        plannedDate.compareTo(period.endDate) > 0) {
      throw LedgerException('预留日期要落在本期内');
    }
    final room = availableBudgetOf(period) + item.amountMinor;
    if (amountMinor > room) {
      throw LedgerException('可支配预算不够预留 ${formatMinor(amountMinor)}');
    }
    item
      ..name = trimmed
      ..amountMinor = amountMinor
      ..plannedDate = plannedDate
      ..categoryId = categoryId;
    _touch();
  }

  void deleteFixedExpense(LedgerFixedExpense item) {
    if (item.status == 'paid') {
      throw LedgerException('已经支付过了，先撤销那笔支出');
    }
    fixedExpenses.removeWhere((f) => f.id == item.id);
    _touch();
  }

  LedgerTx payFixedExpense(
    LedgerFixedExpense item,
    String accountId, {
    String? date,
  }) {
    if (item.status == 'paid') throw LedgerException('这笔已经支付过了');
    if (item.status == 'cancelled') throw LedgerException('这笔已取消');
    final account = accountById(accountId);
    if (account == null || !account.active) throw LedgerException('选一个能用的账户');
    final payDate = date ?? todayKey;
    if (!_isDate(payDate)) throw LedgerException('日期格式不对');
    final period = activePeriodOn(payDate);
    final tx = LedgerTx(
      id: _newId('tx'),
      type: 'expense',
      amountMinor: item.amountMinor,
      categoryId: item.categoryId,
      description: item.name,
      date: payDate,
      fromAccountId: account.id,
      fixedExpenseId: item.id,
      includeInBudget: false,
      budgetPeriodId: period?.id,
      budgetEffectMinor: 0,
      note: '固定支出支付（周期初已预留）',
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    txs.add(tx);
    item
      ..status = 'paid'
      ..transactionId = tx.id;
    _touch();
    return tx;
  }

  /* ---------------- 储蓄记录 ---------------- */

  int savingsTotalOf(String periodId) => savings
      .where((s) => s.periodId == periodId)
      .fold<int>(0, (sum, s) => sum + (s.isDeposit ? s.amountMinor : -s.amountMinor));

  List<LedgerSavingsRecord> savingsOf(String periodId) {
    final list = savings.where((s) => s.periodId == periodId).toList();
    list.sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  void addSavings(
    String periodId,
    int amountMinor,
    String type, {
    String? date,
    String note = '',
  }) {
    final period = periodById(periodId);
    if (period == null || !period.isActive) {
      throw LedgerException('只能往进行中的周期里存钱');
    }
    if (amountMinor <= 0) throw LedgerException('金额要大于 0');
    if (type != 'deposit' && type != 'withdrawal') {
      throw LedgerException('类型不对');
    }
    if (type == 'withdrawal' && amountMinor > savingsTotalOf(periodId)) {
      throw LedgerException(
        '已存 ${formatMinor(savingsTotalOf(periodId))}，取不出这么多',
      );
    }
    final day = date ?? todayKey;
    if (!_isDate(day)) throw LedgerException('日期格式不对');
    savings.add(
      LedgerSavingsRecord(
        id: _newId('saving'),
        periodId: periodId,
        amountMinor: amountMinor,
        type: type,
        date: day,
        note: note.trim(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    _touch();
  }

  void deleteSavings(LedgerSavingsRecord record) {
    savings.removeWhere((s) => s.id == record.id);
    _touch();
  }

  /* ---------------- 流水 ---------------- */

  void _requireDate(String date) {
    if (!_isDate(date)) throw LedgerException('日期格式不对');
  }

  LedgerAccount _requireAccount(String? id, {String label = '账户'}) {
    final account = accountById(id);
    if (account == null) throw LedgerException('先选一个$label');
    if (!account.active) throw LedgerException('账户「${account.name}」已停用');
    return account;
  }

  String _requireText(String text, String hint) {
    final t = text.trim();
    if (t.isEmpty) throw LedgerException(hint);
    if (t.length > 100) throw LedgerException('描述短一点，100 字以内');
    return t;
  }

  void _requireAmount(int amountMinor) {
    if (amountMinor <= 0) throw LedgerException('金额要大于 0');
  }

  int _effectFor(LedgerTx tx) {
    if (tx.fixedExpenseId != null) return 0;
    if (tx.budgetPeriodId == null) return 0;
    if (!tx.includeInBudget) return 0;
    switch (tx.type) {
      case 'expense':
        return tx.amountMinor;
      case 'income':
        return -tx.amountMinor;
      case 'refund':
        if (tx.originalTxId != null) {
          final original = txById(tx.originalTxId);
          if (original == null || original.budgetPeriodId != tx.budgetPeriodId) {
            return 0;
          }
          // 固定支出支付时本来就没扣预算，退款也不该把预算加回来
          if (!original.includeInBudget || original.fixedExpenseId != null) {
            return 0;
          }
        }
        return -tx.amountMinor;
      default:
        return 0;
    }
  }

  void _refreshEffect(LedgerTx tx) {
    final period = activePeriodOn(tx.date);
    tx.budgetPeriodId = period?.id;
    tx.budgetEffectMinor = _effectFor(tx);
  }

  LedgerTx addExpense({
    required String description,
    required int amountMinor,
    String? categoryId,
    String? accountId,
    required String date,
    String note = '',
    bool includeInBudget = true,
    String source = 'manual',
  }) {
    final desc = _requireText(description, '填一下这笔钱花在哪儿');
    _requireAmount(amountMinor);
    _requireDate(date);
    final account = _requireAccount(accountId, label: '付款账户');
    final tx = LedgerTx(
      id: _newId('tx'),
      type: 'expense',
      amountMinor: amountMinor,
      categoryId: categoryId,
      description: desc,
      date: date,
      fromAccountId: account.id,
      includeInBudget: includeInBudget,
      note: note.trim(),
      source: source,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    _refreshEffect(tx);
    txs.add(tx);
    _touch();
    return tx;
  }

  LedgerTx addIncome({
    required String description,
    required int amountMinor,
    String? categoryId,
    String? accountId,
    required String date,
    String note = '',
    bool includeInBudget = true,
    String source = 'manual',
  }) {
    final desc = _requireText(description, '填一下这笔钱从哪儿来');
    _requireAmount(amountMinor);
    _requireDate(date);
    final account = _requireAccount(accountId, label: '收款账户');
    final tx = LedgerTx(
      id: _newId('tx'),
      type: 'income',
      amountMinor: amountMinor,
      categoryId: categoryId,
      description: desc,
      date: date,
      toAccountId: account.id,
      includeInBudget: includeInBudget,
      note: note.trim(),
      source: source,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    _refreshEffect(tx);
    txs.add(tx);
    _touch();
    return tx;
  }

  int activeRefundTotal(String expenseTxId) => txs
      .where(
        (t) =>
            t.isActive && t.type == 'refund' && t.originalTxId == expenseTxId,
      )
      .fold<int>(0, (sum, t) => sum + t.amountMinor);

  LedgerTx addRefund({
    String? originalTxId,
    required int amountMinor,
    String? accountId,
    String? date,
    String description = '',
    String note = '',
    bool includeInBudget = true,
  }) {
    _requireAmount(amountMinor);
    LedgerTx? original;
    if (originalTxId != null) {
      original = txById(originalTxId);
      if (original == null ||
          original.type != 'expense' ||
          !original.isActive) {
        throw LedgerException('只能对有效的支出退款');
      }
      final refunded = activeRefundTotal(original.id);
      if (refunded + amountMinor > original.amountMinor) {
        throw LedgerException(
          '退款不能超过原支出（最多还能退 ${formatMinor(original.amountMinor - refunded)}）',
        );
      }
    }
    final day = date ?? todayKey;
    _requireDate(day);
    final target = _requireAccount(
      accountId ?? original?.fromAccountId,
      label: '退款到账账户',
    );
    final desc = _requireText(
      description.trim().isEmpty
          ? (original == null ? '退款' : '退款：${original.description}')
          : description,
      '填一下这笔退款是什么',
    );
    final tx = LedgerTx(
      id: _newId('tx'),
      type: 'refund',
      amountMinor: amountMinor,
      categoryId: original?.categoryId,
      description: desc,
      date: day,
      toAccountId: target.id,
      originalTxId: original?.id,
      includeInBudget: includeInBudget,
      note: note.trim(),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    _refreshEffect(tx);
    txs.add(tx);
    _touch();
    return tx;
  }

  LedgerTx addTransfer({
    required String fromAccountId,
    required String toAccountId,
    required int amountMinor,
    required String date,
    String description = '转账',
    String note = '',
  }) {
    _requireAmount(amountMinor);
    _requireDate(date);
    final from = _requireAccount(fromAccountId, label: '转出账户');
    final to = _requireAccount(toAccountId, label: '转入账户');
    if (from.id == to.id) throw LedgerException('转出和转入不能是同一个账户');
    final desc = description.trim().isEmpty ? '转账' : description.trim();
    final tx = LedgerTx(
      id: _newId('tx'),
      type: 'transfer',
      amountMinor: amountMinor,
      description: desc,
      date: date,
      fromAccountId: from.id,
      toAccountId: to.id,
      note: note.trim(),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    _refreshEffect(tx);
    txs.add(tx);
    _touch();
    return tx;
  }

  LedgerTx addBalanceAdjustment({
    required String accountId,
    required int adjustmentMinor,
    required String date,
    String description = '余额调整',
    String note = '',
  }) {
    if (adjustmentMinor == 0) throw LedgerException('调整金额不能为 0');
    _requireDate(date);
    final account = _requireAccount(accountId, label: '账户');
    final desc = description.trim().isEmpty ? '余额调整' : description.trim();
    final tx = LedgerTx(
      id: _newId('tx'),
      type: 'balance_adjustment',
      amountMinor: adjustmentMinor.abs(),
      description: desc,
      date: date,
      fromAccountId: account.id,
      adjustmentAmountMinor: adjustmentMinor,
      note: note.trim(),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    _refreshEffect(tx);
    txs.add(tx);
    _touch();
    return tx;
  }

  /// 修改一笔有效流水。转账 / 余额调整也能改。
  void updateTransaction(
    LedgerTx tx, {
    required int amountMinor,
    required int? adjustmentMinor,
    required String description,
    required String date,
    required String? fromAccountId,
    required String? toAccountId,
    String? categoryId,
    required bool includeInBudget,
    required String note,
  }) {
    if (!tx.isActive) throw LedgerException('已撤销的交易不能再修改');
    _requireDate(date);
    final desc = _requireText(description, '描述不能为空');
    switch (tx.type) {
      case 'expense':
        _requireAmount(amountMinor);
        final refunded = activeRefundTotal(tx.id);
        if (refunded > 0 && amountMinor < refunded) {
          throw LedgerException(
            '这笔已有 ${formatMinor(refunded)} 退款，金额不能改得比退款还少',
          );
        }
        final account = _requireAccount(fromAccountId, label: '付款账户');
        tx
          ..amountMinor = amountMinor
          ..description = desc
          ..date = date
          ..fromAccountId = account.id
          ..categoryId = categoryId
          ..includeInBudget = includeInBudget
          ..note = note.trim();
        _refreshEffect(tx);
        for (final refund in txs.where(
          (t) => t.isActive && t.type == 'refund' && t.originalTxId == tx.id,
        )) {
          _refreshEffect(refund);
        }
        break;
      case 'income':
        _requireAmount(amountMinor);
        final account = _requireAccount(toAccountId, label: '收款账户');
        tx
          ..amountMinor = amountMinor
          ..description = desc
          ..date = date
          ..toAccountId = account.id
          ..categoryId = categoryId
          ..includeInBudget = includeInBudget
          ..note = note.trim();
        _refreshEffect(tx);
        break;
      case 'refund':
        _requireAmount(amountMinor);
        final target = _requireAccount(toAccountId, label: '退款到账账户');
        final original = txById(tx.originalTxId);
        if (original != null) {
          final others = activeRefundTotal(original.id) - tx.amountMinor;
          if (others + amountMinor > original.amountMinor) {
            throw LedgerException(
              '退款不能超过原支出（最多还能退 ${formatMinor(original.amountMinor - others)}）',
            );
          }
        }
        tx
          ..amountMinor = amountMinor
          ..description = desc
          ..date = date
          ..toAccountId = target.id
          ..includeInBudget = includeInBudget
          ..note = note.trim();
        _refreshEffect(tx);
        break;
      case 'transfer':
        _requireAmount(amountMinor);
        final from = _requireAccount(fromAccountId, label: '转出账户');
        final to = _requireAccount(toAccountId, label: '转入账户');
        if (from.id == to.id) throw LedgerException('转出和转入不能是同一个账户');
        tx
          ..amountMinor = amountMinor
          ..description = desc
          ..date = date
          ..fromAccountId = from.id
          ..toAccountId = to.id
          ..note = note.trim();
        _refreshEffect(tx);
        break;
      case 'balance_adjustment':
        final adj = adjustmentMinor ?? 0;
        if (adj == 0) throw LedgerException('调整金额不能为 0');
        final account = _requireAccount(fromAccountId, label: '账户');
        tx
          ..amountMinor = adj.abs()
          ..adjustmentAmountMinor = adj
          ..description = desc
          ..date = date
          ..fromAccountId = account.id
          ..note = note.trim();
        _refreshEffect(tx);
        break;
      default:
        throw LedgerException('这种交易暂不支持修改');
    }
    _touch();
  }

  /// 撤销一笔流水：记录保留，状态改成 voided。
  void voidTransaction(LedgerTx tx) {
    if (!tx.isActive) throw LedgerException('这笔已经撤销了');
    if (tx.type == 'expense' && activeRefundTotal(tx.id) > 0) {
      final hasRefund = txs.any(
        (t) => t.isActive && t.type == 'refund' && t.originalTxId == tx.id,
      );
      if (hasRefund) {
        throw LedgerException('这笔支出还有退款记录，先撤销退款再撤销它');
      }
    }
    tx
      ..status = 'voided'
      ..voidedAt = DateTime.now().millisecondsSinceEpoch;
    if (tx.fixedExpenseId != null) {
      final fe = fixedById(tx.fixedExpenseId);
      if (fe != null && fe.status == 'paid' && fe.transactionId == tx.id) {
        fe
          ..status = 'planned'
          ..transactionId = null;
      }
    }
    _touch();
  }

  /// 某个账户最近一段时间有哪些支出可以退款（按日期倒序）
  List<LedgerTx> refundableExpenses() {
    final list = txs
        .where(
          (t) =>
              t.isActive &&
              t.type == 'expense' &&
              activeRefundTotal(t.id) < t.amountMinor,
        )
        .toList();
    list.sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  /* ---------------- 预算每日明细 ---------------- */

  List<int> _allocate(int total, int n) {
    if (n <= 0) return const [];
    final base = total ~/ n;
    final remainder = total % n;
    return List<int>.generate(n, (i) => base + (i < remainder ? 1 : 0));
  }

  List<LedgerDay> computeDays(LedgerPeriod period) {
    final dates = _datesBetween(period.startDate, period.endDate);
    final n = dates.length;
    if (n == 0) return const [];

    final effectByDate = <String, int>{};
    final expenseOnlyByDate = <String, int>{};
    final incomeByDate = <String, int>{};
    for (final tx in txs) {
      if (!tx.isActive || tx.budgetPeriodId != period.id) continue;
      effectByDate[tx.date] = (effectByDate[tx.date] ?? 0) + tx.budgetEffectMinor;
      if (tx.type == 'income' && tx.includeInBudget && tx.budgetEffectMinor < 0) {
        incomeByDate[tx.date] =
            (incomeByDate[tx.date] ?? 0) + tx.budgetEffectMinor.abs();
      } else {
        expenseOnlyByDate[tx.date] =
            (expenseOnlyByDate[tx.date] ?? 0) + tx.budgetEffectMinor;
      }
    }

    final available = availableBudgetOf(period);
    final days = <LedgerDay>[];
    if (period.carryMode == 'spread') {
      var pool = available;
      for (var i = 0; i < n; i++) {
        final date = dates[i];
        pool += incomeByDate[date] ?? 0;
        final remainingDays = n - i;
        final planned = pool > 0 ? _allocate(pool, remainingDays).first : 0;
        final actual = expenseOnlyByDate[date] ?? 0;
        final remaining = planned - actual;
        days.add(
          LedgerDay(
            date: date,
            baseMinor: planned,
            plannedMinor: planned,
            carryInMinor: 0,
            availableMinor: planned,
            actualExpenseMinor: actual,
            remainingMinor: remaining,
          ),
        );
        pool -= actual;
      }
      return days;
    }

    // fixed：每天只花当天均分到的额度，没花完不滚到明天，也不重摊
    if (period.carryMode == 'fixed') {
      final base = _allocate(available > 0 ? available : 0, n);
      for (var i = 0; i < n; i++) {
        final date = dates[i];
        final planned = base[i];
        final actual = effectByDate[date] ?? 0;
        days.add(
          LedgerDay(
            date: date,
            baseMinor: planned,
            plannedMinor: planned,
            carryInMinor: 0,
            availableMinor: planned,
            actualExpenseMinor: actual,
            remainingMinor: planned - actual,
          ),
        );
      }
      return days;
    }

    // rollover：每天额度固定，没花完的结余滚到次日
    final base = _allocate(available > 0 ? available : 0, n);
    var carry = 0;
    for (var i = 0; i < n; i++) {
      final date = dates[i];
      final planned = base[i];
      final actual = effectByDate[date] ?? 0;
      final avail = planned + carry;
      final remaining = avail - actual;
      days.add(
        LedgerDay(
          date: date,
          baseMinor: planned,
          plannedMinor: planned,
          carryInMinor: avail - planned,
          availableMinor: avail,
          actualExpenseMinor: actual,
          remainingMinor: remaining,
        ),
      );
      carry = remaining;
    }
    return days;
  }

  LedgerTodayOverview? overviewForToday() {
    final today = todayKey;
    final period = activePeriodOn(today);
    if (period == null) return null;
    final days = computeDays(period);
    LedgerDay? day;
    for (final d in days) {
      if (d.date == today) day = d;
    }
    day ??= days.isEmpty ? null : days.last;
    if (day == null) return null;
    var remainingDays = 0;
    for (final d in days) {
      if (d.date.compareTo(today) >= 0) remainingDays++;
    }
    return LedgerTodayOverview(
      period: period,
      day: day,
      periodRemainingMinor: periodRemainingOf(period),
      periodRemainingDays: remainingDays,
      availableBudgetMinor: availableBudgetOf(period),
    );
  }

  /* ---------------- 统计 ---------------- */

  LedgerMonthStats monthStats(String month) {
    final today = todayKey;
    final todayMonth = today.substring(0, 7);
    final days = _monthDays(month);
    final start = '$month-01';
    final end = '$month-${pad2(days)}';

    var expense = 0;
    var income = 0;
    var refund = 0;
    var expenseCount = 0;
    var txCount = 0;
    final byCategory = <String, _CatBucket>{};
    final byDay = <int, int>{};
    var largest = 0;
    String largestDesc = '';
    String? largestCategory;
    String largestDate = '';

    for (final tx in txs) {
      if (!tx.isActive) continue;
      if (tx.type != 'expense' && tx.type != 'income' && tx.type != 'refund') {
        continue;
      }
      if (tx.date.compareTo(start) < 0 || tx.date.compareTo(end) > 0) continue;
      txCount++;
      if (tx.type == 'income') {
        income += tx.amountMinor;
      } else if (tx.type == 'refund') {
        refund += tx.amountMinor;
      } else {
        expense += tx.amountMinor;
        expenseCount++;
        final key = tx.categoryId ?? '__none__';
        final entry = byCategory.putIfAbsent(key, () => _CatBucket(tx.categoryId));
        entry.amount += tx.amountMinor;
        entry.count++;
        final day = int.parse(tx.date.substring(8, 10));
        byDay[day] = (byDay[day] ?? 0) + tx.amountMinor;
        if (tx.amountMinor > largest) {
          largest = tx.amountMinor;
          largestDesc = tx.description;
          largestCategory = categoryById(tx.categoryId)?.name;
          largestDate = tx.date;
        }
      }
    }

    final slices = byCategory.values.map((entry) {
      final category = categoryById(entry.categoryId);
      return LedgerCategorySlice(
        categoryId: entry.categoryId,
        name: category?.name ?? '未分类',
        emoji: category?.emoji ?? '📝',
        color: category?.color ?? 0xFFA9A29B,
        amountMinor: entry.amount,
        count: entry.count,
        share: expense > 0 ? entry.amount / expense : 0,
      );
    }).toList()
      ..sort((a, b) => b.amountMinor.compareTo(a.amountMinor));

    final daily = List<int>.generate(days, (i) => byDay[i + 1] ?? 0);

    final elapsedDays = month == todayMonth
        ? int.parse(today.substring(8, 10))
        : (month.compareTo(todayMonth) < 0 ? days : 0);

    // 上月对比
    final prevMonth = _shiftMonth(month, -1);
    final prevStart = '$prevMonth-01';
    final prevEnd = '$prevMonth-${pad2(_monthDays(prevMonth))}';
    var prevExpense = 0;
    var prevCount = 0;
    for (final tx in txs) {
      if (!tx.isActive) continue;
      if (tx.type != 'expense' && tx.type != 'income' && tx.type != 'refund') {
        continue;
      }
      if (tx.date.compareTo(prevStart) < 0 || tx.date.compareTo(prevEnd) > 0) {
        continue;
      }
      prevCount++;
      if (tx.type == 'expense') prevExpense += tx.amountMinor;
    }

    return LedgerMonthStats(
      month: month,
      days: days,
      elapsedDays: elapsedDays,
      expenseMinor: expense,
      incomeMinor: income,
      refundMinor: refund,
      netSpendMinor: expense - refund,
      expenseCount: expenseCount,
      transactionCount: txCount,
      activeDays: byDay.length,
      avgDailyMinor: elapsedDays > 0 ? (expense / elapsedDays).round() : 0,
      largestMinor: largest,
      largestDesc: largestDesc,
      largestCategoryName: largestCategory,
      largestDate: largestDate,
      categories: slices,
      daily: daily,
      hasPrevious: prevCount > 0,
      previousExpenseMinor: prevExpense,
      expenseChange: prevExpense > 0
          ? (expense - prevExpense) / prevExpense
          : null,
    );
  }

  List<LedgerTrendPoint> trend(int months, String endMonth) {
    final points = <LedgerTrendPoint>[];
    for (var i = months - 1; i >= 0; i--) {
      final m = _shiftMonth(endMonth, -i);
      final stats = monthStats(m);
      points.add(
        LedgerTrendPoint(
          month: m,
          label: monthShortCn(m),
          expenseMinor: stats.expenseMinor,
          netSpendMinor: stats.netSpendMinor,
        ),
      );
    }
    return points;
  }

  List<LedgerTx> transactions({
    String? type,
    bool includeVoided = false,
  }) {
    final list = txs.where((t) {
      if (!includeVoided && !t.isActive) return false;
      if (type != null && type.isNotEmpty && t.type != type) return false;
      return true;
    }).toList();
    list.sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  List<LedgerFundRecord> fundsOf(String periodId) {
    final list = funds.where((f) => f.periodId == periodId).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }
}

class _CatBucket {
  _CatBucket(this.categoryId);

  final String? categoryId;
  int amount = 0;
  int count = 0;
}
