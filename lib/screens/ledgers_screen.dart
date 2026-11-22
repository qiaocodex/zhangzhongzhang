import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/ui_utils.dart';
import '../widgets/common.dart';

class LedgersScreen extends StatelessWidget {
  const LedgersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('ledger_manage')),
        actions: [
          IconButton(
            tooltip: l10n.t('ledger_add'),
            onPressed: () => _openDialog(context),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              for (final ledger in store.data.ledgers) ...[
                SurfaceCard(
                  onTap: ledger.id == store.activeLedgerId
                      ? null
                      : () => store.selectLedger(ledger.id),
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: colorOf(ledger.colorValue)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          iconFor(ledger.iconKey),
                          color: colorOf(ledger.colorValue),
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    ledger.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (ledger.id == store.activeLedgerId) ...[
                                  const SizedBox(width: 7),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      l10n.t('ledger_current'),
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w600,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${ledger.currency} · '
                              '${l10n.t('settings_account_count', {'n': '${store.accountsOf(ledger.id).length}'})} · '
                              '${l10n.t('settings_record_count', {'n': '${store.queryTxns(ledgerId: ledger.id).length}'})}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 10.5,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        l10n.money(
                          store.netAssets(ledger.id),
                          ledger.currency,
                          compact: true,
                        ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      PopupMenuButton<String>(
                        iconSize: 18,
                        icon: Icon(
                          Icons.more_vert_rounded,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.4,
                          ),
                        ),
                        onSelected: (value) async {
                          switch (value) {
                            case 'edit':
                              await _openDialog(context, ledger: ledger);
                              break;
                            case 'current':
                              await store.selectLedger(ledger.id);
                              break;
                            case 'delete':
                              final ok = await showConfirmDialog(
                                context,
                                title: l10n.t('action_delete'),
                                message: l10n.t('ledger_delete_msg'),
                              );
                              if (!ok) return;
                              final deleted = await store.deleteLedger(
                                ledger.id,
                              );
                              if (!deleted && context.mounted) {
                                showSnack(
                                  context,
                                  l10n.t('ledger_delete_hint'),
                                );
                              }
                              break;
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text(l10n.t('action_edit')),
                          ),
                          PopupMenuItem(
                            value: 'current',
                            child: Text(l10n.t('ledger_set_current')),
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
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _openDialog(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l10n.t('ledger_add')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openDialog(BuildContext context, {Ledger? ledger}) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _LedgerDialog(ledger: ledger),
    );
  }
}

class _LedgerDialog extends StatefulWidget {
  final Ledger? ledger;

  const _LedgerDialog({this.ledger});

  @override
  State<_LedgerDialog> createState() => _LedgerDialogState();
}

class _LedgerDialogState extends State<_LedgerDialog> {
  late final TextEditingController _name;
  late String _currency;
  late String _iconKey;
  late int _color;
  LedgerTemplate _template = LedgerTemplate.blank;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.ledger?.name ?? '');
    _currency = widget.ledger?.currency ?? 'CNY';
    _iconKey = widget.ledger?.iconKey ?? 'wallet';
    _color = widget.ledger?.colorValue ?? kColorPalette.first;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) {
      showSnack(
        context,
        l10n.t('misc_input_required', {'field': l10n.t('label_name')}),
      );
      return;
    }
    if (widget.ledger == null) {
      await store.addLedger(
        Ledger(
          id: newId('ledger_'),
          name: name,
          currency: _currency,
          iconKey: _iconKey,
          colorValue: _color,
        ),
        template: _template,
        l10n: l10n,
      );
    } else {
      final updated = widget.ledger!
        ..name = name
        ..currency = _currency
        ..iconKey = _iconKey
        ..colorValue = _color;
      await store.updateLedger(updated);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return AlertDialog(
      title: Text(l10n.t(widget.ledger == null ? 'ledger_add' : 'ledger_edit')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.ledger == null) ...[
                DropdownButtonFormField<LedgerTemplate>(
                  initialValue: _template,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l10n.t('ledger_template'),
                  ),
                  items: [
                    for (final template in LedgerTemplate.values)
                      DropdownMenuItem(
                        value: template,
                        child: Text(l10n.t('ledger_template_${template.name}')),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _template = value);
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.t('ledger_template_${_template.name}_hint'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.55),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: _name,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.t('ledger_name'),
                  hintText: l10n.t('ledger_name_hint'),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: InputDecoration(
                  labelText: l10n.t('ledger_currency'),
                ),
                items: const [
                  DropdownMenuItem(value: 'CNY', child: Text('¥ 人民币 CNY')),
                  DropdownMenuItem(value: 'USD', child: Text('\$ 美元 USD')),
                  DropdownMenuItem(value: 'EUR', child: Text('€ 欧元 EUR')),
                  DropdownMenuItem(value: 'JPY', child: Text('¥ 日元 JPY')),
                  DropdownMenuItem(value: 'HKD', child: Text('HK\$ 港币 HKD')),
                  DropdownMenuItem(value: 'GBP', child: Text('£ 英镑 GBP')),
                  DropdownMenuItem(value: 'KRW', child: Text('₩ 韩元 KRW')),
                ],
                onChanged: (v) => setState(() => _currency = v ?? 'CNY'),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.t('label_icon'),
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final key in [
                    'wallet',
                    'briefcase',
                    'home',
                    'travel',
                    'savings',
                    'star',
                  ])
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => _iconKey = key),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: _iconKey == key
                              ? colorOf(_color).withValues(alpha: 0.15)
                              : Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _iconKey == key
                                ? colorOf(_color)
                                : Colors.transparent,
                          ),
                        ),
                        child: Icon(iconFor(key), size: 19),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                l10n.t('label_color'),
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  for (final color in kColorPalette.take(8))
                    GestureDetector(
                      onTap: () => setState(() => _color = color),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: colorOf(color),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == color
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: _color == color
                            ? const Icon(
                                Icons.check,
                                size: 14,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                ],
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
