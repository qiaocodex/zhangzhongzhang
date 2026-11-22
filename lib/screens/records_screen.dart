import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/ui_utils.dart';
import '../widgets/common.dart';
import '../widgets/transaction_editor.dart';
import '../widgets/transaction_tile.dart';

class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key});

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  DateTime _month = DateTime.now();
  TxnType? _type;
  String _query = '';
  String? _accountId;
  String? _categoryId;
  Set<String> _tagIds = <String>{};
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int get _activeFilterCount =>
      (_accountId != null ? 1 : 0) +
      (_categoryId != null ? 1 : 0) +
      _tagIds.length;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final ledger = store.ledger;

    final txns = ledger == null
        ? <Txn>[]
        : store.queryTxns(
            ledgerId: ledger.id,
            month: _month,
            type: _type,
            accountId: _accountId,
            categoryId: _categoryId,
            tagIds: _tagIds,
            query: _query,
          );

    var income = 0.0;
    var expense = 0.0;
    for (final t in txns) {
      if (t.type == TxnType.income) income += t.amount;
      if (t.type == TxnType.expense) expense += t.amount;
    }

    final groups = <({DateTime day, List<Txn> txns})>[];
    for (final t in txns) {
      final day = startOfDay(t.date);
      if (groups.isNotEmpty && groups.last.day == day) {
        groups.last.txns.add(t);
      } else {
        groups.add((day: day, txns: [t]));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('nav_records')),
        actions: [
          IconButton(
            tooltip: l10n.t('record_filter_more'),
            onPressed: _openFilters,
            icon: Badge(
              isLabelVisible: _activeFilterCount > 0,
              label: Text('$_activeFilterCount'),
              child: const Icon(Icons.tune_rounded, size: 20),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        // 与首页 FAB 在 IndexedStack 中共存，需要唯一 heroTag。
        heroTag: 'records_add_fab',
        onPressed: () => showTransactionEditor(context, initialDate: _month),
        child: const Icon(Icons.add_rounded),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        MonthSwitcher(
                          month: _month,
                          onChanged: (m) => setState(() => _month = m),
                        ),
                        const Spacer(),
                        Text(
                          l10n.t('settings_record_count', {
                            'n': '${txns.length}',
                          }),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _searchController,
                      onChanged: (v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        hintText: l10n.t('record_search_hint'),
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close_rounded, size: 17),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                              ),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _typeChip(null, l10n.t('label_all')),
                          const SizedBox(width: 7),
                          _typeChip(TxnType.expense, l10n.t('type_expense')),
                          const SizedBox(width: 7),
                          _typeChip(TxnType.income, l10n.t('type_income')),
                          const SizedBox(width: 7),
                          _typeChip(TxnType.transfer, l10n.t('type_transfer')),
                          if (_activeFilterCount > 0) ...[
                            const SizedBox(width: 7),
                            ActionChip(
                              avatar: const Icon(
                                Icons.filter_alt_off_outlined,
                                size: 14,
                              ),
                              label: Text(l10n.t('record_clear_filter')),
                              onPressed: () => setState(() {
                                _accountId = null;
                                _categoryId = null;
                                _tagIds = <String>{};
                              }),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _summary(
                          l10n.t('label_income'),
                          income,
                          const Color(0xFF12B76A),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 30,
                        color: theme.colorScheme.outlineVariant,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _summary(
                          l10n.t('label_expense'),
                          expense,
                          theme.colorScheme.onSurface,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 30,
                        color: theme.colorScheme.outlineVariant,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _summary(
                          l10n.t('label_balance'),
                          income - expense,
                          income - expense >= 0
                              ? theme.colorScheme.primary
                              : theme.colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: groups.isEmpty
                    ? EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: l10n.t('record_empty'),
                        subtitle: l10n.t('record_search_hint'),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                        itemCount: groups.length,
                        itemBuilder: (context, index) {
                          final group = groups[index];
                          final day = group.day;
                          var dayExpense = 0.0;
                          var dayIncome = 0.0;
                          for (final t in group.txns) {
                            if (t.type == TxnType.expense) {
                              dayExpense += t.amount;
                            }
                            if (t.type == TxnType.income) dayIncome += t.amount;
                          }
                          final dateLabel = sameDay(day, DateTime.now())
                              ? l10n.t('label_today')
                              : (sameDay(
                                      day,
                                      DateTime.now().subtract(
                                        const Duration(days: 1),
                                      ),
                                    )
                                    ? l10n.t('label_yesterday')
                                    : l10n.date(day));
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                                child: Row(
                                  children: [
                                    Text(
                                      '$dateLabel  ${l10n.weekday(day)}',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: theme.colorScheme.onSurface
                                                .withValues(alpha: 0.55),
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const Spacer(),
                                    if (dayIncome > 0)
                                      Text(
                                        l10n.money(dayIncome, store.currency),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 11,
                                              color: const Color(0xFF12B76A),
                                            ),
                                      ),
                                    if (dayIncome > 0 && dayExpense > 0)
                                      Text(
                                        '  ·  ',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(fontSize: 11),
                                      ),
                                    if (dayExpense > 0)
                                      Text(
                                        l10n.money(dayExpense, store.currency),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 11,
                                              color: theme.colorScheme.onSurface
                                                  .withValues(alpha: 0.5),
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                              SurfaceCard(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                child: Column(
                                  children: [
                                    for (
                                      var i = 0;
                                      i < group.txns.length;
                                      i++
                                    ) ...[
                                      TransactionTile(txn: group.txns[i]),
                                      if (i != group.txns.length - 1)
                                        Divider(
                                          height: 1,
                                          color:
                                              theme.colorScheme.outlineVariant,
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _typeChip(TxnType? type, String label) {
    final selected = _type == type;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _type = type),
    );
  }

  Widget _summary(String label, double value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontSize: 10.5,
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(height: 2),
        MoneyText(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Future<void> _openFilters() async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final accounts = store.accountsOf(store.activeLedgerId);
    var accountId = _accountId;
    var categoryId = _categoryId;
    final tagIds = <String>{..._tagIds};

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final categories = _type == null
                ? store.data.categories.where((c) => c.isTopLevel).toList()
                : store.topCategories(_type!);
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                20 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.t('record_filter_more'),
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String?>(
                    initialValue: accountId,
                    decoration: InputDecoration(
                      labelText: l10n.t('record_filter_account'),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(l10n.t('label_all')),
                      ),
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setSheetState(() => accountId = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: categories.any((c) => c.id == categoryId)
                        ? categoryId
                        : null,
                    decoration: InputDecoration(
                      labelText: l10n.t('record_filter_category'),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(l10n.t('label_all')),
                      ),
                      for (final c in categories)
                        DropdownMenuItem(
                          value: c.id,
                          child: Text(l10n.t(c.nameKey ?? c.name)),
                        ),
                    ],
                    onChanged: (v) => setSheetState(() => categoryId = v),
                  ),
                  if (store.data.tags.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      l10n.t('label_tags'),
                      style: Theme.of(ctx).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tag in store.data.tags)
                          FilterChip(
                            label: Text(tag.name),
                            selected: tagIds.contains(tag.id),
                            onSelected: (on) => setSheetState(() {
                              if (on) {
                                tagIds.add(tag.id);
                              } else {
                                tagIds.remove(tag.id);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            setState(() {
                              _accountId = null;
                              _categoryId = null;
                              _tagIds = <String>{};
                            });
                            Navigator.of(ctx).pop();
                          },
                          child: Text(l10n.t('action_reset')),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            setState(() {
                              _accountId = accountId;
                              _categoryId = categoryId;
                              _tagIds = tagIds;
                            });
                            Navigator.of(ctx).pop();
                          },
                          child: Text(l10n.t('action_apply')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
