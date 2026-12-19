import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../data/store.dart';
import '../theme/tokens.dart';
import '../util/time.dart';
import 'ledger_sheets.dart';
import 'widgets.dart';

/* ------------------------------------------------------------------ *
 * 记账页：概览 / 明细 / 预算 / 设置
 * ------------------------------------------------------------------ */

Future<void> openLedger(BuildContext context, Store store) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => LedgerPage(store: store)),
  );
}

/// 从任意页面走「记一笔」：先选类型，再填表单。
Future<void> startLedgerEntry(BuildContext context, Store store) async {
  final type = await showLedgerTxTypePicker(context);
  if (type == null || !context.mounted) return;
  if (type == 'refund' && store.ledger.refundableExpenses().isEmpty) {
    showToast(context, '还没有可以退款的支出，先记一笔支出吧');
    return;
  }
  await showLedgerTxSheet(context, store, type: type);
}

class LedgerPage extends StatefulWidget {
  const LedgerPage({super.key, required this.store});

  final Store store;

  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> {
  int _tab = 0;
  String _month = '';
  String _filter = 'all';
  bool _showVoided = false;

  Store get store => widget.store;
  LedgerBook get book => store.ledger;

  @override
  void initState() {
    super.initState();
    _month = store.ledger.todayKey.substring(0, 7);
  }

  Future<void> _addTransaction() => startLedgerEntry(context, store);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: YC.cream,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
                  child: SubHeader(
                    title: '钱袋',
                    kicker: '记账 · ${book.currentPeriod?.name ?? '还没有本期预算'}',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                  child: _SegTabs(
                    index: _tab,
                    labels: const ['概览', '明细', '预算', '设置'],
                    onPick: (i) => setState(() => _tab = i),
                  ),
                ),
                Expanded(
                  child: IndexedStack(
                    index: _tab,
                    children: [
                      _buildOverview(context),
                      _buildTransactions(context),
                      _buildBudget(context),
                      _buildSettings(context),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: _BottomAddBar(
            onTap: () {
              HapticFeedback.selectionClick();
              _addTransaction();
            },
          ),
        );
      },
    );
  }

  /* ================= 概览 ================= */

