import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import 'common.dart';
import 'transaction_editor.dart';

class TransactionTile extends StatelessWidget {
  final Txn txn;
  final bool showDate;
  final VoidCallback? onChanged;

  const TransactionTile({
    super.key,
    required this.txn,
    this.showDate = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final category = store.categoryById(txn.categoryId);
    final account = store.accountById(txn.accountId);
    final toAccount = store.accountById(txn.toAccountId);
    final isTransfer = txn.type == TxnType.transfer;
    final title = txn.note.isNotEmpty
        ? txn.note
        : (isTransfer
              ? l10n.t('label_transfer')
              : (category == null
                    ? l10n.t('label_unknown')
                    : l10n.categoryName(category)));
    final subtitleParts = <String>[
      if (showDate) l10n.date(txn.date),
      if (!isTransfer && category != null) l10n.categoryName(category),
      if (account != null) account.name,
      if (isTransfer && toAccount != null) '→ ${toAccount.name}',
    ];
    final tags = txn.tagIds
        .map((id) => store.tagById(id))
        .whereType<TagItem>()
        .toList();

    final amountColor = switch (txn.type) {
      TxnType.income => const Color(0xFF12B76A),
      TxnType.expense => theme.colorScheme.onSurface,
      TxnType.transfer => theme.colorScheme.primary,
    };
    final amountText = store.settings.hideAmounts
        ? '••••'
        : '${txn.type == TxnType.income ? '+' : (txn.type == TxnType.expense ? '-' : '')}'
              '${l10n.money(txn.amount, store.currency)}';

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final changed = await showTransactionEditor(context, txn: txn);
        if (changed == true) onChanged?.call();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
        child: Row(
          children: [
            isTransfer
                ? Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.swap_horiz_rounded,
                      color: theme.colorScheme.primary,
                      size: 20,
                    ),
                  )
                : CategoryAvatar(category: category),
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
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (txn.recurringId != null) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.autorenew_rounded,
                          size: 12,
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      fontSize: 11.5,
                    ),
                  ),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 4,
                      children: tags
                          .take(3)
                          .map((t) => TagPill(tag: t))
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amountText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: amountColor,
                  ),
                ),
                if (txn.type == TxnType.transfer &&
                    txn.toAmount != null &&
                    txn.toAmount != txn.amount)
                  Text(
                    l10n.money(txn.toAmount!, store.currency),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.45,
                      ),
                    ),
                  ),
              ],
            ),
            PopupMenuButton<String>(
              icon: Icon(
                Icons.more_vert_rounded,
                size: 18,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              ),
              tooltip: l10n.t('label_more'),
              onSelected: (value) async {
                if (value == 'edit') {
                  final changed = await showTransactionEditor(
                    context,
                    txn: txn,
                  );
                  if (changed == true) onChanged?.call();
                } else if (value == 'delete') {
                  final ok = await showConfirmDialog(
                    context,
                    title: l10n.t('record_delete_title'),
                    message: l10n.t('record_delete_msg'),
                  );
                  if (ok) {
                    await store.deleteTxn(txn.id);
                    if (context.mounted) {
                      showSnack(context, l10n.t('record_deleted'));
                    }
                    onChanged?.call();
                  }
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
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
