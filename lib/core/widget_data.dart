import 'dart:convert';

import 'app_store.dart';
import 'l10n.dart';
import 'models.dart';
import 'ui_utils.dart';

/// PRD 3.3.3：桌面小组件的 8 类内容。
enum WidgetKind {
  cashflow,
  netWorth,
  quickAdd,
  budget,
  recent,
  dashboard,
  pace,
  streak,
}

const Map<WidgetKind, String> kWidgetTitleKeys = {
  WidgetKind.cashflow: 'widget_cashflow',
  WidgetKind.netWorth: 'widget_net_worth',
  WidgetKind.quickAdd: 'widget_quick_add',
  WidgetKind.budget: 'widget_budget',
  WidgetKind.recent: 'widget_recent',
  WidgetKind.dashboard: 'widget_dashboard',
  WidgetKind.pace: 'widget_pace',
  WidgetKind.streak: 'widget_streak',
};

/// 小组件规格（桌面网格 列 × 行），共 14 种。
class WidgetSizeSpec {
  final int columns;
  final int rows;

  const WidgetSizeSpec(this.columns, this.rows);

  String get id => '${columns}x$rows';
  String get label => '$columns × $rows';

  /// 列表型内容在该规格下最多展示的行数。
  int get rowCapacity {
    if (rows <= 1) return 0;
    if (rows == 2) return columns >= 5 ? 2 : 1;
    if (rows == 3) return columns <= 2 ? 2 : 3;
    return 4;
  }

  bool get showProgress => rows >= 2;

  Map<String, dynamic> toJson() => {
    'id': id,
    'columns': columns,
    'rows': rows,
    'rowCapacity': rowCapacity,
  };
}

const List<WidgetSizeSpec> kWidgetSizes = [
  WidgetSizeSpec(2, 2),
  WidgetSizeSpec(3, 2),
  WidgetSizeSpec(4, 2),
  WidgetSizeSpec(5, 2),
  WidgetSizeSpec(2, 3),
  WidgetSizeSpec(3, 3),
  WidgetSizeSpec(4, 3),
  WidgetSizeSpec(5, 3),
  WidgetSizeSpec(2, 4),
  WidgetSizeSpec(3, 4),
  WidgetSizeSpec(4, 4),
  WidgetSizeSpec(5, 4),
  WidgetSizeSpec(4, 1),
  WidgetSizeSpec(5, 1),
];

class WidgetLine {
  final String label;
  final String value;

  const WidgetLine(this.label, this.value);

  Map<String, dynamic> toJson() => {'label': label, 'value': value};
}

/// 单类小组件展示内容；原生端与 App 内预览共用同一份结构。
class WidgetContent {
  final WidgetKind kind;
  final String title;
  final String value;
  final String caption;
  final List<WidgetLine> lines;
  final double? progress;
  final String? progressText;
  final bool quickAdd;

  const WidgetContent({
    required this.kind,
    required this.title,
    this.value = '',
    this.caption = '',
    this.lines = const [],
    this.progress,
    this.progressText,
    this.quickAdd = false,
  });

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'title': title,
    'value': value,
    'caption': caption,
    'lines': lines.map((e) => e.toJson()).toList(),
    'progress': progress,
    'progressText': progressText,
    'quickAdd': quickAdd,
  };
}

