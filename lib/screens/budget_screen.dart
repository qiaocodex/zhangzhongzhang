import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/ui_utils.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  DateTime _month = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final ledger = store.ledger;
    if (ledger == null) {
      return Scaffold(appBar: AppBar(title: Text(l10n.t('budget_title'))));
    }
    final total = store.totalBudget(ledger.id);
    final spent = total == null ? 0.0 : store.budgetSpent(total, _month);
    final categoryBudgets =
        store.budgetsOf(ledger.id).where((b) => b.categoryId != null).toList()
          ..sort((a, b) => b.amount.compareTo(a.amount));
    final categories = store.topCategories(TxnType.expense);
    final unbudgeted = categories
        .where((c) => !categoryBudgets.any((b) => b.categoryId == c.id))
        .toList();
    final currency = store.currency;
    final now = DateTime.now();
    final isCurrentMonth = sameMonth(_month, now);
    final daysLeft = isCurrentMonth
        ? daysInMonth(_month) - now.day + 1
        : daysInMonth(_month);
    final overCount = categoryBudgets
        .where((b) => store.budgetSpent(b, _month) > b.amount)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('budget_title')),
        actions: [
          IconButton(
            tooltip: l10n.t('budget_add'),
            onPressed: () => _openBudgetPicker(unbudgeted),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
            children: [
              Row(
                children: [
                  MonthSwitcher(
                    month: _month,
                    onChanged: (m) => setState(() => _month = m),
                  ),
                  const Spacer(),
                  if (overCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.error.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 13,
                            color: theme.colorScheme.error,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '$overCount',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (total == null)
                _NoBudgetCard(onTap: () => _showBudgetDialog(totalBudget: true))
              else
                _TotalBudgetCard(
                  budget: total,
                  spent: spent,
                  daysLeft: daysLeft,
                  isCurrentMonth: isCurrentMonth,
                  onEdit: () =>
                      _showBudgetDialog(totalBudget: true, existing: total),
                  onDelete: () => _deleteBudget(total),
                ),
              const SizedBox(height: 14),
              SectionHeader(
                title: l10n.t('budget_category'),
                trailing: TextButton.icon(
                  onPressed: unbudgeted.isEmpty
                      ? null
                      : () => _openBudgetPicker(unbudgeted),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(l10n.t('action_add')),
                ),
              ),
              if (categoryBudgets.isEmpty)
                SurfaceCard(
                  child: EmptyState(
                    icon: Icons.savings_outlined,
                    title: l10n.t('budget_no_category'),
                    subtitle: l10n.t('budget_hint'),
                    action: unbudgeted.isEmpty
                        ? null
                        : FilledButton(
                            onPressed: () => _openBudgetPicker(unbudgeted),
                            child: Text(l10n.t('budget_add_category')),
                          ),
                  ),
                )
              else
                for (final budget in categoryBudgets) ...[
                  _CategoryBudgetCard(
                    budget: budget,
                    spent: store.budgetSpent(budget, _month),
                    currency: currency,
                    onEdit: () =>
                        _showBudgetDialog(totalBudget: false, existing: budget),
                    onDelete: () => _deleteBudget(budget),
                  ),
                  const SizedBox(height: 10),
                ],
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 13,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.38,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        l10n.t('budget_hint'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.42,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openBudgetPicker(List<Category> available) async {
    if (available.isEmpty) {
      final l10n = L10n.of(context);
      showSnack(context, l10n.t('budget_exists'));
      return;
    }
    await _showBudgetDialog(totalBudget: false, categories: available);
  }

  Future<void> _showBudgetDialog({
    required bool totalBudget,
    Budget? existing,
    List<Category>? categories,
  }) async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final controller = TextEditingController(
      text: existing == null
          ? ''
          : (existing.amount == existing.amount.roundToDouble()
                ? existing.amount.toStringAsFixed(0)
                : existing.amount.toStringAsFixed(2)),
    );
    final options = categories ?? store.topCategories(TxnType.expense);
    String? categoryId =
        existing?.categoryId ??
        (totalBudget ? null : (options.isNotEmpty ? options.first.id : null));
    final currency = store.currency;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            l10n.t(totalBudget ? 'budget_set_total' : 'budget_add_category'),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!totalBudget) ...[
                DropdownButtonFormField<String>(
                  initialValue: categoryId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l10n.t('budget_pick_category'),
                  ),
                  items: [
                    for (final c in options)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(l10n.categoryName(c)),
                      ),
                  ],
                  onChanged: existing != null
                      ? null
                      : (v) => setDialogState(() => categoryId = v),
                ),
                const SizedBox(height: 14),
              ],
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                decoration: InputDecoration(
                  labelText: l10n.t('label_amount'),
                  prefixText: '${l10n.currencySymbol(currency)} ',
                ),
                onSubmitted: (_) => Navigator.of(ctx).pop(true),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.t('action_cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.t('action_save')),
            ),
          ],
        ),
      ),
    );
    final amount =
        double.tryParse(controller.text.replaceAll(',', '').trim()) ?? 0;
    controller.dispose();
    if (saved != true || amount <= 0) return;
    if (!totalBudget && categoryId == null) return;
    await store.upsertBudget(
      ledgerId: store.activeLedgerId,
      categoryId: totalBudget ? null : categoryId,
      amount: amount,
    );
    if (mounted) showSnack(context, l10n.t('settings_saved'));
  }

  Future<void> _deleteBudget(Budget budget) async {
    final l10n = L10n.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l10n.t('action_delete'),
      message: l10n.t('label_budget'),
    );
    if (!ok) return;
    if (!mounted) return;
    await context.read<AppStore>().deleteBudget(budget.id);
  }
}

