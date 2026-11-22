import 'package:flutter_test/flutter_test.dart';

import 'package:ledger_in_hand/core/budget_alerts.dart';
import 'package:ledger_in_hand/core/models.dart';

void main() {
  final month = DateTime(2026, 11, 15);

  BudgetAlertCandidate cand(
    String budgetId,
    String ledgerId, {
    String? categoryId,
    required double spent,
    required double amount,
  }) => BudgetAlertCandidate(
    budgetId: budgetId,
    ledgerId: ledgerId,
    categoryId: categoryId,
    spent: spent,
    amount: amount,
  );

  test('超支且未提醒过的预算会触发提醒', () {
    final alerts = computeOverBudgetAlerts(
      month: month,
      candidates: [
        cand('b1', 'l1', spent: 1200, amount: 1000),
        cand('b2', 'l1', categoryId: 'c1', spent: 500, amount: 800),
      ],
      sentKeys: {},
    );
    expect(alerts.length, 1);
    expect(alerts.first.key, 'l1:b1:202611');
    expect(alerts.first.spent, 1200);
    expect(alerts.first.amount, 1000);
  });

  test('未超支或金额为 0 的预算不提醒', () {
    final alerts = computeOverBudgetAlerts(
      month: month,
      candidates: [
        cand('b1', 'l1', spent: 999, amount: 1000),
        cand('b2', 'l1', spent: 1000, amount: 1000),
        cand('b3', 'l1', spent: 500, amount: 0),
        cand('b4', 'l1', spent: 1500, amount: 0),
      ],
      sentKeys: {},
    );
    expect(alerts, isEmpty);
  });

  test('同一预算同一月只提醒一次', () {
    final key = 'l1:b1:202611';
    final first = computeOverBudgetAlerts(
      month: month,
      candidates: [cand('b1', 'l1', spent: 1200, amount: 1000)],
      sentKeys: {},
    );
    expect(first.length, 1);
    final second = computeOverBudgetAlerts(
      month: month,
      candidates: [cand('b1', 'l1', spent: 1300, amount: 1000)],
      sentKeys: {key},
    );
    expect(second, isEmpty);
  });

  test('下一个月自动重新提醒', () {
    final alerts = computeOverBudgetAlerts(
      month: DateTime(2026, 12, 1),
      candidates: [cand('b1', 'l1', spent: 1200, amount: 1000)],
      sentKeys: {'l1:b1:202611'},
    );
    expect(alerts.length, 1);
    expect(alerts.first.key, 'l1:b1:202612');
  });

  test('不同账本的预算互不影响', () {
    final alerts = computeOverBudgetAlerts(
      month: month,
      candidates: [
        cand('b1', 'l1', spent: 1200, amount: 1000),
        cand('b1', 'l2', spent: 1200, amount: 1000),
      ],
      sentKeys: {'l1:b1:202611'},
    );
    expect(alerts.length, 1);
    expect(alerts.first.key, 'l2:b1:202611');
  });

  test('AppSettings 序列化保留通知开关与去重键', () {
    final s = AppSettings()
      ..notifyBudget = false
      ..budgetAlertsSentKeys.addAll(['l1:b1:202611']);
    final restored = AppSettings.fromJson(s.toJson());
    expect(restored.notifyBudget, false);
    expect(restored.budgetAlertsSentKeys, ['l1:b1:202611']);
    // 旧版本数据没有这两个字段时取默认值。
    final legacy = AppSettings.fromJson({
      'themeMode': 'dark',
    });
    expect(legacy.notifyBudget, true);
    expect(legacy.budgetAlertsSentKeys, isEmpty);
  });
}