/// 根据当前账本数据生成小组件快照；纯计算，便于测试与跨端复用。
class WidgetDataBuilder {
  static Map<WidgetKind, WidgetContent> buildContents(
    AppStore store, {
    DateTime? now,
    L10n? l10n,
  }) {
    final clock = now ?? DateTime.now();
    final tx = l10n ?? L10n(store.settings.locale);
    final ledger = store.ledger;
    final currency = store.currency;
    final month = DateTime(clock.year, clock.month);
    final totals = store.monthTotals(month);
    final prevTotals = store.monthTotals(addMonths(month, -1));
    final daysTotal = daysInMonth(month);
    final daysLeft = (daysTotal - clock.day).clamp(0, daysTotal);
    final accounts = ledger == null
        ? const <Account>[]
        : store.accountsOf(ledger.id);
    final net = ledger == null ? 0.0 : store.netAssets(ledger.id);
    final budget = ledger == null ? null : store.totalBudget(ledger.id);
    final budgetSpent = budget == null ? 0.0 : store.budgetSpent(budget, month);
    final avgPerDay = totals.expense / (clock.day <= 0 ? 1 : clock.day);

    String money(double v) => tx.money(v, currency, compact: true);

    String txnLabel(Txn t) {
      final cat = store.categoryById(t.categoryId);
      if (cat != null) return tx.categoryName(cat);
      if (t.note.isNotEmpty) return t.note;
      return tx.t('label_${t.type.name}');
    }

    String txnAmount(Txn t) {
      switch (t.type) {
        case TxnType.expense:
          return '-${money(t.amount)}';
        case TxnType.income:
          return '+${money(t.amount)}';
        case TxnType.transfer:
          return money(t.amount);
      }
    }

    final ledgerTxns = store.queryTxns(ledgerId: ledger?.id, month: null);
    final streakNow = currentStreak(ledgerTxns, clock);
    final streakLongest = longestStreak(ledgerTxns);
    final monthDays = recordDaysInMonth(ledgerTxns, month);
    final lastTxn = ledgerTxns.isEmpty ? null : ledgerTxns.first;

    final accountsSorted = [...accounts]
      ..sort((a, b) {
        final diff = store
            .accountBalance(b)
            .abs()
            .compareTo(store.accountBalance(a).abs());
        return diff;
      });

    return {
      WidgetKind.cashflow: WidgetContent(
        kind: WidgetKind.cashflow,
        title: tx.t(kWidgetTitleKeys[WidgetKind.cashflow]!),
        value: money(totals.expense),
        caption: '${tx.t('label_income')} ${money(totals.income)}',
        lines: [
          WidgetLine(tx.t('label_expense'), money(totals.expense)),
          WidgetLine(tx.t('label_income'), money(totals.income)),
          WidgetLine(
            tx.t('label_balance'),
            money(totals.income - totals.expense),
          ),
        ],
      ),
      WidgetKind.netWorth: WidgetContent(
        kind: WidgetKind.netWorth,
        title: tx.t(kWidgetTitleKeys[WidgetKind.netWorth]!),
        value: money(net),
        caption: tx.t('widget_accounts_count', {'n': '${accounts.length}'}),
        lines: [
          for (final a in accountsSorted.take(4))
            WidgetLine(a.name, money(store.accountBalance(a))),
        ],
      ),
      WidgetKind.quickAdd: WidgetContent(
        kind: WidgetKind.quickAdd,
        title: tx.t(kWidgetTitleKeys[WidgetKind.quickAdd]!),
        value: '＋',
        caption: tx.t('widget_quick_add_hint'),
        quickAdd: true,
      ),
      WidgetKind.budget: budget == null
          ? WidgetContent(
              kind: WidgetKind.budget,
              title: tx.t(kWidgetTitleKeys[WidgetKind.budget]!),
              value: '—',
              caption: tx.t('widget_no_budget'),
            )
          : WidgetContent(
              kind: WidgetKind.budget,
              title: tx.t(kWidgetTitleKeys[WidgetKind.budget]!),
              value: money(budgetSpent),
              caption: '/ ${money(budget.amount)}',
              progress: budget.amount <= 0
                  ? 0
                  : (budgetSpent / budget.amount).clamp(0.0, 1.0),
              progressText:
                  '${((budget.amount <= 0 ? 0 : (budgetSpent / budget.amount).clamp(0.0, 1.0)) * 100).round()}% · '
                  '${tx.t('widget_days_left', {'n': '$daysLeft'})}',
              lines: [
                WidgetLine(tx.t('home_budget_used'), money(budgetSpent)),
                WidgetLine(
                  budgetSpent > budget.amount
                      ? tx.t('widget_budget_over_label')
                      : tx.t('home_budget_remaining'),
                  money(
                    budgetSpent > budget.amount
                        ? budgetSpent - budget.amount
                        : budget.amount - budgetSpent,
                  ),
                ),
                WidgetLine(
                  tx.t('widget_days_left_label'),
                  '$daysLeft ${tx.t('widget_streak_unit')}',
                ),
              ],
            ),
      WidgetKind.recent: WidgetContent(
        kind: WidgetKind.recent,
        title: tx.t(kWidgetTitleKeys[WidgetKind.recent]!),
        value: ledgerTxns.isEmpty ? tx.t('widget_empty_records') : '',
        caption: ledger?.name ?? '',
        lines: [
          for (final t in ledgerTxns.take(4))
            WidgetLine('${tx.date(t.date)} ${txnLabel(t)}', txnAmount(t)),
        ],
      ),
      WidgetKind.dashboard: WidgetContent(
        kind: WidgetKind.dashboard,
        title: tx.t(kWidgetTitleKeys[WidgetKind.dashboard]!),
        value: money(totals.expense),
        caption: tx.monthLabel(month),
        progress: clock.day / daysTotal,
        progressText:
            '${((clock.day / daysTotal) * 100).round()}% · ${tx.t('widget_days_left', {'n': '$daysLeft'})}',
        lines: [
          WidgetLine(tx.t('label_income'), money(totals.income)),
          WidgetLine(tx.t('home_net_assets'), money(net)),
          WidgetLine(
            tx.t('home_budget_remaining'),
            budget == null ? '—' : money(budget.amount - budgetSpent),
          ),
          WidgetLine(tx.t('widget_avg_day_label'), money(avgPerDay)),
        ],
      ),
      WidgetKind.pace: WidgetContent(
        kind: WidgetKind.pace,
        title: tx.t(kWidgetTitleKeys[WidgetKind.pace]!),
        value: money(avgPerDay),
        caption: tx.t('widget_days_left', {'n': '$daysLeft'}),
        progress: clock.day / daysTotal,
        progressText:
            '${((clock.day / daysTotal) * 100).round()}% · ${money(totals.expense)}',
        lines: [
          WidgetLine(tx.t('widget_spent_label'), money(totals.expense)),
          WidgetLine(
            tx.t('widget_month_progress_label'),
            '${((clock.day / daysTotal) * 100).round()}%',
          ),
          WidgetLine(
            tx.t('widget_projected_label'),
            money(avgPerDay * daysTotal),
          ),
          WidgetLine(tx.t('label_last_month'), money(prevTotals.expense)),
        ],
      ),
      WidgetKind.streak: WidgetContent(
        kind: WidgetKind.streak,
        title: tx.t(kWidgetTitleKeys[WidgetKind.streak]!),
        value: '$streakNow ${tx.t('widget_streak_unit')}',
        caption: tx.t('widget_streak_caption'),
        lines: [
          WidgetLine(
            tx.t('widget_month_record_days_label'),
            '$monthDays ${tx.t('widget_streak_unit')}',
          ),
          WidgetLine(
            tx.t('widget_longest_streak_label'),
            '$streakLongest ${tx.t('widget_streak_unit')}',
          ),
          WidgetLine(
            tx.t('widget_last_record_label'),
            lastTxn == null ? '—' : tx.fullDate(lastTxn.date),
          ),
        ],
      ),
    };
  }

