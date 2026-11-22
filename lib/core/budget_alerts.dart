/// 预算超支提醒的纯判定逻辑，与 UI / 平台通知解耦，便于单元测试。
library;

/// 一条待发送的预算超支提醒。
class BudgetAlert {
  /// 去重键：`ledgerId:budgetId:yyyyMM`，同一预算同一月只提醒一次。
  final String key;
  final String ledgerId;
  final String? categoryId;
  final double spent;
  final double amount;

  const BudgetAlert({
    required this.key,
    required this.ledgerId,
    required this.categoryId,
    required this.spent,
    required this.amount,
  });
}

/// 候选条目：来自 [Budget] 与当月实际支出的组合。
class BudgetAlertCandidate {
  final String budgetId;
  final String ledgerId;
  final String? categoryId;
  final double spent;
  final double amount;

  const BudgetAlertCandidate({
    required this.budgetId,
    required this.ledgerId,
    required this.categoryId,
    required this.spent,
    required this.amount,
  });
}

String budgetAlertMonthKey(DateTime month) =>
    '${month.year}${month.month.toString().padLeft(2, '0')}';

/// 找出本月已超支、且当月尚未提醒过的预算。
/// - `amount <= 0` 视为未启用，跳过；
/// - `spent <= amount` 未超支，跳过；
/// - 已在 [sentKeys] 中的键不再提醒。
List<BudgetAlert> computeOverBudgetAlerts({
  required DateTime month,
  required List<BudgetAlertCandidate> candidates,
  required Set<String> sentKeys,
}) {
  final monthKey = budgetAlertMonthKey(month);
  final alerts = <BudgetAlert>[];
  for (final c in candidates) {
    if (c.amount <= 0) continue;
    if (c.spent <= c.amount) continue;
    final key = '${c.ledgerId}:${c.budgetId}:$monthKey';
    if (sentKeys.contains(key)) continue;
    alerts.add(
      BudgetAlert(
        key: key,
        ledgerId: c.ledgerId,
        categoryId: c.categoryId,
        spent: c.spent,
        amount: c.amount,
      ),
    );
  }
  return alerts;
}