  Widget _buildOverview(BuildContext context) {
    final todayMonth = book.todayKey.substring(0, 7);
    final stats = book.monthStats(_month);
    final trend = book.trend(6, _month);
    final accounts = book.activeAccounts;
    final ov = book.overviewForToday();
    final recent = book.transactions().take(6).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
      children: [
        _MonthSwitcher(
          month: _month,
          canNext: _month.compareTo(todayMonth) < 0,
          onPrev: () => setState(() => _month = shiftLedgerMonth(_month, -1)),
          onNext: _month.compareTo(todayMonth) < 0
              ? () => setState(() => _month = shiftLedgerMonth(_month, 1))
              : null,
        ),
        const SizedBox(height: 10),
        _BudgetHeroCard(
          overview: ov,
          onOpenBudget: () => setState(() => _tab = 2),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: '本月支出',
                value: formatMinor(stats.expenseMinor),
                sub: _changeText(stats),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: '本月收入',
                value: formatMinor(stats.incomeMinor),
                sub: stats.refundMinor > 0
                    ? '退款 ${formatMinor(stats.refundMinor)}'
                    : '退款 ¥0.00',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: '净支出',
                value: formatMinor(stats.netSpendMinor),
                sub: '${stats.expenseCount} 笔支出 · 退款已抵',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: '日均支出',
                value: formatMinor(stats.avgDailyMinor),
                sub: stats.elapsedDays > 0
                    ? '按已过 ${stats.elapsedDays} 天算'
                    : '这个月还没开始',
              ),
            ),
          ],
        ),

        SectionTitle(
          '分类支出',
          trailing: stats.categories.isEmpty
              ? null
              : '${stats.categories.length} 类 · 点击月份切换',
        ),
        YCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: stats.categories.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: EmptyLine(
                    _month == todayMonth
                        ? '这个月还没有支出记录，记一笔试试。'
                        : '这个月没有支出记录。',
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < stats.categories.length; i++) ...[
                      if (i > 0) const SizedBox(height: 14),
                      _CategoryRow(slice: stats.categories[i]),
                    ],
                    if (stats.largestMinor > 0) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: YC.sageTint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '最大一笔：${stats.largestDesc}'
                          '${stats.largestCategoryName == null ? '' : '（${stats.largestCategoryName}）'}'
                          ' · ${formatMinor(stats.largestMinor)}',
                          style: TextStyle(fontSize: 11, color: YC.ink2),
                        ),
                      ),
                    ],
                  ],
                ),
        ),

        SectionTitle(
          '每日支出',
          trailing: stats.daily.any((v) => v > 0) ? '最高一天见右' : null,
        ),
        YCard(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: stats.daily.any((v) => v > 0)
              ? _DailyBars(
                  daily: stats.daily,
                  highlightDay: _month == todayMonth
                      ? int.parse(book.todayKey.substring(8, 10))
                      : null,
                  days: stats.days,
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: EmptyLine(
                    _month == todayMonth
                        ? '这个月还没有支出，柱子会慢慢长出来的。'
                        : '这个月没有支出记录。',
                  ),
                ),
        ),

        const SectionTitle('近 6 个月净支出'),
        YCard(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
          child: trend.any((p) => p.netSpendMinor > 0 || p.expenseMinor > 0)
              ? _TrendBars(points: trend)
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: EmptyLine('还没有足够的记录，先记几笔吧。'),
                ),
        ),

        SectionTitle(
          '账户余额',
          trailing: accounts.length > 1 ? '管理 ›' : null,
          onTrailing: () => setState(() => _tab = 3),
        ),
        YCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '总余额',
                          style: TextStyle(fontSize: 10.5, color: YC.ink3),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          formatMinor(book.totalBalance),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${accounts.length} 个账户',
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: YC.line),
              for (final a in accounts) ...[
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () => showAccountSheet(context, store, account: a),
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    children: [
                      _EmojiBox(
                        emoji: accountEmoji(a.type),
                        color: YC.sageSoft,
                        size: 34,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                a.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: YC.ink),
                              ),
                            ),
                            if (a.isDefault) ...[
                              const SizedBox(width: 6),
                              Pill('默认', background: YC.sageSoft, color: YC.sageDeep),
                            ],
                          ],
                        ),
                      ),
                      Text(
                        formatMinor(book.accountBalance(a)),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: YC.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        SectionTitle(
          '最近流水',
          trailing: '全部 ›',
          onTrailing: () => setState(() => _tab = 1),
        ),
        if (recent.isEmpty)
          YCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            child: EmptyLine('还没有流水。点下面的「记一笔」，从今天第一笔开始。'),
          )
        else
          for (final tx in recent)
            _TxRow(
              book: book,
              tx: tx,
              onTap: () => showLedgerTxSheet(
                context,
                store,
                type: tx.type,
                existing: tx,
              ),
            ),
      ],
    );
  }

  String _changeText(LedgerMonthStats s) {
    final change = s.expenseChange;
    if (change == null) {
      if (!s.hasPrevious) return '上月没有记录';
      return s.expenseMinor > 0 ? '上月没有支出' : '先记一笔看看';
    }
    final pct = change.abs() * 100;
    final digits = pct < 10 ? 1 : 0;
    final arrow = change > 0 ? '↑' : '↓';
    return '较上月 $arrow ${pct.toStringAsFixed(digits)}%';
  }

  /* ================= 明细 ================= */

  Widget _buildTransactions(BuildContext context) {
    final list = book.transactions(
      type: _filter == 'all' ? null : _filter,
      includeVoided: _showVoided,
    );
    final today = book.todayKey;
    final daySpend = <String, int>{};
    for (final tx in book.txs) {
      if (!tx.isActive) continue;
      if (tx.type == 'expense') {
        daySpend[tx.date] = (daySpend[tx.date] ?? 0) + tx.amountMinor;
      } else if (tx.type == 'refund') {
        daySpend[tx.date] = (daySpend[tx.date] ?? 0) - tx.amountMinor;
      }
    }

    final rows = <Widget>[];
    String? lastDate;
    for (final tx in list) {
      if (tx.date != lastDate) {
        lastDate = tx.date;
        final spend = daySpend[tx.date] ?? 0;
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
            child: Row(
              children: [
                Text(
                  tx.date == today
                      ? '今天 · ${int.parse(tx.date.substring(5, 7))} 月 ${int.parse(tx.date.substring(8, 10))} 日'
                      : '${int.parse(tx.date.substring(5, 7))} 月 ${int.parse(tx.date.substring(8, 10))} 日',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _weekdayOf(tx.date),
                  style: TextStyle(fontSize: 10.5, color: YC.ink3),
                ),
                const Spacer(),
                if (spend != 0)
                  Text(
                    '当天支出 ${formatMinor(spend)}',
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
              ],
            ),
          ),
        );
      }
      rows.add(
        _TxRow(
          book: book,
          tx: tx,
          onTap: tx.isVoided
              ? null
              : () => showLedgerTxSheet(
                  context,
                  store,
                  type: tx.type,
                  existing: tx,
                ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in const [
                ('all', '全部'),
                ('expense', '支出'),
                ('income', '收入'),
                ('refund', '退款'),
                ('transfer', '转账'),
                ('balance_adjustment', '余额调整'),
              ]) ...[
                _FilterChip(
                  label: f.$2,
                  selected: _filter == f.$1,
                  onTap: () => setState(() => _filter = f.$1),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 10, 0, 0),
          child: Row(
            children: [
              Text(
                '共 ${list.length} 笔',
                style: TextStyle(fontSize: 11, color: YC.ink3),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _showVoided = !_showVoided),
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    Icon(
                      _showVoided
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      size: 16,
                      color: _showVoided ? YC.sageDeep : YC.ink3,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '显示已撤销',
                      style: TextStyle(fontSize: 11, color: YC.ink2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: YCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: EmptyLine('这里还没有记录，换个筛选或点下面「记一笔」。'),
            ),
          )
        else
          ...rows,
      ],
    );
  }

  String _weekdayOf(String date) {
    final d = DateTime.tryParse(date);
    if (d == null) return '';
    return '星期${weekCn[d.weekday % 7]}';
  }

  /* ================= 预算 ================= */

  Widget _buildBudget(BuildContext context) {
    final period = book.currentPeriod;
    if (period == null) return _buildNoPeriod(context);
    final ov = book.overviewForToday();
    final days = book.computeDays(period);
    final today = book.todayKey;
    final fixed = book.fixedExpenses
        .where((f) => f.periodId == period.id)
        .toList()
      ..sort((a, b) => a.plannedDate.compareTo(b.plannedDate));
    final savings = book.savingsOf(period.id);
    final funds = book.fundsOf(period.id);
    final totalDays = days.length;
    final available = book.availableBudgetOf(period);
    final remaining = book.periodRemainingOf(period);
    final spent = available - remaining;
    final ratio = available > 0 ? (spent / available).clamp(0.0, 1.0) : 0.0;
    final saved = book.savingsTotalOf(period.id);
    final target = period.savingsTargetMinor;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: YC.heroGradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(YC.rXl),
            border: Border.all(color: YC.heroBorder),
            boxShadow: YC.shadowSoft,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      period.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Pill(
                    period.carryLabel,
                    background: YC.heroChipBg,
                    color: YC.heroInk,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${period.startDate} ~ ${period.endDate} · 共 $totalDays 天',
                style: TextStyle(fontSize: 10.5, color: YC.ink3),
              ),
              const SizedBox(height: 14),
              Text(
                remaining >= 0 ? '本期还剩' : '本期超支',
                style: TextStyle(fontSize: 11, color: YC.ink2),
              ),
              const SizedBox(height: 4),
              Text(
                formatMinor(remaining),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: remaining < 0 ? YC.danger : YC.heroInk,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 7,
                  backgroundColor: YC.oat,
                  color: remaining < 0 ? YC.danger : YC.sage,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    '可支配 ${formatMinor(available)}',
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
                  const Spacer(),
                  Text(
                    '已用 ${formatMinor(spent)}',
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _BreakdownRow(
                items: [
                  ('初始预算', period.initialFundsMinor),
                  ('计划储蓄', -period.savingsTargetMinor),
                  ('固定预留', -book.fixedReserveOf(period)),
                  ('追加/扣减', period.extraFundsMinor),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _SheetActionButton(
                      text: '调整预算',
                      icon: Icons.tune_rounded,
                      onTap: () => showFundsSheet(context, store, period: period),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SheetActionButton(
                      text: '结束本期',
                      icon: Icons.flag_outlined,
                      danger: true,
                      onTap: _endPeriod,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        if (ov != null) ...[
          const SectionTitle('今天'),
          YCard(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _MiniStat(
                        label: '今日额度',
                        value: formatMinor(ov.day.plannedMinor),
                      ),
                    ),
                    Expanded(
                      child: _MiniStat(
                        label: '今日可用',
                        value: formatMinor(ov.day.availableMinor),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _MiniStat(
                        label: '今日已花',
                        value: formatMinor(ov.day.actualExpenseMinor),
                      ),
                    ),
                    Expanded(
                      child: _MiniStat(
                        label: '今天还剩',
                        value: formatMinor(ov.day.remainingMinor),
                        color: ov.day.remainingMinor < 0 ? YC.danger : YC.sageDeep,
                      ),
                    ),
                  ],
                ),
                if (ov.day.carryInMinor > 0) ...[
                  const SizedBox(height: 9),
                  Text(
                    '其中 ${formatMinor(ov.day.carryInMinor)} 是之前没花完结转过来的',
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  '本期还剩 ${ov.periodRemainingDays} 天（含今天）',
                  style: TextStyle(fontSize: 10.5, color: YC.ink3),
                ),
              ],
            ),
          ),
        ],

        SectionTitle(
          '固定支出',
          trailing: '＋ 添加',
          onTrailing: () => showFixedExpenseSheet(context, store, period: period),
        ),
        YCard(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          child: fixed.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: EmptyLine('还没有固定支出。房租、话费、订阅可以先在这里预留出来。'),
                )
              : Column(
                  children: [
                    for (final f in fixed)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _FixedRow(
                          book: book,
                          item: f,
                          onEdit: f.status == 'planned'
                              ? () => showFixedExpenseSheet(
                                    context,
                                    store,
                                    period: period,
                                    existing: f,
                                  )
                              : null,
                          onPay: f.status == 'planned'
                              ? () => showPayFixedSheet(context, store, item: f)
                              : null,
                        ),
                      ),
                  ],
                ),
        ),

        SectionTitle(
          '储蓄计划',
          trailing: target > 0 ? '存一笔 ›' : null,
          onTrailing: target > 0
              ? () => showSavingsSheet(context, store, period: period)
              : null,
        ),
        YCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatMinor(saved),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      target > 0 ? '/ 目标 ${formatMinor(target)}' : '还没设计划储蓄',
                      style: TextStyle(fontSize: 11, color: YC.ink3),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: target > 0 ? (saved / target).clamp(0.0, 1.0) : 0,
                  minHeight: 6,
                  backgroundColor: YC.oat,
                  color: YC.sage,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _SheetActionButton(
                      text: '存一笔',
                      icon: Icons.savings_outlined,
                      onTap: () => showSavingsSheet(
                        context,
                        store,
                        period: period,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SheetActionButton(
                      text: '取一笔',
                      icon: Icons.output_rounded,
                      onTap: () => showSavingsSheet(
                        context,
                        store,
                        period: period,
                        deposit: false,
                      ),
                    ),
                  ),
                ],
              ),
              if (savings.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final s in savings)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Text(
                          s.date.substring(5),
                          style: TextStyle(fontSize: 10.5, color: YC.ink3),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.note.isEmpty
                                ? (s.isDeposit ? '存下一笔' : '取出一笔')
                                : s.note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: YC.ink2),
                          ),
                        ),
                        Text(
                          '${s.isDeposit ? '+' : '-'}${formatMinor(s.amountMinor)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: s.isDeposit ? YC.sageDeep : YC.ink2,
                          ),
                        ),
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: () async {
                            final ok = await confirmLedgerAction(
                              context,
                              title: '删除这条储蓄记录？',
                              body:
                                  '${s.isDeposit ? '存' : '取'}的 ${formatMinor(s.amountMinor)} 会从储蓄记录里去掉，'
                                  '不影响账户余额和每日预算。',
                              action: '删除记录',
                              danger: true,
                            );
                            if (ok == true) book.deleteSavings(s);
                          },
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: YC.ink3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 4),
              Text(
                '储蓄记录不动账户余额，只用来对照计划。',
                style: TextStyle(fontSize: 10.5, color: YC.ink3),
              ),
            ],
          ),
        ),

        SectionTitle(
          '每日额度',
          trailing: '${period.carryLabel} · $totalDays 天',
        ),
        YCard(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: Column(
            children: [
              for (final d in days)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: d.date == days.last.date
                            ? Colors.transparent
                            : YC.line,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 78,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _dayLabel(d.date, today),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: d.date == today
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: d.date.compareTo(today) < 0
                                    ? YC.ink3
                                    : YC.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              d.carryInMinor > 0
                                  ? '额度 ${formatMinor(d.plannedMinor)} + 结转 ${formatMinor(d.carryInMinor)}'
                                  : '额度 ${formatMinor(d.plannedMinor)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 9.5, color: YC.ink3),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(
                            d.actualExpenseMinor == 0
                                ? '没花钱'
                                : '花 ${formatMinor(d.actualExpenseMinor)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: d.actualExpenseMinor > 0
                                  ? YC.ink2
                                  : YC.ink3,
                            ),
                          ),
                        ),
                      ),
                      Text(
                        d.date.compareTo(today) < 0
                            ? '余 ${formatMinor(d.remainingMinor)}'
                            : '可用 ${formatMinor(d.availableMinor)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: d.remainingMinor < 0 ? YC.danger : YC.ink,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        if (funds.isNotEmpty) ...[
          const SectionTitle('预算调整记录'),
          YCard(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              children: [
                for (final f in funds)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Text(
                          f.date.substring(5),
                          style: TextStyle(fontSize: 10.5, color: YC.ink3),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            f.reason.isEmpty
                                ? (f.amountMinor >= 0 ? '追加预算' : '扣减预算')
                                : f.reason,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: YC.ink2),
                          ),
                        ),
                        Text(
                          formatMinorSigned(f.amountMinor),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: f.amountMinor >= 0 ? YC.sageDeep : YC.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _dayLabel(String date, String today) {
    final d = DateTime.tryParse(date);
    if (d == null) return date;
    final md = '${d.month}/${d.day}';
    return date == today ? '$md · 今天' : '$md · 周${weekCn[d.weekday % 7]}';
  }

  Future<void> _endPeriod() async {
    final period = book.currentPeriod;
    if (period == null) return;
    final ok = await confirmLedgerAction(
      context,
      title: '结束「${period.name}」？',
      body: '结束以后不能再把流水记到这个周期里，已有的流水、统计和储蓄记录都会保留。',
      action: '结束本期',
      danger: true,
    );
    if (ok != true || !mounted) return;
    book.endPeriod(period);
    if (!mounted) return;
    showToast(context, '这一期结束了，可以新建下一期');
  }

  Widget _buildNoPeriod(BuildContext context) {
    final ended = book.periods.where((p) => !p.isActive).toList()
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: YC.heroGradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(YC.rXl),
            border: Border.all(color: YC.heroBorder),
            boxShadow: YC.shadowSoft,
          ),
          child: Column(
            children: [
              const Text('🪙', style: TextStyle(fontSize: 34)),
              const SizedBox(height: 8),
              const Text(
                '还没有进行中的预算周期',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '先定这一期一共能花多少、想存多少，\n之后每天就有「今天还能花多少」的小提醒了。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: YC.ink2, height: 1.6),
              ),
              const SizedBox(height: 14),
              _SheetActionButton(
                text: '新建预算周期',
                icon: Icons.add_rounded,
                filled: true,
                onTap: () => showPeriodSheet(context, store),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '不设预算也可以正常记账、看统计；固定支出和储蓄计划需要有预算周期才能用。',
          style: TextStyle(fontSize: 10.5, color: YC.ink3, height: 1.6),
        ),
        if (ended.isNotEmpty) ...[
          const SectionTitle('已经结束的周期'),
          for (final p in ended)
            YCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${p.startDate} ~ ${p.endDate} · 初始 ${formatMinor(p.initialFundsMinor)}',
                          style: TextStyle(fontSize: 10.5, color: YC.ink3),
                        ),
                      ],
                    ),
                  ),
                  Pill('已结束', background: YC.oat, color: YC.ink2),
                ],
              ),
            ),
        ],
      ],
    );
  }

  /* ================= 设置 ================= */

  Widget _buildSettings(BuildContext context) {
    final accounts = book.accounts;
    final expenseCats = book.categoriesOf('expense');
    final incomeCats = book.categoriesOf('income');

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
      children: [
        SectionTitle(
          '账户',
          trailing: '＋ 添加',
          onTrailing: () => showAccountSheet(context, store),
        ),
        YCard(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            children: [
              for (var i = 0; i < accounts.length; i++) ...[
                if (i > 0) Divider(height: 1, color: YC.line),
                _AccountManageRow(
                  book: book,
                  account: accounts[i],
                  onTap: () => showAccountSheet(
                    context,
                    store,
                    account: accounts[i],
                  ),
                ),
              ],
              if (accounts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: EmptyLine('还没有账户，点右上角添加一个。'),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
          child: Text(
            '记账时会优先选中默认账户；停用的账户不出现在收付款选项里，历史记录仍保留。',
            style: TextStyle(fontSize: 10.5, color: YC.ink3, height: 1.55),
          ),
        ),

        SectionTitle(
          '支出分类',
          trailing: '＋ 添加',
          onTrailing: () => showCategorySheet(
            context,
            store,
            defaultType: 'expense',
          ),
        ),
        _CategoryManageCard(
          book: book,
          categories: expenseCats,
          onTap: (c) => showCategorySheet(context, store, category: c),
        ),

        SectionTitle(
          '收入分类',
          trailing: '＋ 添加',
          onTrailing: () => showCategorySheet(
            context,
            store,
            defaultType: 'income',
          ),
        ),
        _CategoryManageCard(
          book: book,
          categories: incomeCats,
          onTap: (c) => showCategorySheet(context, store, category: c),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
          child: Text(
            '点分类可以改名、换图标颜色或删除；删掉的分类不会动已有金额，那些流水会显示成「未分类」。',
            style: TextStyle(fontSize: 10.5, color: YC.ink3, height: 1.55),
          ),
        ),

        const SectionTitle('记账口径'),
        YCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RuleLine(
                emoji: '🧾',
                title: '撤销不删记录',
                body: '删掉流水只是标成「已撤销」，余额和预算会退回去；退款要先撤销退款，再撤销原支出。',
              ),
              _RuleLine(
                emoji: '📌',
                title: '固定支出先预留',
                body: '添加时就从本期可支配预算里预留出来；真正支付时只扣账户余额，不再重复扣每日预算。',
              ),
              _RuleLine(
                emoji: '🐷',
                title: '储蓄记录不动账户',
                body: '存一笔/取一笔只是对照计划储蓄，不是真实转账，账户余额不受影响；记错了点旁边的 × 确认后删掉。',
              ),
              _RuleLine(
                emoji: '☁️',
                title: '备份包含记账',
                body: '「我的 → 导出」复制出的整份备份会带上账本；恢复旧备份（没有记账部分）时会保留现在的账本。',
                last: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/* ------------------------------------------------------------------ *
 * 页面内小组件
 * ------------------------------------------------------------------ */

class _SegTabs extends StatelessWidget {
  const _SegTabs({
    required this.index,
    required this.labels,
    required this.onPick,
  });

  final int index;
  final List<String> labels;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: YC.oat,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onPick(i);
                },
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? YC.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: i == index ? YC.shadowSoft : null,
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: i == index ? FontWeight.w600 : FontWeight.w500,
                      color: i == index ? YC.ink : YC.ink3,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BottomAddBar extends StatelessWidget {
  const _BottomAddBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: YC.cream2,
        border: Border(top: BorderSide(color: YC.line)),
      ),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: YC.sageDeep,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: YC.buttonShadow,
                blurRadius: 16,
                offset: const Offset(0, 6),
                spreadRadius: -6,
              ),
            ],
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_rounded, size: 20, color: Colors.white),
              SizedBox(width: 5),
              Text(
                '记一笔',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthSwitcher extends StatelessWidget {
  const _MonthSwitcher({
    required this.month,
    required this.canNext,
    required this.onPrev,
    required this.onNext,
  });

  final String month;
  final bool canNext;
  final VoidCallback onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _RoundArrow(icon: Icons.chevron_left_rounded, onTap: onPrev),
        Expanded(
          child: Column(
            children: [
              Text(
                monthLabelCn(month),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                month == _todayMonthKey() ? '本月账本' : '月度回顾',
                style: TextStyle(fontSize: 10.5, color: YC.ink3),
              ),
            ],
          ),
        ),
        _RoundArrow(
          icon: Icons.chevron_right_rounded,
          onTap: canNext ? onNext : null,
        ),
      ],
    );
  }

  String _todayMonthKey() => dayKey(DateTime.now()).substring(0, 7);
}