class _NoBudgetCard extends StatelessWidget {
  final VoidCallback onTap;

  const _NoBudgetCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    return SurfaceCard(
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.savings_outlined,
              color: theme.colorScheme.primary,
              size: 26,
            ),
          ),
          const SizedBox(height: 12),
          Text(l10n.t('budget_total'), style: theme.textTheme.titleMedium),
          const SizedBox(height: 5),
          Text(
            l10n.t('budget_first_hint'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 200,
            child: FilledButton(
              onPressed: onTap,
              child: Text(l10n.t('budget_set_total')),
            ),
          ),
        ],
      ),
    );
  }
}

class _TotalBudgetCard extends StatelessWidget {
  final Budget budget;
  final double spent;
  final int daysLeft;
  final bool isCurrentMonth;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _TotalBudgetCard({
    required this.budget,
    required this.spent,
    required this.daysLeft,
    required this.isCurrentMonth,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final currency = store.currency;
    final ratio = budget.amount <= 0 ? 0.0 : spent / budget.amount;
    final remaining = budget.amount - spent;
    final over = remaining < 0;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.t('budget_total'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz_rounded, size: 19),
                onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(l10n.t('action_edit')),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      l10n.t('action_delete'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              MoneyText(
                spent,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '/ ${l10n.money(budget.amount, currency)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ProgressLine(
            value: ratio,
            color: theme.colorScheme.primary,
            height: 11,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color:
                      (over
                              ? const Color(0xFFF04438)
                              : theme.colorScheme.primary)
                          .withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  over
                      ? l10n.t('budget_overspent_by', {
                          'v': l10n.money(-remaining, currency),
                        })
                      : l10n.t('budget_remaining', {
                          'v': l10n.money(remaining, currency),
                        }),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: over
                        ? const Color(0xFFF04438)
                        : theme.colorScheme.primary,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                isCurrentMonth && !over
                    ? l10n.t('budget_per_day_left', {
                        'v': l10n.money(
                          remaining / (daysLeft == 0 ? 1 : daysLeft),
                          currency,
                        ),
                      })
                    : l10n.t('budget_usage'),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryBudgetCard extends StatelessWidget {
  final Budget budget;
  final double spent;
  final String currency;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CategoryBudgetCard({
    required this.budget,
    required this.spent,
    required this.currency,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final category = store.categoryById(budget.categoryId);
    final color = category == null
        ? theme.colorScheme.primary
        : colorOf(category.colorValue);
    final ratio = budget.amount <= 0 ? 0.0 : spent / budget.amount;
    final over = spent > budget.amount;
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CategoryAvatar(category: category, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        category == null
                            ? l10n.t('label_unknown')
                            : l10n.categoryName(category),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (over)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF04438).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          l10n.t('budget_overspend'),
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFF04438),
                          ),
                        ),
                      ),
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      iconSize: 17,
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.4,
                        ),
                      ),
                      onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(l10n.t('action_edit')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            l10n.t('action_delete'),
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      over
                          ? l10n.t('budget_overspent_by', {
                              'v': l10n.money(spent - budget.amount, currency),
                            })
                          : '${l10n.money(spent, currency)} / ${l10n.money(budget.amount, currency)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: over
                            ? const Color(0xFFF04438)
                            : theme.colorScheme.onSurface.withValues(
                                alpha: 0.55,
                              ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${(ratio * 100).toStringAsFixed(0)}%',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: over ? const Color(0xFFF04438) : color,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
                const SizedBox(height: 7),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ProgressLine(value: ratio, color: color, height: 6),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
