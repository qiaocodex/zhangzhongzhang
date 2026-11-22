import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/auto_capture_service.dart';
import '../core/l10n.dart';
import '../widgets/common.dart';
import '../widgets/transaction_editor.dart';

class AutoCaptureScreen extends StatefulWidget {
  const AutoCaptureScreen({super.key});

  @override
  State<AutoCaptureScreen> createState() => _AutoCaptureScreenState();
}

class _AutoCaptureScreenState extends State<AutoCaptureScreen>
    with WidgetsBindingObserver {
  static const sampleUrl =
      'ledgerinhand://auto-capture?source=shortcut&text='
      '%E6%94%AF%E4%BB%98%E6%88%90%E5%8A%9F%0A%E4%BB%98%E6%AC%BE%E9'
      '%87%91%E9%A2%9D%EF%BC%9A50.00%E5%85%83%0A%E5%95%86%E6%88%B7'
      '%E5%85%A8%E7%A7%B0%EF%BC%9A%E7%A4%BA%E4%BE%8B%E4%BE%BF%E5'
      '%88%A9%E5%BA%97';

  bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;
  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AutoCaptureService>()
          ..refreshStatus()
          ..refresh();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<AutoCaptureService>()
        ..refreshStatus()
        ..refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<AutoCaptureService>();
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('auto_capture_title')),
        actions: [
          IconButton(
            tooltip: l10n.t('action_refresh'),
            onPressed: service.supported
                ? () {
                    service.refreshStatus();
                    service.refresh();
                  }
                : null,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
            children: [
              _statusCard(context, service, l10n, theme),
              const SizedBox(height: 14),
              _triggerCard(context, service, store, l10n, theme),
              const SizedBox(height: 14),
              SectionHeader(
                title: l10n.t('auto_capture_pending'),
                trailing: Text('${service.pendingCount}'),
              ),
              if (service.pending.isEmpty)
                SurfaceCard(
                  child: Text(
                    service.supported
                        ? l10n.t('auto_capture_empty')
                        : l10n.t('auto_capture_unsupported'),
                  ),
                )
              else
                for (final item in service.pending)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _itemCard(context, service, store, l10n, item),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusCard(
    BuildContext context,
    AutoCaptureService service,
    L10n l10n,
    ThemeData theme,
  ) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.screenshot_monitor_outlined,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.t('auto_capture_title'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (!service.initialized)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (service.supported && (service.enabled || _isIOS))
                Icon(Icons.verified_outlined, color: theme.colorScheme.primary),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            !service.supported
                ? l10n.t('auto_capture_unsupported')
                : _isIOS
                ? l10n.t('auto_capture_ios_ready')
                : service.enabled
                ? l10n.t('auto_capture_android_active')
                : l10n.t('auto_capture_android_need_permission'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          if (service.supported && _isAndroid && !service.enabled) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: service.openSettings,
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: Text(l10n.t('auto_capture_open_accessibility')),
            ),
          ],
          if (service.supported && _isIOS) ...[
            const SizedBox(height: 10),
            Text(
              l10n.t('auto_capture_ios_steps'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const SelectableText(
                sampleUrl,
                style: TextStyle(fontSize: 11.5),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _copySample,
              icon: const Icon(Icons.copy_rounded, size: 17),
              label: Text(l10n.t('auto_capture_copy_url')),
            ),
          ],
        ],
      ),
    );
  }

  Widget _triggerCard(
    BuildContext context,
    AutoCaptureService service,
    AppStore store,
    L10n l10n,
    ThemeData theme,
  ) {
    final accounts = store.accountsOf(store.activeLedgerId);
    final selectedAccountId =
        accounts.any((a) => a.id == store.settings.autoCaptureAccountId)
        ? store.settings.autoCaptureAccountId
        : (accounts.isEmpty ? null : accounts.first.id);
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: store.settings.autoCaptureConfirm,
            onChanged: service.supported ? service.setAutoConfirm : null,
            title: Text(l10n.t('auto_capture_auto_confirm')),
            subtitle: Text(
              l10n.t('auto_capture_auto_confirm_desc'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Text(
              l10n.t('auto_capture_triggers'),
              style: theme.textTheme.labelMedium,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final source in AutoCaptureService.supportedSources)
                ChoiceChip(
                  label: Text(_providerName(l10n, source)),
                  selected: store.settings.autoCaptureProviders.contains(
                    source,
                  ),
                  onSelected: service.supported
                      ? (value) => service.setProvider(source, value)
                      : null,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(l10n.t('ai_draft_account'), style: theme.textTheme.labelMedium),
          const SizedBox(height: 6),
          if (accounts.isEmpty)
            Text(
              l10n.t('txn_accounts_empty'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            )
          else
            DropdownButtonFormField<String>(
              value: selectedAccountId,
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                hintText: l10n.t('txn_select_account'),
              ),
              items: [
                for (final account in accounts)
                  DropdownMenuItem(
                    value: account.id,
                    child: Text(account.name),
                  ),
              ],
              onChanged: service.setAccountId,
            ),
        ],
      ),
    );
  }

  Widget _itemCard(
    BuildContext context,
    AutoCaptureService service,
    AppStore store,
    L10n l10n,
    AutoCaptureItem item,
  ) {
    final draft = service.parse(item);
    final merchant = draft.merchant.trim();
    final theme = Theme.of(context);
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if ((draft.amount ?? 0) > 0)
                      MoneyText(
                        draft.amount!,
                        style: theme.textTheme.titleLarge,
                      )
                    else
                      Text(
                        l10n.t('ocr_amount_missing'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        _providerName(l10n, item.source),
                        if (merchant.isNotEmpty) merchant,
                        l10n.fullDate(item.createdAt),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _SourceBadge(source: item.source),
            ],
          ),
          if (item.text.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              item.text.trim(),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => _review(context, service, store, item),
                icon: const Icon(Icons.edit_note_rounded, size: 18),
                label: Text(l10n.t('ocr_edit_confirm')),
              ),
              OutlinedButton.icon(
                onPressed: () => _discard(context, service, l10n, item),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text(l10n.t('action_delete')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _review(
    BuildContext context,
    AutoCaptureService service,
    AppStore store,
    AutoCaptureItem item,
  ) async {
    final draft = service.parse(item);
    final accounts = store.accountsOf(store.activeLedgerId);
    final selected =
        accounts.any((a) => a.id == store.settings.autoCaptureAccountId)
        ? store.settings.autoCaptureAccountId
        : (accounts.isEmpty ? null : accounts.first.id);
    final saved = await showTransactionEditor(
      context,
      initialType: draft.type,
      initialAmount: draft.amount,
      initialDate: draft.date ?? DateTime.now(),
      initialCategoryId: draft.categoryId,
      initialNote: draft.merchant,
      initialAccountId: selected,
    );
    if (saved == true && context.mounted) {
      await service.consume(item.id);
      if (context.mounted) showSnack(context, L10n.of(context).t('txn_saved'));
    }
  }

  Future<void> _discard(
    BuildContext context,
    AutoCaptureService service,
    L10n l10n,
    AutoCaptureItem item,
  ) async {
    final ok = await showConfirmDialog(
      context,
      title: l10n.t('record_delete_title'),
      message: l10n.t('auto_capture_discard_msg'),
    );
    if (ok && context.mounted) await service.discard(item);
  }

  Future<void> _copySample() async {
    await Clipboard.setData(const ClipboardData(text: sampleUrl));
    if (mounted) showSnack(context, L10n.of(context).t('auto_capture_copied'));
  }

  String _providerName(L10n l10n, String source) => switch (source) {
    'alipay' => l10n.t('auto_capture_alipay'),
    'wechat' => l10n.t('auto_capture_wechat'),
    'unionpay' => l10n.t('auto_capture_unionpay'),
    'shortcut' => l10n.t('auto_capture_shortcut'),
    _ => l10n.t('label_unknown'),
  };
}

class _SourceBadge extends StatelessWidget {
  final String source;

  const _SourceBadge({required this.source});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = switch (source) {
      'alipay' => 'Alipay',
      'wechat' => 'WeChat',
      'unionpay' => 'UnionPay',
      _ => source,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