class _RoundArrow extends StatelessWidget {
  const _RoundArrow({required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: enabled ? 1 : .35,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: YC.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: YC.line),
          ),
          child: Icon(icon, size: 21, color: enabled ? YC.ink : YC.ink3),
        ),
      ),
    );
  }
}

class _BudgetHeroCard extends StatelessWidget {
  const _BudgetHeroCard({required this.overview, required this.onOpenBudget});

  final LedgerTodayOverview? overview;
  final VoidCallback onOpenBudget;

  @override
  Widget build(BuildContext context) {
    final ov = overview;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: YC.heroGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(YC.rXl),
        border: Border.all(color: YC.heroBorder),
        boxShadow: YC.shadowSoft,
      ),
      child: ov == null
          ? Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: YC.heroChipBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text('🪙', style: TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '还没设本期预算',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '设一个每日额度，花钱时心里有数。',
                        style: TextStyle(fontSize: 11, color: YC.ink2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: onOpenBudget,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: YC.card,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: YC.heroChipBorder),
                    ),
                    child: Text(
                      '去设置 ›',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: YC.sageDeep,
                      ),
                    ),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '本期还剩 · ${ov.period.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: YC.ink2),
                      ),
                    ),
                    GestureDetector(
                      onTap: onOpenBudget,
                      behavior: HitTestBehavior.opaque,
                      child: Text(
                        '预算详情 ›',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: YC.sageDeep,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  formatMinor(ov.periodRemainingMinor),
                  style: TextStyle(
                    fontSize: 29,
                    fontWeight: FontWeight.w700,
                    color: ov.periodRemainingMinor < 0 ? YC.danger : YC.heroInk,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '今天可用 ${formatMinor(ov.day.remainingMinor)} · 还能记 ${ov.periodRemainingDays} 天',
                  style: TextStyle(fontSize: 11, color: YC.ink2),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _HeroMini(
                        label: '今日已花',
                        value: formatMinor(ov.day.actualExpenseMinor),
                      ),
                    ),
                    Expanded(
                      child: _HeroMini(
                        label: '今日额度',
                        value: formatMinor(ov.day.plannedMinor),
                      ),
                    ),
                    Expanded(
                      child: _HeroMini(
                        label: '固定预留',
                        value: formatMinor(
                          ov.period.initialFundsMinor -
                              ov.availableBudgetMinor -
                              ov.period.savingsTargetMinor,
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

class _HeroMini extends StatelessWidget {
  const _HeroMini({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 10, color: YC.ink3)),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.sub});

  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    return YCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10.5, color: YC.ink3)),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                height: 1.15,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, color: YC.ink2),
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.slice});

  final LedgerCategorySlice slice;

  @override
  Widget build(BuildContext context) {
    final pct = (slice.share * 100);
    return Row(
      children: [
        _EmojiBox(
          emoji: slice.emoji,
          color: Color(slice.color).withValues(alpha: .16),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      slice.name,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${pct >= 10 ? pct.toStringAsFixed(0) : pct.toStringAsFixed(1)}%',
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: slice.share.clamp(0.0, 1.0),
                  minHeight: 5,
                  backgroundColor: YC.oat,
                  color: Color(slice.color),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${slice.count} 笔',
                style: TextStyle(fontSize: 10, color: YC.ink3),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          formatMinor(slice.amountMinor),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _DailyBars extends StatelessWidget {
  const _DailyBars({
    required this.daily,
    required this.highlightDay,
    required this.days,
  });

  final List<int> daily;
  final int? highlightDay;
  final int days;

  @override
  Widget build(BuildContext context) {
    final maxVal = daily.fold<int>(0, math.max);
    final peakDay = daily.indexOf(maxVal) + 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 86,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < daily.length; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.2),
                    child: Container(
                      height: daily[i] > 0
                          ? math.max(4, daily[i] / maxVal * 78)
                          : 2,
                      decoration: BoxDecoration(
                        color: highlightDay == i + 1
                            ? YC.orange
                            : (daily[i] > 0 ? YC.sage : YC.oat),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text('1 号', style: TextStyle(fontSize: 9.5, color: YC.ink3)),
            const Spacer(),
            Text(
              '最高 ${formatMinor(maxVal)} · $peakDay 号',
              style: TextStyle(fontSize: 10, color: YC.ink2),
            ),
            const Spacer(),
            Text('$days 号', style: TextStyle(fontSize: 9.5, color: YC.ink3)),
          ],
        ),
      ],
    );
  }
}

class _TrendBars extends StatelessWidget {
  const _TrendBars({required this.points});

  final List<LedgerTrendPoint> points;

  @override
  Widget build(BuildContext context) {
    final maxVal = points.fold<int>(
      0,
      (m, p) => math.max(m, math.max(p.netSpendMinor, p.expenseMinor)),
    );
    final safeMax = maxVal <= 0 ? 1 : maxVal;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final p in points)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Column(
                children: [
                  Text(
                    _shortMoney(p.netSpendMinor),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      color: p.month == points.last.month ? YC.ink : YC.ink3,
                      fontWeight: p.month == points.last.month
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    height: p.netSpendMinor > 0
                        ? math.max(4, p.netSpendMinor / safeMax * 76)
                        : 2,
                    decoration: BoxDecoration(
                      color: p.month == points.last.month ? YC.orange : YC.sage,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    p.label,
                    style: TextStyle(
                      fontSize: 10,
                      color: p.month == points.last.month ? YC.ink : YC.ink3,
                      fontWeight: p.month == points.last.month
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _shortMoney(int minor) {
    if (minor <= 0) return '0';
    final yuan = minor / 100;
    if (yuan >= 10000) return '${(yuan / 10000).toStringAsFixed(1)}万';
    if (yuan >= 1000) return '${(yuan / 1000).toStringAsFixed(1)}k';
    return '¥${yuan.round()}';
  }
}

class _EmojiBox extends StatelessWidget {
  const _EmojiBox({required this.emoji, required this.color, this.size = 38});

  final String emoji;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * .32),
      ),
      child: Text(emoji, style: TextStyle(fontSize: size * .48)),
    );
  }
}

class _TxRow extends StatelessWidget {
  const _TxRow({required this.book, required this.tx, this.onTap});

  final LedgerBook book;
  final LedgerTx tx;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cat = book.categoryById(tx.categoryId);
    final String emoji;
    switch (tx.type) {
      case 'transfer':
        emoji = '🔁';
        break;
      case 'balance_adjustment':
        emoji = '⚖️';
        break;
      case 'refund':
        emoji = '↩️';
        break;
      case 'income':
        emoji = cat?.emoji ?? '💰';
        break;
      default:
        emoji = cat?.emoji ?? '📝';
    }
    final colorValue = tx.isVoided
        ? YC.oat
        : (cat != null
            ? Color(cat.color).withValues(alpha: .16)
            : YC.sageTint);

    String subtitle;
    String amountText;
    Color amountColor;
    switch (tx.type) {
      case 'transfer':
        subtitle =
            '${book.accountName(tx.fromAccountId)} → ${book.accountName(tx.toAccountId)}';
        amountText = formatMinor(tx.amountMinor);
        amountColor = YC.toneBlueInk;
        break;
      case 'balance_adjustment':
        subtitle = '${book.accountName(tx.fromAccountId)} · ${tx.typeLabel}';
        final adj = tx.adjustmentAmountMinor ?? 0;
        amountText =
            '${adj < 0 ? '-' : '+'}${formatMinor(adj.abs())}';
        amountColor = adj < 0 ? YC.ink : YC.sageDeep;
        break;
      case 'income':
        subtitle =
            '${book.categoryName(tx.categoryId)} · ${book.accountName(tx.toAccountId)}';
        amountText = '+${formatMinor(tx.amountMinor)}';
        amountColor = YC.sageDeep;
        break;
      case 'refund':
        subtitle =
            '${book.categoryName(tx.categoryId)} · 退到${book.accountName(tx.toAccountId)}';
        amountText = '+${formatMinor(tx.amountMinor)}';
        amountColor = YC.sageDeep;
        break;
      default:
        subtitle =
            '${book.categoryName(tx.categoryId)} · ${book.accountName(tx.fromAccountId)}';
        amountText = '-${formatMinor(tx.amountMinor)}';
        amountColor = YC.ink;
    }

    final descStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: tx.isVoided ? YC.ink3 : YC.ink,
      decoration: tx.isVoided ? TextDecoration.lineThrough : null,
    );

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: YC.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: YC.line),
        ),
        child: Row(
          children: [
            _EmojiBox(emoji: emoji, color: colorValue, size: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          tx.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: descStyle,
                        ),
                      ),
                      if (tx.fixedExpenseId != null && !tx.isVoided) ...[
                        const SizedBox(width: 6),
                        Pill('固定支付', background: YC.oat, color: YC.ink2),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: YC.ink3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amountText,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: tx.isVoided ? YC.ink3 : amountColor,
                    decoration:
                        tx.isVoided ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (tx.isVoided) ...[
                  const SizedBox(height: 4),
                  Pill('已撤销', background: YC.oat, color: YC.ink3),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? YC.sageDeep : YC.card,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: selected ? YC.sageDeep : YC.line),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? Colors.white : YC.ink2,
          ),
        ),
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({required this.items});

  final List<(String, int)> items;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        for (final item in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${item.$1} ',
                style: TextStyle(fontSize: 10.5, color: YC.ink3),
              ),
              Text(
                item.$2 < 0 ? '-${formatMinor(item.$2.abs())}' : formatMinor(item.$2),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: YC.ink2,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 10.5, color: YC.ink3)),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: color ?? YC.ink,
            ),
          ),
        ),
      ],
    );
  }
}

