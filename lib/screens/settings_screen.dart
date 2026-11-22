import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_meta.dart';
import '../core/app_store.dart';
import '../core/biometric_service.dart';
import '../core/csv_io.dart';
import '../core/file_io.dart';
import '../core/l10n.dart';
import '../core/perf_metrics.dart';
import '../core/ui_utils.dart';
import '../core/yaml_io.dart';
import '../widgets/common.dart';
import 'accounts_screen.dart';
import 'auto_capture_screen.dart';
import 'categories_screen.dart';
import 'ledgers_screen.dart';
import 'recurring_screen.dart';
import 'sync_screen.dart';
import 'tags_screen.dart';
import 'widgets_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final settings = store.settings;
    final ledger = store.ledger;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('nav_settings'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
            children: [
              SurfaceCard(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    const AppLogo(size: 54),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.t('app_name'),
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            l10n.t('app_tagline'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              _countPill(
                                context,
                                l10n.t('settings_ledger_count', {
                                  'n': '${store.data.ledgers.length}',
                                }),
                              ),
                              _countPill(
                                context,
                                l10n.t('settings_account_count', {
                                  'n':
                                      '${store.accountsOf(ledger?.id ?? '').length}',
                                }),
                              ),
                              _countPill(
                                context,
                                l10n.t('settings_record_count', {
                                  'n': '${store.data.transactions.length}',
                                }),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _sectionTitle(context, l10n.t('settings_appearance')),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.t('settings_theme_mode'),
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _themeModeChip(
                          context,
                          'system',
                          l10n.t('settings_follow_system'),
                          settings.themeMode,
                        ),
                        _themeModeChip(
                          context,
                          'light',
                          l10n.t('settings_light'),
                          settings.themeMode,
                        ),
                        _themeModeChip(
                          context,
                          'dark',
                          l10n.t('settings_dark'),
                          settings.themeMode,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      l10n.t('settings_theme_color'),
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        for (final color in kColorPalette.take(8))
                          _colorDot(context, color, settings.themeColor),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Divider(height: 26),
                    Row(
                      children: [
                        Icon(
                          Icons.translate_rounded,
                          size: 19,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.6,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.t('settings_language'),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        DropdownButton<String>(
                          value: settings.locale,
                          underline: const SizedBox.shrink(),
                          items: const [
                            DropdownMenuItem(value: 'zh', child: Text('简体中文')),
                            DropdownMenuItem(
                              value: 'zhHant',
                              child: Text('繁體中文'),
                            ),
                            DropdownMenuItem(
                              value: 'en',
                              child: Text('English'),
                            ),
                            DropdownMenuItem(
                              value: 'ko',
                              child: Text('한국어'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) store.setLocale(v);
                          },
                        ),
                      ],
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _showLanguageContributeDialog(context),
                        icon: const Icon(
                          Icons.volunteer_activism_rounded,
                          size: 18,
                        ),
                        label: Text(l10n.t('settings_lang_contribute')),
                      ),
                    ),
                    const Divider(height: 26),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: settings.hideAmounts,
                      onChanged: (_) => store.toggleHideAmounts(),
                      title: Text(
                        l10n.t('settings_hide_amounts'),
                        style: theme.textTheme.bodyMedium,
                      ),
                      subtitle: Text(
                        l10n.t('settings_hide_amounts_desc'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: settings.notifyBudget,
                      onChanged: (v) => store.setNotifyBudget(v),
                      title: Text(
                        l10n.t('settings_budget_notify'),
                        style: theme.textTheme.bodyMedium,
                      ),
                      subtitle: Text(
                        l10n.t('settings_budget_notify_desc'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _sectionTitle(context, l10n.t('settings_notifications')),
              SurfaceCard(
                padding: EdgeInsets.zero,
                child: _navTile(
                  context,
                  icon: Icons.notifications_active_outlined,
                  title: l10n.t('notif_permission_title'),
                  subtitle: l10n.t('notif_permission_desc'),
                  onTap: () async {
                    final ok = await store.requestNotificationPermission();
                    if (context.mounted) {
                      showSnack(
                        context,
                        l10n.t(
                          ok ? 'notif_permission_ok' : 'notif_permission_denied',
                        ),
                      );
                    }
                  },
                ),
              ),
              _sectionTitle(context, l10n.t('widgets_title')),
              SurfaceCard(
                padding: EdgeInsets.zero,
                child: _navTile(
                  context,
                  icon: Icons.widgets_outlined,
                  title: l10n.t('widgets_title'),
                  subtitle: l10n.t('widgets_subtitle'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WidgetsScreen()),
                  ),
                ),
              ),
              _sectionTitle(context, l10n.t('settings_security')),
              SurfaceCard(
                padding: EdgeInsets.zero,
                child: const _BiometricSwitch(),
              ),
              _sectionTitle(context, l10n.t('settings_manage')),
              SurfaceCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _navTile(
                      context,
                      icon: Icons.menu_book_rounded,
                      title: l10n.t('settings_ledgers'),
                      subtitle: l10n.t('settings_ledger_count', {
                        'n': '${store.data.ledgers.length}',
                      }),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const LedgersScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.account_balance_wallet_outlined,
                      title: l10n.t('settings_accounts'),
                      subtitle: l10n.t('settings_account_count', {
                        'n': '${store.accountsOf(ledger?.id ?? '').length}',
                      }),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const AccountsScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.category_outlined,
                      title: l10n.t('settings_categories'),
                      subtitle:
                          '${store.data.categories.length} · ${l10n.t('category_sub')}',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const CategoriesScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.label_outline_rounded,
                      title: l10n.t('settings_tags'),
                      subtitle: '${store.data.tags.length}',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const TagsScreen()),
                      ),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.autorenew_rounded,
                      title: l10n.t('settings_recurring'),
                      subtitle: '${store.data.rules.length}',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const RecurringScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _sectionTitle(context, l10n.t('settings_ai')),
              SurfaceCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      value: settings.cloudAiEnabled,
                      onChanged: (v) => store.updateSettings((s) {
                        s.cloudAiEnabled = v;
                      }),
                      secondary: Icon(
                        Icons.auto_awesome_outlined,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(
                        l10n.t('settings_ai_enable'),
                        style: theme.textTheme.bodyMedium,
                      ),
                      subtitle: Text(
                        settings.cloudAiEnabled
                            ? l10n.t('ai_cloud_mode')
                            : l10n.t('ai_local_mode'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.screenshot_monitor_outlined,
                      title: l10n.t('auto_capture_title'),
                      subtitle: l10n.t('ocr_empty_title'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const AutoCaptureScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.key_outlined,
                      title: l10n.t('settings_ai'),
                      subtitle: settings.aiApiKey.isEmpty
                          ? l10n.t('label_none')
                          : '${settings.aiApiKey.substring(0, settings.aiApiKey.length.clamp(0, 6))}••••',
                      onTap: () => _showAiDialog(context),
                    ),
                  ],
                ),
              ),
              _sectionTitle(context, l10n.t('settings_data')),
              SurfaceCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _navTile(
                      context,
                      icon: Icons.cloud_sync_outlined,
                      title: l10n.t('settings_cloud_sync'),
                      subtitle: store.syncSettings.provider.toUpperCase(),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SyncScreen()),
                      ),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.upload_file_rounded,
                      title: l10n.t('settings_import_csv'),
                      subtitle: l10n.t('settings_import_hint'),
                      onTap: () => _importCsv(context),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.download_rounded,
                      title: l10n.t('settings_export_csv'),
                      subtitle: l10n.t('settings_export_hint'),
                      onTap: () => _exportCsv(context),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        Icons.schedule_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(l10n.t('settings_auto_backup')),
                      subtitle: Text(l10n.t('settings_auto_backup_desc')),
                      visualDensity: VisualDensity.compact,
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.backup_outlined,
                      title: l10n.t('settings_export_backup'),
                      onTap: () => _exportBackup(context),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.description_outlined,
                      title: l10n.t('settings_export_yaml'),
                      onTap: () => _exportYaml(context),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.restore_rounded,
                      title: l10n.t('settings_import_backup'),
                      onTap: () => _importBackup(context),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.science_outlined,
                      title: l10n.t('settings_sample_data'),
                      subtitle: l10n.t('settings_sample_data_desc'),
                      onTap: () => _loadSample(context),
                    ),
                    const Divider(height: 1),
                    _navTile(
                      context,
                      icon: Icons.delete_forever_outlined,
                      title: l10n.t('settings_clear_data'),
                      danger: true,
                      onTap: () => _clearData(context),
                    ),
                  ],
                ),
              ),
              _sectionTitle(context, l10n.t('settings_about')),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l10n.t('settings_privacy'),
                          style: theme.textTheme.titleSmall,
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.09,
                            ),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            l10n.t('misc_offline'),
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.t('settings_privacy_desc'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.6,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Icon(
                          Icons.folder_open_rounded,
                          size: 15,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.4,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            l10n.t('settings_open_source'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                        ),
                        Text(
                          l10n.t('settings_version', {'v': kAppVersion}),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 10.5,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.t('perf_diag_value', {
                        'init': '${PerfMetrics.instance.initMs ?? "—"}',
                        'first': '${PerfMetrics.instance.firstFrameMs ?? "—"}',
                        'save': '${PerfMetrics.instance.lastPersistMs ?? "—"}',
                        'sync': '${PerfMetrics.instance.lastSyncMs ?? "—"}',
                      }),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Center(
                child: Text(
                  'LedgerInHand · Made with Flutter',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.25),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 9),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
        letterSpacing: 0.2,
      ),
    ),
  );

  Widget _countPill(BuildContext context, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10),
    ),
  );

  Widget _themeModeChip(
    BuildContext context,
    String value,
    String label,
    String current,
  ) {
    return ChoiceChip(
      label: Text(label),
      selected: current == value,
      onSelected: (_) => context.read<AppStore>().setThemeMode(value),
    );
  }

  Widget _colorDot(BuildContext context, int color, int current) {
    final c = colorOf(color);
    final selected = color == current;
    return GestureDetector(
      onTap: () => context.read<AppStore>().setThemeColor(color),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.onSurface
                : Colors.transparent,
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: c.withValues(alpha: 0.3),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: selected
            ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
            : null,
      ),
    );
  }

  Widget _navTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    VoidCallback? onTap,
    bool danger = false,
  }) {
    final theme = Theme.of(context);
    return ListTile(
      onTap: onTap,
      leading: Icon(
        icon,
        size: 20,
        color: danger
            ? theme.colorScheme.error
            : theme.colorScheme.onSurface.withValues(alpha: 0.7),
      ),
      title: Text(
        title,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: danger ? theme.colorScheme.error : null,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.42),
              ),
            ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 18,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
      ),
      dense: subtitle != null,
      visualDensity: VisualDensity.compact,
    );
  }

  bool _isSecureAiEndpoint(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme) return false;
    if (uri.scheme.toLowerCase() == 'https') return true;
    final host = uri.host.toLowerCase();
    return host == 'localhost' || host == '127.0.0.1' || host == '::1';
  }

  Future<void> _showAiDialog(BuildContext context) async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final keyController = TextEditingController(text: store.settings.aiApiKey);
    final modelController = TextEditingController(text: store.settings.aiModel);
    final endpointController = TextEditingController(
      text: store.settings.aiEndpoint,
    );
    var enabled = store.settings.cloudAiEnabled;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l10n.t('settings_ai')),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: keyController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l10n.t('settings_ai_key'),
                      hintText: 'xxxxxxxx.xxxxxxxx',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: modelController,
                    decoration: InputDecoration(
                      labelText: l10n.t('settings_ai_model'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: endpointController,
                    decoration: InputDecoration(
                      labelText: l10n.t('settings_ai_endpoint'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: enabled,
                    onChanged: (v) => setDialogState(() => enabled = v),
                    title: Text(
                      l10n.t('settings_ai_enable'),
                      style: Theme.of(ctx).textTheme.bodyMedium,
                    ),
                  ),
                  Text(
                    l10n.t('settings_ai_hint'),
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      height: 1.5,
                      color: Theme.of(ctx).colorScheme.onSurface
                          .withValues(alpha: 0.5),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.t('settings_cloud_disclaimer'),
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      fontSize: 10.5,
                      color: Theme.of(ctx).colorScheme.onSurface
                          .withValues(alpha: 0.38),
                    ),
                  ),
                ],
              ),
            ),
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

    if (saved == true) {
      final endpoint = endpointController.text.trim().isEmpty
          ? 'https://open.bigmodel.cn/api/paas/v4/chat/completions'
          : endpointController.text.trim();
      if (!_isSecureAiEndpoint(endpoint)) {
        if (context.mounted) {
          showSnack(context, l10n.t('ai_endpoint_insecure'));
        }
      } else {
        await store.updateSettings((s) {
          s.aiApiKey = keyController.text.trim();
          s.aiModel = modelController.text.trim().isEmpty
              ? 'glm-4.5-flash'
              : modelController.text.trim();
          s.aiEndpoint = endpoint;
          s.cloudAiEnabled = enabled;
        });
        if (context.mounted) {
          showSnack(context, l10n.t('settings_saved'));
        }
      }
    }
    keyController.dispose();
    modelController.dispose();
    endpointController.dispose();
  }

  Future<void> _importCsv(BuildContext context) async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    try {
      final bytes = await pickFileBytes(extensions: ['csv', 'txt']);
      if (bytes == null) return;
      final decoded = CsvService.decodeBytes(bytes);
      final result = CsvService.importCsv(decoded, store, l10n);
      if (result.txns.isEmpty) {
        if (context.mounted) {
          showSnack(
            context,
            l10n.t('settings_import_fail', {'e': 'no valid rows'}),
          );
        }
        return;
      }
      await store.importTransactions(result.txns);
      if (context.mounted) {
        showSnack(
          context,
          l10n.t('settings_import_ok', {'n': '${result.txns.length}'}),
        );
      }
    } catch (e) {
      if (context.mounted) {
        showSnack(context, l10n.t('settings_import_fail', {'e': '$e'}));
      }
    }
  }

  Future<void> _exportCsv(BuildContext context) async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    try {
      final txns = store.queryTxns(ledgerId: store.activeLedgerId);
      final content = CsvService.exportCsv(txns, store, l10n);
      final ok = await saveTextFile(
        fileName:
            'ledger_in_hand_${DateTime.now().toString().substring(0, 10)}.csv',
        content: content,
        extension: 'csv',
        withBom: true,
      );
      if (ok && context.mounted) {
        showSnack(context, l10n.t('settings_export_ok'));
      }
    } catch (e) {
      if (context.mounted) {
        showSnack(context, l10n.t('settings_import_fail', {'e': '$e'}));
      }
    }
  }

  Future<void> _exportBackup(BuildContext context) async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    try {
      final ok = await saveTextFile(
        fileName:
            'ledger_in_hand_backup_${DateTime.now().toString().substring(0, 10)}.json',
        content: store.exportBackupJson(),
        extension: 'json',
      );
      if (ok && context.mounted) {
        showSnack(context, l10n.t('settings_export_ok'));
      }
    } catch (e) {
      if (context.mounted) {
        showSnack(context, l10n.t('settings_import_fail', {'e': '$e'}));
      }
    }
  }

  Future<void> _exportYaml(BuildContext context) async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    try {
      final ok = await saveTextFile(
        fileName:
            'ledger_in_hand_config_${DateTime.now().toString().substring(0, 10)}.yaml',
        content: YamlService.exportConfig(store),
        extension: 'yaml',
      );
      if (ok && context.mounted) {
        showSnack(context, l10n.t('settings_export_ok'));
      }
    } catch (e) {
      if (context.mounted) {
        showSnack(context, l10n.t('settings_import_fail', {'e': '$e'}));
      }
    }
  }

  Future<void> _importBackup(BuildContext context) async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    try {
      final content = await pickTextFile(extensions: ['json']);
      if (content == null) return;
      if (!context.mounted) return;
      final ok = await showConfirmDialog(
        context,
        title: l10n.t('settings_import_backup'),
        message: l10n.t('settings_clear_msg'),
        danger: false,
      );
      if (!ok) return;
      await store.importBackupJson(content);
      if (context.mounted) {
        showSnack(context, l10n.t('settings_import_ok', {'n': '✓'}));
      }
    } catch (e) {
      if (context.mounted) {
        showSnack(context, l10n.t('settings_import_fail', {'e': '$e'}));
      }
    }
  }

  Future<void> _clearData(BuildContext context) async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l10n.t('settings_clear_title'),
      message: l10n.t('settings_clear_msg'),
    );
    if (!ok) return;
    await store.clearAllData();
    if (context.mounted) showSnack(context, l10n.t('settings_cleared'));
  }

  Future<void> _loadSample(BuildContext context) async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    await store.loadDemoData();
    if (context.mounted) showSnack(context, l10n.t('settings_saved'));
  }

  void _showLanguageContributeDialog(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('settings_lang_contribute')),
        content: Text(
          l10n.t('lang_contribute_desc'),
          style: theme.textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.t('action_close')),
          ),
        ],
      ),
    );
  }
}

