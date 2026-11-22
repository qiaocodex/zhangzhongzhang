import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/ui_utils.dart';
import 'common.dart';

Future<bool?> showTransactionEditor(
  BuildContext context, {
  Txn? txn,
  TxnType initialType = TxnType.expense,
  DateTime? initialDate,
  String? initialCategoryId,
  double? initialAmount,
  String? initialNote,
  String? initialAccountId,
}) {
  final isCompact = MediaQuery.of(context).size.width < 720;
  if (isCompact) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.93,
        child: TransactionEditor(
          txn: txn,
          initialType: initialType,
          initialDate: initialDate,
          initialCategoryId: initialCategoryId,
          initialAmount: initialAmount,
          initialNote: initialNote,
          initialAccountId: initialAccountId,
        ),
      ),
    );
  }
  return showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(28),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
        child: TransactionEditor(
          txn: txn,
          initialType: initialType,
          initialDate: initialDate,
          initialCategoryId: initialCategoryId,
          initialAmount: initialAmount,
          initialNote: initialNote,
          initialAccountId: initialAccountId,
        ),
      ),
    ),
  );
}

class TransactionEditor extends StatefulWidget {
  final Txn? txn;
  final TxnType initialType;
  final DateTime? initialDate;
  final String? initialCategoryId;
  final double? initialAmount;
  final String? initialNote;
  final String? initialAccountId;

  const TransactionEditor({
    super.key,
    this.txn,
    this.initialType = TxnType.expense,
    this.initialDate,
    this.initialCategoryId,
    this.initialAmount,
    this.initialNote,
    this.initialAccountId,
  });

  @override
  State<TransactionEditor> createState() => _TransactionEditorState();
}

