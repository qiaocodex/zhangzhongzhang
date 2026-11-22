import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../widgets/common.dart';
import '../widgets/transaction_editor.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final ledger = store.ledger;
    final accounts = ledger == null ? <Account>[] : store.accountsOf(ledger.id);
    final net = ledger == null ? 0.0 : store.netAssets(ledger.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('account_manage')),
        actions: [
          IconButton(
            tooltip: l10n.t('account_transfer'),
            onPressed: accounts.length < 2
                ? null
                : () => showTransactionEditor(
                    context,
                    initialType: TxnType.transfer,
                  ),
            icon: const Icon(Icons.swap_horiz_rounded),
          ),
          IconButton(
            tooltip: l10n.t('account_add'),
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
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.t('home_net_assets'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          MoneyText(
                            net,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.08,
                        ),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 12,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l10n.t('misc_offline'),
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (accounts.isEmpty)
                SurfaceCard(
                  child: EmptyState(
                    icon: Icons.account_balance_wallet_outlined,
                    title: l10n.t('account_empty'),
                    action: FilledButton(
                      onPressed: () => _openDialog(context),
                      child: Text(l10n.t('account_add')),
                    ),
                  ),
                )
              else
                for (final account in accounts) ...[
                  SurfaceCard(
                    padding: const EdgeInsets.fromLTRB(16, 13, 8, 13),
                    onTap: () => _openDialog(context, account: account),
                    child: Row(
                      children: [
                        AccountAvatar(account: account, size: 42),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                account.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${_typeLabel(account.type, l10n)} · '
                                '${l10n.t('account_initial')} ${l10n.money(account.initialBalance, account.currencyOf(store))}',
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
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              l10n.t('account_current'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 9,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              store.settings.hideAmounts
                                  ? '••••'
                                  : l10n.money(
                                      store.accountBalance(account),
                                      account.currencyOf(store),
                                    ),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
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
                            if (value == 'edit') {
                              await _openDialog(context, account: account);
                            } else {
                              final l10n = L10n.of(context);
                              final ok = await showConfirmDialog(
                                context,
                                title: l10n.t('action_delete'),
                                message: l10n.t('account_delete_msg'),
                              );
                              if (!ok) return;
                              await store.deleteAccount(account.id);
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(l10n.t('action_edit')),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                l10n.t('action_delete'),
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _openDialog(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l10n.t('account_add')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _typeLabel(AccountType type, L10n l10n) {
    switch (type) {
      case AccountType.cash:
        return l10n.t('account_cash');
      case AccountType.debit:
        return l10n.t('account_debit');
      case AccountType.credit:
        return l10n.t('account_credit');
      case AccountType.investment:
        return l10n.t('account_investment');
      case AccountType.crypto:
        return l10n.t('account_crypto');
    }
  }

  Future<void> _openDialog(BuildContext context, {Account? account}) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _AccountDialog(account: account),
    );
  }
}

extension on Account {
  String currencyOf(AppStore store) {
    return store.ledgerById(ledgerId)?.currency ?? store.currency;
  }
}

class _AccountDialog extends StatefulWidget {
  final Account? account;

  const _AccountDialog({this.account});

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  late final TextEditingController _name;
  late final TextEditingController _balance;
  late AccountType _type;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.account?.name ?? '');
    _type = widget.account?.type ?? AccountType.debit;
    _balance = TextEditingController(
      text: widget.account == null
          ? ''
          : (widget.account!.initialBalance ==
                    widget.account!.initialBalance.roundToDouble()
                ? widget.account!.initialBalance.toStringAsFixed(0)
                : widget.account!.initialBalance.toStringAsFixed(2)),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    super.dispose();
  }

  (String, int) get _visual {
    switch (_type) {
      case AccountType.cash:
        return ('cash', 0xFF10B981);
      case AccountType.debit:
        return ('bank', 0xFF3B82F6);
      case AccountType.credit:
        return ('credit_card', 0xFF8B5CF6);
      case AccountType.investment:
        return ('investment', 0xFFF59E0B);
      case AccountType.crypto:
        return ('crypto', 0xFFF97316);
    }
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
    final balance = double.tryParse(_balance.text.trim()) ?? 0;
    final visual = _visual;
    if (widget.account == null) {
      await store.addAccount(
        Account(
          id: newId('acc_'),
          ledgerId: store.activeLedgerId,
          name: name,
          type: _type,
          initialBalance: balance,
          iconKey: visual.$1,
          colorValue: visual.$2,
        ),
      );
    } else {
      final updated = widget.account!
        ..name = name
        ..type = _type
        ..initialBalance = balance
        ..iconKey = visual.$1
        ..colorValue = visual.$2;
      await store.updateAccount(updated);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final store = context.watch<AppStore>();
    return AlertDialog(
      title: Text(
        l10n.t(widget.account == null ? 'account_add' : 'account_edit'),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.t('label_name'),
                  hintText: l10n.t('account_name_hint'),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<AccountType>(
                initialValue: _type,
                decoration: InputDecoration(labelText: l10n.t('account_type')),
                items: [
                  DropdownMenuItem(
                    value: AccountType.cash,
                    child: Text(l10n.t('account_cash')),
                  ),
                  DropdownMenuItem(
                    value: AccountType.debit,
                    child: Text(l10n.t('account_debit')),
                  ),
                  DropdownMenuItem(
                    value: AccountType.credit,
                    child: Text(l10n.t('account_credit')),
                  ),
                  DropdownMenuItem(
                    value: AccountType.investment,
                    child: Text(l10n.t('account_investment')),
                  ),
                  DropdownMenuItem(
                    value: AccountType.crypto,
                    child: Text(l10n.t('account_crypto')),
                  ),
                ],
                onChanged: (v) => setState(() => _type = v ?? _type),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _balance,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(r'^-?\d*\.?\d{0,2}'),
                  ),
                ],
                decoration: InputDecoration(
                  labelText: l10n.t('account_initial'),
                  prefixText: '${l10n.currencySymbol(store.currency)} ',
                  helperText: l10n.t('account_balance_hint'),
                  helperMaxLines: 2,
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