class _SheetActionButton extends StatelessWidget {
  const _SheetActionButton({
    required this.text,
    required this.onTap,
    this.icon,
    this.filled = false,
    this.danger = false,
  });

  final String text;
  final VoidCallback onTap;
  final IconData? icon;
  final bool filled;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final fg = filled
        ? Colors.white
        : (danger ? YC.danger : YC.sageDeep);
    final bg = filled ? YC.sageDeep : YC.card;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(13),
          border: filled
              ? null
              : Border.all(color: danger ? YC.dangerBorder : YC.line),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
            ],
            Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FixedRow extends StatelessWidget {
  const _FixedRow({
    required this.book,
    required this.item,
    required this.onEdit,
    required this.onPay,
  });

  final LedgerBook book;
  final LedgerFixedExpense item;
  final VoidCallback? onEdit;
  final VoidCallback? onPay;

  @override
  Widget build(BuildContext context) {
    final paid = item.status == 'paid';
    return GestureDetector(
      onTap: onEdit,
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          _EmojiBox(
            emoji: book.categoryEmoji(item.categoryId),
            color: paid ? YC.oat : YC.sageSoft,
            size: 36,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Pill(
                      item.statusLabel,
                      background: paid ? YC.oat : YC.sageTint,
                      color: paid ? YC.ink2 : YC.sageDeep,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${item.plannedDate} 计划 · ${formatMinor(item.amountMinor)}',
                  style: TextStyle(fontSize: 10.5, color: YC.ink3),
                ),
              ],
            ),
          ),
          if (onPay != null) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onPay,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: YC.sageDeep,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Text(
                  '支付',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountManageRow extends StatelessWidget {
  const _AccountManageRow({
    required this.book,
    required this.account,
    required this.onTap,
  });

  final LedgerBook book;
  final LedgerAccount account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = account.active;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: active ? 1 : .55,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              _EmojiBox(
                emoji: accountEmoji(account.type),
                color: YC.sageSoft,
                size: 36,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            account.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (account.isDefault)
                          Pill(
                            '默认',
                            background: YC.sageSoft,
                            color: YC.sageDeep,
                          ),
                        if (!account.active) ...[
                          const SizedBox(width: 4),
                          Pill('已停用', background: YC.oat, color: YC.ink3),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${account.typeLabel} · 初始 ${formatMinor(account.initialMinor)}',
                      style: TextStyle(fontSize: 10.5, color: YC.ink3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatMinor(book.accountBalance(account)),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: YC.ink3,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryManageCard extends StatelessWidget {
  const _CategoryManageCard({
    required this.book,
    required this.categories,
    required this.onTap,
  });

  final LedgerBook book;
  final List<LedgerCategory> categories;
  final ValueChanged<LedgerCategory> onTap;

  @override
  Widget build(BuildContext context) {
    return YCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: categories.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: EmptyLine('还没有分类，点右上角添加一个。'),
            )
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in categories)
                  GestureDetector(
                    onTap: () => onTap(c),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Color(c.color).withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Color(c.color).withValues(alpha: .35),
                        ),
                      ),
                      child: Text(
                        '${c.emoji} ${c.name}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: YC.ink,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _RuleLine extends StatelessWidget {
  const _RuleLine({
    required this.emoji,
    required this.title,
    required this.body,
    this.last = false,
  });

  final String emoji;
  final String title;
  final String body;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 15)),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 11,
                    color: YC.ink2,
                    height: 1.55,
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
