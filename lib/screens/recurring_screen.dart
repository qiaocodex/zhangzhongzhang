import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/ui_utils.dart';
import '../widgets/common.dart';

class RecurringScreen extends StatelessWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final rules = store.data.rules
        .where((r) => r.ledgerId == store.activeLedgerId)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('recurring_manage')),
        actions: [
          IconButton(
            tooltip: l10n.t('recurring_add'),
            onPressed: () => _openDialog(context),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              SurfaceCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(
                  children: [
                    Icon(
                      Icons.autorenew_rounded,
                      size: 19,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.t('recurring_hint'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.55,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.6,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (rules.isEmpty)
                SurfaceCard(
                  child: EmptyState(
                    icon: Icons.autorenew_rounded,
                    title: l10n.t('recurring_empty'),
                    action: FilledButton(
                      onPressed: () => _openDialog(context),
                      child: Text(l10n.t('recurring_add')),
                    ),
                  ),
                )
              else
                for (final rule in rules) ...[
                  _ruleCard(context, store, l10n, rule),
                  const SizedBox(height: 10),
                ],
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _openDialog(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l10n.t('recurring_add')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ruleCard(
    BuildContext context,
    AppStore store,
    L10n l10n,
    RecurringRule rule,
  ) {
    final theme = Theme.of(context);
    final category = store.categoryById(rule.categoryId);
    final currency =
        store.ledgerById(rule.ledgerId)?.currency ?? store.currency;
    final isIncome = rule.type == TxnType.income;
    final color = rule.type == TxnType.expense
        ? theme.colorScheme.error
        : isIncome
        ? const Color(0xFF12B76A)
        : theme.colorScheme.primary;
    final title = rule.note.isNotEmpty
        ? rule.note
        : (category == null
              ? l10n.t(
                  rule.type == TxnType.transfer ? 'type_transfer' : 'cat_other',
                )
              : l10n.categoryName(category));

    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      onTap: () => _openDialog(context, rule: rule),
      child: Row(
        children: [
          rule.type == TxnType.transfer
              ? Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.swap_horiz_rounded,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                )
              : CategoryAvatar(category: category, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TypeBadge(type: rule.type),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${_frequencyLabel(rule.frequency, l10n)} · '
                  '${l10n.t('recurring_next')} ${l10n.fullDate(store.nextRunDate(rule))}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            l10n.money(rule.amount, currency),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          Transform.scale(
            scale: 0.82,
            child: Switch.adaptive(
              value: rule.enabled,
              onChanged: (v) async {
                rule.enabled = v;
                if (v) rule.lastRunDate = startOfDay(DateTime.now());
                await store.updateRule(rule);
              },
            ),
          ),
          PopupMenuButton<String>(
            iconSize: 18,
            icon: Icon(
              Icons.more_vert_rounded,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
            ),
            onSelected: (value) async {
              if (value == 'edit') {
                await _openDialog(context, rule: rule);
              } else {
                final ok = await showConfirmDialog(
                  context,
                  title: l10n.t('action_delete'),
                  message: l10n.t('recurring_delete_msg'),
                );
                if (!ok) return;
                await store.deleteRule(rule.id);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'edit', child: Text(l10n.t('action_edit'))),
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
    );
  }

  Future<void> _openDialog(BuildContext context, {RecurringRule? rule}) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _RecurringDialog(rule: rule),
    );
  }

  static String _frequencyLabel(Frequency f, L10n l10n) {
    switch (f) {
      case Frequency.daily:
        return l10n.t('recurring_daily');
      case Frequency.weekly:
        return l10n.t('recurring_weekly');
      case Frequency.monthly:
        return l10n.t('recurring_monthly');
      case Frequency.yearly:
        return l10n.t('recurring_yearly');
    }
  }
}

class _RecurringDialog extends StatefulWidget {
  final RecurringRule? rule;

  const _RecurringDialog({this.rule});

  @override
  State<_RecurringDialog> createState() => _RecurringDialogState();
}

class _RecurringDialogState extends State<_RecurringDialog> {
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late TxnType _type;
  late Frequency _frequency;
  late DateTime _startDate;
  late bool _enabled;
  String? _categoryId;
  String? _accountId;
  String? _toAccountId;

  @override
  void initState() {
    super.initState();
    final store = context.read<AppStore>();
    final rule = widget.rule;
    _type = rule?.type ?? TxnType.expense;
    _frequency = rule?.frequency ?? Frequency.monthly;
    _startDate = startOfDay(rule?.startDate ?? DateTime.now());
    _enabled = rule?.enabled ?? true;
    _amount = TextEditingController(
      text: rule == null
          ? ''
          : (rule.amount == rule.amount.roundToDouble()
                ? rule.amount.toStringAsFixed(0)
                : rule.amount.toStringAsFixed(2)),
    );
    _note = TextEditingController(text: rule?.note ?? '');

    final accountLedgerId = rule?.ledgerId ?? store.activeLedgerId;
    final accounts = store.accountsOf(accountLedgerId);
    _accountId =
        rule?.accountId ?? (accounts.isEmpty ? null : accounts.first.id);
    _toAccountId = rule?.toAccountId;
    _categoryId = rule?.categoryId ?? _firstCategoryId(store, _type);
  }

  String? _firstCategoryId(AppStore store, TxnType type) {
    final top = store.topCategories(type);
    if (top.isEmpty) return null;
    final children = store.childCategories(top.first.id);
    return children.isEmpty ? top.first.id : children.first.id;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  List<Category> _categories(AppStore store, TxnType type) {
    final list = <Category>[];
    for (final top in store.topCategories(type)) {
      list.add(top);
      list.addAll(store.childCategories(top.id));
    }
    return list;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _startDate = startOfDay(picked));
  }

  Future<void> _save() async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount <= 0) {
      showSnack(context, l10n.t('txn_invalid_amount'));
      return;
    }
    if (_accountId == null) {
      showSnack(context, l10n.t('txn_invalid_account'));
      return;
    }
    if (_type != TxnType.transfer && _categoryId == null) {
      showSnack(context, l10n.t('txn_invalid_category'));
      return;
    }
    if (_type == TxnType.transfer) {
      if (_toAccountId == null || _toAccountId == _accountId) {
        showSnack(context, l10n.t('account_same_error'));
        return;
      }
    }

    final note = _note.text.trim();
    if (widget.rule == null) {
      await store.addRule(
        RecurringRule(
          id: newId('rule_'),
          ledgerId: store.activeLedgerId,
          accountId: _accountId!,
          type: _type,
          amount: amount,
          categoryId: _type == TxnType.transfer ? null : _categoryId,
          toAccountId: _type == TxnType.transfer ? _toAccountId : null,
          toAmount: _type == TxnType.transfer ? amount : null,
          note: note,
          frequency: _frequency,
          startDate: _startDate,
          enabled: _enabled,
        ),
      );
    } else {
      final updated = widget.rule!
        ..accountId = _accountId!
        ..type = _type
        ..amount = amount
        ..categoryId = _type == TxnType.transfer ? null : _categoryId
        ..toAccountId = _type == TxnType.transfer ? _toAccountId : null
        ..toAmount = _type == TxnType.transfer ? amount : null
        ..note = note
        ..frequency = _frequency
        ..startDate = _startDate
        ..enabled = _enabled;
      await store.updateRule(updated);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final store = context.watch<AppStore>();
    final theme = Theme.of(context);
    final ledgerId = widget.rule?.ledgerId ?? store.activeLedgerId;
    final accounts = store.accountsOf(ledgerId);
    final categories = _categories(store, _type);
    final currency = store.ledgerById(ledgerId)?.currency ?? store.currency;

    return AlertDialog(
      title: Text(
        l10n.t(widget.rule == null ? 'recurring_add' : 'recurring_edit'),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<TxnType>(
                segments: [
                  ButtonSegment(
                    value: TxnType.expense,
                    label: Text(l10n.t('type_expense')),
                  ),
                  ButtonSegment(
                    value: TxnType.income,
                    label: Text(l10n.t('type_income')),
                  ),
                  ButtonSegment(
                    value: TxnType.transfer,
                    label: Text(l10n.t('type_transfer')),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() {
                  _type = s.first;
                  _categoryId = _type == TxnType.transfer
                      ? null
                      : _firstCategoryId(store, _type);
                  if (_type == TxnType.transfer) _toAccountId = null;
                }),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _amount,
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
              ),
              if (_type != TxnType.transfer) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('cat-${_type.name}'),
                  initialValue: _categoryId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l10n.t('label_category'),
                  ),
                  items: [
                    for (final c in categories)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(
                          c.parentId == null
                              ? l10n.categoryName(c)
                              : '　${l10n.categoryName(c)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _accountId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l10n.t(
                    _type == TxnType.transfer
                        ? 'account_from'
                        : 'label_account',
                  ),
                ),
                items: [
                  for (final a in accounts)
                    DropdownMenuItem(
                      value: a.id,
                      child: Text(a.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
              if (_type == TxnType.transfer) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _toAccountId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.t('account_to')),
                  items: [
                    for (final a in accounts)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text(a.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _toAccountId = v),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<Frequency>(
                initialValue: _frequency,
                decoration: InputDecoration(
                  labelText: l10n.t('recurring_frequency'),
                ),
                items: [
                  DropdownMenuItem(
                    value: Frequency.daily,
                    child: Text(l10n.t('recurring_daily')),
                  ),
                  DropdownMenuItem(
                    value: Frequency.weekly,
                    child: Text(l10n.t('recurring_weekly')),
                  ),
                  DropdownMenuItem(
                    value: Frequency.monthly,
                    child: Text(l10n.t('recurring_monthly')),
                  ),
                  DropdownMenuItem(
                    value: Frequency.yearly,
                    child: Text(l10n.t('recurring_yearly')),
                  ),
                ],
                onChanged: (v) =>
                    setState(() => _frequency = v ?? Frequency.monthly),
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l10n.t('recurring_start'),
                  ),
                  child: Row(
                    children: [
                      Expanded(child: Text(l10n.fullDate(_startDate))),
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 16,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                decoration: InputDecoration(
                  labelText: l10n.t('label_note'),
                  hintText: l10n.t('txn_note_hint'),
                ),
              ),
              const SizedBox(height: 6),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
                title: Text(
                  l10n.t('recurring_enabled'),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.t('action_cancel')),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.t('action_save'))),
      ],
    );
  }
}