class _BiometricSwitch extends StatefulWidget {
  const _BiometricSwitch();

  @override
  State<_BiometricSwitch> createState() => _BiometricSwitchState();
}

class _BiometricSwitchState extends State<_BiometricSwitch> {
  bool? _supported;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<BiometricService>().isSupported().then((value) {
        if (mounted) setState(() => _supported = value);
      });
    });
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final failed = l10n.t('biometric_failed');
    try {
      if (!value) {
        await store.updateSettings((s) {
          s.requireBiometric = false;
        });
        return;
      }
      final ok = await context.read<BiometricService>().unlock(
        l10n.t('biometric_reason'),
      );
      if (ok) {
        await store.updateSettings((s) {
          s.requireBiometric = true;
        });
      } else {
        messenger.showSnackBar(SnackBar(content: Text(failed)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);

    if (_supported == null) {
      return SwitchListTile.adaptive(
        value: false,
        onChanged: null,
        secondary: Icon(
          Icons.shield_outlined,
          color: theme.colorScheme.primary,
        ),
        title: Text(l10n.t('biometric_title')),
        subtitle: Text(l10n.t('biometric_checking')),
      );
    }
    if (!_supported!) {
      return ListTile(
        leading: Icon(Icons.shield_outlined, color: theme.colorScheme.primary),
        title: Text(l10n.t('biometric_title')),
        subtitle: Text(l10n.t('biometric_unavailable')),
      );
    }
    return SwitchListTile.adaptive(
      value: store.settings.requireBiometric,
      onChanged: _busy ? null : _toggle,
      secondary: Icon(
        Icons.fingerprint_rounded,
        color: theme.colorScheme.primary,
      ),
      title: Text(l10n.t('biometric_title')),
      subtitle: Text(
        store.settings.requireBiometric
            ? l10n.t('biometric_enabled_desc')
            : l10n.t('biometric_disabled_desc'),
      ),
    );
  }
}
