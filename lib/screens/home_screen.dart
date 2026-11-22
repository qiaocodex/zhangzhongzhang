import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/ui_utils.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/transaction_editor.dart';
import '../widgets/transaction_tile.dart';
import 'accounts_screen.dart';
import 'ai_screen.dart';
import 'ledgers_screen.dart';

class HomeScreen extends StatelessWidget {
  final ValueChanged<int> onOpenTab;

  const HomeScreen({super.key, required this.onOpenTab});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final ledger = store.ledger;
    final month = DateTime.now();

    if (ledger == null) {
      return Scaffold(
        appBar: AppBar(title: AppLogo(showText: true)),
        body: EmptyState(
          icon: Icons.account_balance_wallet_outlined,
          title: l10n.t('ledger_empty'),
          action: FilledButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const LedgersScreen())),
            child: Text(l10n.t('ledger_add')),
          ),
        ),
      );
    }

    final totals = store.monthTotals(month);
    final budget = store.totalBudget(ledger.id);
    final spent = budget == null ? 0.0 : store.budgetSpent(budget, month);
    final recent = store
        .queryTxns(ledgerId: ledger.id, month: null)
        .take(5)
        .toList();

    final hour = DateTime.now().hour;
    final greetingKey = hour < 12
        ? 'misc_greeting_morning'
        : (hour < 18 ? 'misc_greeting_afternoon' : 'misc_greeting_evening');

    final wide = MediaQuery.sizeOf(context).width >= 900;

    final hero = _HeroCard(
      month: month,
      expense: totals.expense,
      income: totals.income,
      onReport: () => onOpenTab(2),
    );

    final quick = Column(
      children: [
        const SizedBox(height: 14),
        _AiEntryCard(
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const AiScreen())),
        ),
        const SizedBox(height: 14),
        _QuickCategories(),
      ],
    );

    final budgetCard = _BudgetCard(
      budget: budget,
      spent: spent,
      month: month,
      onTap: () => onOpenTab(3),
    );

    final accountsCard = _AccountsCard(
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const AccountsScreen())),
    );

    final recentCard = SurfaceCard(
      child: Column(
        children: [
          SectionHeader(
            title: l10n.t('home_recent'),
            padding: EdgeInsets.zero,
            trailing: TextButton(
              onPressed: () => onOpenTab(1),
              child: Text(l10n.t('label_see_all')),
            ),
          ),
          const SizedBox(height: 2),
          if (recent.isEmpty)
            EmptyState(
              icon: Icons.receipt_long_outlined,
              title: l10n.t('home_no_records'),
            )
          else
            for (var i = 0; i < recent.length; i++) ...[
              TransactionTile(txn: recent[i], showDate: true),
              if (i != recent.length - 1)
                Divider(height: 1, color: theme.colorScheme.outlineVariant),
            ],
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: AppLogo(showText: true),
        actions: [
          IconButton(
            tooltip: store.settings.hideAmounts
                ? l10n.t('label_show')
                : l10n.t('label_hide'),
            onPressed: () => store.toggleHideAmounts(),
            icon: Icon(
              store.settings.hideAmounts
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 20,
            ),
          ),
          IconButton(
            tooltip: l10n.t('home_ai_title'),
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const AiScreen())),
            icon: const Icon(Icons.auto_awesome_outlined, size: 21),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        // 各标签页在 IndexedStack 中共存，FAB 需要唯一 heroTag 避免路由动画冲突。
        heroTag: 'home_add_fab',
        onPressed: () => showTransactionEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.t('txn_add_title')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.t(greetingKey),
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(
                                Icons.lock_outline_rounded,
                                size: 12,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.42,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  l10n.t('settings_open_source'),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.42),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _LedgerPill(store: store),
                  ],
                ),
                const SizedBox(height: 16),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Column(
                          children: [
                            hero,
                            quick,
                            const SizedBox(height: 14),
                            recentCard,
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 4,
                        child: Column(
                          children: [
                            budgetCard,
                            const SizedBox(height: 14),
                            accountsCard,
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  hero,
                  quick,
                  const SizedBox(height: 14),
                  budgetCard,
                  const SizedBox(height: 14),
                  accountsCard,
                  const SizedBox(height: 14),
                  recentCard,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LedgerPill extends StatelessWidget {
  final AppStore store;

  const _LedgerPill({required this.store});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final ledger = store.ledger!;
    final color = colorOf(ledger.colorValue);
    return PopupMenuButton<String>(
      tooltip: l10n.t('ledger_switch'),
      onSelected: (value) {
        if (value == '__manage') {
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const LedgersScreen()));
        } else {
          store.selectLedger(value);
        }
      },
      itemBuilder: (context) => [
        for (final l in store.data.ledgers)
          PopupMenuItem(
            value: l.id,
            child: Row(
              children: [
                Icon(
                  iconFor(l.iconKey),
                  size: 17,
                  color: colorOf(l.colorValue),
                ),
                const SizedBox(width: 9),
                Expanded(child: Text(l.name)),
                if (l.id == ledger.id)
                  Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(value: '__manage', child: Text(l10n.t('ledger_manage'))),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(iconFor(ledger.iconKey), size: 13, color: color),
            ),
            const SizedBox(width: 7),
            Text(ledger.name, style: theme.textTheme.labelLarge),
            const SizedBox(width: 4),
            Icon(
              Icons.expand_more_rounded,
              size: 16,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  final DateTime month;
  final double expense;
  final double income;
  final VoidCallback onReport;

  const _HeroCard({
    required this.month,
    required this.expense,
    required this.income,
    required this.onReport,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final seed = theme.colorScheme.primary;
    final dark = theme.brightness == Brightness.dark;
    final bg = dark
        ? LinearGradient(
            colors: [
              seed.withValues(alpha: 0.42),
              seed.withValues(alpha: 0.18),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          )
        : LinearGradient(
            colors: [seed, Color.lerp(seed, Colors.black, 0.22)!],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          );

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(
        gradient: bg,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: seed.withValues(alpha: dark ? 0.12 : 0.26),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -34,
            top: -46,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            right: 44,
            bottom: -58,
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    l10n.t('home_month_expense'),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      l10n.monthLabel(month),
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: onReport,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                      backgroundColor: Colors.white.withValues(alpha: 0.14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(
                          l10n.t('home_view_report'),
                          style: const TextStyle(fontSize: 11),
                        ),
                        const Icon(Icons.chevron_right_rounded, size: 14),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              MoneyText(
                expense,
                style: theme.textTheme.displaySmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1.2,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 14),
              Container(height: 1, color: Colors.white.withValues(alpha: 0.16)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _HeroStat(
                      label: l10n.t('home_month_income'),
                      value: MoneyText(
                        income,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.95),
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 24,
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _HeroStat(
                      label: l10n.t('home_month_balance'),
                      value: MoneyText(
                        income - expense,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.95),
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label;
  final Widget value;

  const _HeroStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.62),
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 3),
        value,
      ],
    );
  }
}

class _AiEntryCard extends StatelessWidget {
  final VoidCallback onTap;

  const _AiEntryCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final seed = theme.colorScheme.primary;
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      color: seed.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.12 : 0.07,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [seed, seed.withValues(alpha: 0.55)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.auto_awesome,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      l10n.t('home_ai_title'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: seed.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        l10n.t('misc_offline'),
                        style: TextStyle(
                          fontSize: 9,
                          color: seed,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  l10n.t('home_ai_subtitle'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
          ),
        ],
      ),
    );
  }
}

class _QuickCategories extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final counts = <String, int>{};
    final cutoff = DateTime.now().subtract(const Duration(days: 90));
    for (final t in store.data.transactions) {
      if (t.ledgerId != store.activeLedgerId ||
          t.type != TxnType.expense ||
          t.categoryId == null ||
          t.date.isBefore(cutoff)) {
        continue;
      }
      counts[t.categoryId!] = (counts[t.categoryId!] ?? 0) + 1;
    }
    final ids = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    var categories = ids
        .map((e) => store.categoryById(e.key))
        .whereType<Category>()
        .take(4)
        .toList();
    if (categories.length < 4) {
      final food = store.categoryById('cat_food');
      final transport = store.categoryById('cat_transport');
      final shopping = store.categoryById('cat_shopping');
      final entertainment = store.categoryById('cat_entertainment');
      for (final c in [food, transport, shopping, entertainment]) {
        if (c != null && !categories.any((e) => e.id == c.id)) {
          categories.add(c);
        }
      }
    }
    if (categories.isEmpty) return const SizedBox.shrink();

    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.t('home_quick_hint'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final c in categories.take(4))
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => showTransactionEditor(
                      context,
                      initialType: TxnType.expense,
                      initialCategoryId: c.id,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          CategoryAvatar(category: c, size: 42),
                          const SizedBox(height: 6),
                          Text(
                            l10n.categoryName(c),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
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

class _BudgetCard extends StatelessWidget {
  final Budget? budget;
  final double spent;
  final DateTime month;
  final VoidCallback onTap;

  const _BudgetCard({
    required this.budget,
    required this.spent,
    required this.month,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    if (budget == null || budget!.amount <= 0) {
      return SurfaceCard(
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                Icons.savings_outlined,
                color: theme.colorScheme.primary,
                size: 21,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.t('home_budget_unset'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.t('budget_first_hint'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.55,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
            ),
          ],
        ),
      );
    }

    final amount = budget!.amount;
    final ratio = amount <= 0 ? 0.0 : spent / amount;
    final over = spent > amount;
    final remaining = amount - spent;
    final daysLeft = daysInMonth(month) - DateTime.now().day + 1;

    return SurfaceCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.t('label_budget'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color:
                      (over
                              ? const Color(0xFFF04438)
                              : theme.colorScheme.primary)
                          .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  over
                      ? l10n.t('budget_overspend')
                      : '${(ratio * 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: over
                        ? const Color(0xFFF04438)
                        : theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              MoneyText(
                spent,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '/ ${l10n.money(amount, storeCurrency(context))}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.45,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ProgressLine(
            value: ratio,
            color: theme.colorScheme.primary,
            height: 9,
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Icon(
                over
                    ? Icons.warning_amber_rounded
                    : Icons.event_available_outlined,
                size: 13,
                color: over
                    ? const Color(0xFFF04438)
                    : theme.colorScheme.onSurface.withValues(alpha: 0.45),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  over
                      ? l10n.t('home_overspend_tip', {
                          'v': l10n.money(-remaining, storeCurrency(context)),
                        })
                      : l10n.t('home_remaining_tip', {
                          'v': l10n.money(remaining, storeCurrency(context)),
                        }),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: over
                        ? const Color(0xFFF04438)
                        : theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ),
              if (!over && daysLeft > 0)
                Text(
                  l10n.t('home_days_left', {'n': '$daysLeft'}),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String storeCurrency(BuildContext context) =>
      context.read<AppStore>().currency;
}

class _AccountsCard extends StatelessWidget {
  final VoidCallback onTap;

  const _AccountsCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final accounts = store.accountsOf(store.activeLedgerId);
    final net = store.netAssets(store.activeLedgerId);
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.t('home_net_assets'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: l10n.t('account_transfer'),
                visualDensity: VisualDensity.compact,
                onPressed: () => showTransactionEditor(
                  context,
                  initialType: TxnType.transfer,
                ),
                icon: const Icon(Icons.swap_horiz_rounded, size: 19),
              ),
            ],
          ),
          MoneyText(
            net,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 14),
          if (accounts.isEmpty)
            Text(
              l10n.t('account_empty'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            )
          else
            for (final a in accounts.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Row(
                  children: [
                    AccountAvatar(account: a, size: 30),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Text(
                      store.settings.hideAmounts
                          ? '••••'
                          : l10n.money(store.accountBalance(a), store.currency),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 2),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onTap,
              child: Text(l10n.t('account_manage')),
            ),
          ),
        ],
      ),
    );
  }
}