  /// 完整快照：原生小组件通过 MethodChannel 接收并落盘。
  static Map<String, dynamic> buildSnapshot(
    AppStore store, {
    DateTime? now,
    L10n? l10n,
  }) {
    final clock = now ?? DateTime.now();
    final tx = l10n ?? L10n(store.settings.locale);
    final contents = buildContents(store, now: clock, l10n: tx);
    return {
      'version': 1,
      'generatedAt': clock.toIso8601String(),
      'locale': store.settings.locale,
      'themeMode': store.settings.themeMode,
      'themeColor': store.settings.themeColor,
      'currency': store.currency,
      'ledgerName': store.ledger?.name ?? '',
      'sizes': kWidgetSizes.map((s) => s.toJson()).toList(),
      'widgets': {
        for (final e in contents.entries) e.key.name: e.value.toJson(),
      },
    };
  }

  static String encodeSnapshot(AppStore store, {DateTime? now, L10n? l10n}) =>
      jsonEncode(buildSnapshot(store, now: now, l10n: l10n));

  /// 当前连续记账天数：今天或昨天有记录即计入连续。
  static int currentStreak(List<Txn> txns, DateTime now) {
    final days = txns.map((t) => startOfDay(t.date)).toSet();
    var cursor = startOfDay(now);
    if (!days.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var count = 0;
    while (days.contains(cursor)) {
      count++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }

  /// 历史最长连续记账天数。
  static int longestStreak(List<Txn> txns) {
    final days = txns.map((t) => startOfDay(t.date)).toSet().toList()..sort();
    if (days.isEmpty) return 0;
    var best = 1;
    var current = 1;
    for (var i = 1; i < days.length; i++) {
      if (days[i].difference(days[i - 1]).inDays == 1) {
        current++;
        if (current > best) best = current;
      } else {
        current = 1;
      }
    }
    return best;
  }

  /// 指定月份内有记账记录的天数。
  static int recordDaysInMonth(List<Txn> txns, DateTime month) => txns
      .where((t) => sameMonth(t.date, month))
      .map((t) => startOfDay(t.date))
      .toSet()
      .length;
}