class _TransactionEditorState extends State<TransactionEditor> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late final TextEditingController _toAmountController;
  late TxnType _type;
  String? _categoryId;
  String? _accountId;
  String? _toAccountId;
  late DateTime _date;
  late Set<String> _tagIds;
  String? _selectedTopId;
  bool _saving = false;

  AppStore get store => context.read<AppStore>();

  @override
  void initState() {
    super.initState();
    final txn = widget.txn;
    _type = txn?.type ?? widget.initialType;
    final initialAmount = txn?.amount ?? widget.initialAmount;
    _amountController = TextEditingController(
      text: initialAmount == null ? '' : _trimAmount(initialAmount),
    );
    _noteController = TextEditingController(
      text: txn?.note ?? widget.initialNote ?? '',
    );
    _toAmountController = TextEditingController(
      text: txn?.toAmount == null ? '' : _trimAmount(txn!.toAmount!),
    );
    _categoryId = txn?.categoryId ?? widget.initialCategoryId;
    final accounts = store.accountsOf(store.activeLedgerId);
    final requestedAccountId = txn?.accountId ?? widget.initialAccountId;
    _accountId = accounts.any((a) => a.id == requestedAccountId)
        ? requestedAccountId
        : (accounts.isNotEmpty ? accounts.first.id : null);
    _toAccountId =
        txn?.toAccountId ?? (accounts.length > 1 ? accounts[1].id : null);
    _date = txn?.date ?? widget.initialDate ?? DateTime.now();
    _tagIds = {...(txn?.tagIds ?? const <String>[])};
    if (_categoryId != null) {
      _selectedTopId = store.topCategoryOf(_categoryId)?.id;
    } else {
      final tops = store.topCategories(_type);
      _selectedTopId = tops.isNotEmpty ? tops.first.id : null;
    }
    _normalizeSelection();
  }

  void _normalizeSelection() {
    final category = store.categoryById(_categoryId);
    if (category == null || category.type != _type) {
      _categoryId = null;
    }
  }

  String _trimAmount(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    _toAmountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: Localizations.localeOf(context),
    );
    if (picked != null) {
      setState(
        () => _date = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _date.hour,
          _date.minute,
        ),
      );
    }
  }

  Future<void> _save() async {
    final l10n = L10n.of(context);
    final amount = double.tryParse(_amountController.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) {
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
    if (_type == TxnType.transfer && _accountId == _toAccountId) {
      showSnack(context, l10n.t('account_same_error'));
      return;
    }
    if (_type == TxnType.transfer && _toAccountId == null) {
      showSnack(context, l10n.t('txn_invalid_account'));
      return;
    }
    setState(() => _saving = true);
    try {
      final existing = widget.txn;
      final txn = Txn(
        id: existing?.id ?? newId('txn_'),
        ledgerId: existing?.ledgerId ?? store.activeLedgerId,
        accountId: _accountId!,
        type: _type,
        amount: amount,
        categoryId: _type == TxnType.transfer ? null : _categoryId,
        toAccountId: _type == TxnType.transfer ? _toAccountId : null,
        toAmount: _type == TxnType.transfer
            ? (double.tryParse(_toAmountController.text.replaceAll(',', '')) ??
                  amount)
            : null,
        date: _date,
        note: _noteController.text.trim(),
        tagIds: _tagIds.toList(),
        recurringId: existing?.recurringId,
        createdAt: existing?.createdAt,
      );
      if (existing == null) {
        await store.addTxn(txn);
      } else {
        await store.updateTxn(txn);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final l10n = L10n.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l10n.t('txn_delete_confirm'),
      message: l10n.t('record_delete_msg'),
    );
    if (!ok) return;
    await store.deleteTxn(widget.txn!.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final store = context.watch<AppStore>();
    final tops = store.topCategories(_type);
    final children = _selectedTopId == null
        ? <Category>[]
        : store.childCategories(_selectedTopId!);
    final accounts = store.accountsOf(store.activeLedgerId);
    final isEditing = widget.txn != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 14, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.t(isEditing ? 'txn_edit_title' : 'txn_add_title'),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              if (isEditing)
                IconButton(
                  tooltip: l10n.t('action_delete'),
                  onPressed: _delete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: theme.colorScheme.error,
                  ),
                ),
              IconButton(
                tooltip: l10n.t('action_close'),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              22,
              4,
              22,
              20 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: SegmentedButton<TxnType>(
                    showSelectedIcon: false,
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
                    onSelectionChanged: (values) {
                      setState(() {
                        _type = values.first;
                        _categoryId = null;
                        _selectedTopId = store.topCategories(_type).isNotEmpty
                            ? store.topCategories(_type).first.id
                            : null;
                      });
                    },
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      l10n.currencySymbol(store.currency),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _amountController,
                        autofocus: !isEditing,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}'),
                          ),
                        ],
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1,
                        ),
                        decoration: InputDecoration(
                          hintText: l10n.t('txn_amount_hint'),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 4,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Divider(color: theme.colorScheme.outlineVariant),
                const SizedBox(height: 12),
                if (_type != TxnType.transfer) ...[
                  _label(l10n.t('txn_select_category')),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 78,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: tops.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final c = tops[index];
                        final selected = _selectedTopId == c.id;
                        return _CategoryBubble(
                          category: c,
                          label: l10n.categoryName(c),
                          selected: selected,
                          onTap: () {
                            setState(() {
                              _selectedTopId = c.id;
                              _categoryId = c.id;
                            });
                          },
                        );
                      },
                    ),
                  ),
                  if (children.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in children)
                          ChoiceChip(
                            label: Text(l10n.categoryName(c)),
                            selected: _categoryId == c.id,
                            onSelected: (_) =>
                                setState(() => _categoryId = c.id),
                          ),
                        if (_categoryId != null &&
                            _selectedTopId != null &&
                            children.isNotEmpty)
                          ActionChip(
                            avatar: const Icon(
                              Icons.subdirectory_arrow_left,
                              size: 14,
                            ),
                            label: Text(l10n.t('category_top')),
                            onPressed: () =>
                                setState(() => _categoryId = _selectedTopId),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                ],
                Row(
                  children: [
                    Expanded(
                      child: _dropdown(
                        label: l10n.t('txn_select_account'),
                        value: _accountId,
                        items: accounts,
                        onChanged: (v) => setState(() => _accountId = v),
                      ),
                    ),
                    if (_type == TxnType.transfer) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: _dropdown(
                          label: l10n.t('txn_to_account'),
                          value: _toAccountId,
                          items: accounts,
                          onChanged: (v) => setState(() => _toAccountId = v),
                        ),
                      ),
                    ],
                  ],
                ),
                if (_type == TxnType.transfer) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _toAmountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: l10n.t('txn_to_amount'),
                      hintText: l10n.t('label_optional'),
                      prefixText: '${l10n.currencySymbol(store.currency)} ',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _pickDate,
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: l10n.t('label_date'),
                            suffixIcon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 17,
                            ),
                          ),
                          child: Text(
                            '${l10n.fullDate(_date)}  ${l10n.weekday(_date)}',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ),
                    ),
                    if (_type != TxnType.transfer) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _accountId,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: l10n.t('label_account'),
                          ),
                          items: accounts
                              .map(
                                (a) => DropdownMenuItem(
                                  value: a.id,
                                  child: Text(
                                    a.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _accountId = v),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _noteController,
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: l10n.t('label_note'),
                    hintText: l10n.t('txn_note_hint'),
                    counterText: '',
                    prefixIcon: const Icon(Icons.edit_note_rounded),
                  ),
                ),
                if (store.data.tags.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _label(l10n.t('label_tags')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in store.data.tags)
                        FilterChip(
                          label: Text(tag.name),
                          selected: _tagIds.contains(tag.id),
                          onSelected: (on) {
                            setState(() {
                              if (on) {
                                _tagIds.add(tag.id);
                              } else {
                                _tagIds.remove(tag.id);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(l10n.t('action_save')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _label(String text) => Text(
    text,
    style: Theme.of(context).textTheme.labelMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62),
      fontWeight: FontWeight.w600,
    ),
  );

  Widget _dropdown({
    required String label,
    required String? value,
    required List<Account> items,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: items.any((a) => a.id == value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items
          .map(
            (a) => DropdownMenuItem(
              value: a.id,
              child: Text(a.name, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: onChanged,
    );
  }
}

class _CategoryBubble extends StatelessWidget {
  final Category category;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryBubble({
    required this.category,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = colorOf(category.colorValue);
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 72,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: selected
                    ? accent.withValues(alpha: 0.2)
                    : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? accent : Colors.transparent,
                  width: 1.4,
                ),
              ),
              child: Icon(iconFor(category.iconKey), color: accent, size: 22),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? accent
                    : scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
