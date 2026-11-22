import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/encrypted_snapshot.dart';
import '../core/l10n.dart';
import '../core/sync_service.dart';
import '../widgets/common.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  late String _provider;
  late bool _encryptSnapshot;
  late final TextEditingController _endpoint;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _apiKey;
  late final TextEditingController _accessKey;
  late final TextEditingController _secretKey;
  late final TextEditingController _bucket;
  late final TextEditingController _region;
  late final TextEditingController _remotePath;
  late final TextEditingController _refreshToken;
  late final TextEditingController _appId;
  late final TextEditingController _appSecret;
  late final TextEditingController _encryptionPassword;
  String? _busy;

  @override
  void initState() {
    super.initState();
    final settings = context.read<AppStore>().syncSettings;
    _provider = settings.provider;
    _encryptSnapshot = settings.encryptSnapshot;
    _endpoint = TextEditingController(text: settings.endpoint);
    _username = TextEditingController(text: settings.username);
    _password = TextEditingController(text: settings.password);
    _apiKey = TextEditingController(text: settings.apiKey);
    _accessKey = TextEditingController(text: settings.accessKey);
    _secretKey = TextEditingController(text: settings.secretKey);
    _bucket = TextEditingController(text: settings.bucket);
    _region = TextEditingController(text: settings.region);
    _remotePath = TextEditingController(text: settings.remotePath);
    _refreshToken = TextEditingController(text: settings.refreshToken);
    _appId = TextEditingController(text: settings.appId);
    _appSecret = TextEditingController(text: settings.appSecret);
    _encryptionPassword = TextEditingController(
      text: settings.encryptionPassword,
    );
  }

  @override
  void dispose() {
    for (final controller in [
      _endpoint,
      _username,
      _password,
      _apiKey,
      _accessKey,
      _secretKey,
      _bucket,
      _region,
      _remotePath,
      _refreshToken,
      _appId,
      _appSecret,
      _encryptionPassword,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final store = context.read<AppStore>();
    await store.updateSyncSettings((s) {
      s.provider = _provider;
      s.endpoint = _endpoint.text.trim();
      s.username = _username.text.trim();
      s.password = _password.text;
      s.apiKey = _apiKey.text.trim();
      s.accessKey = _accessKey.text.trim();
      s.secretKey = _secretKey.text;
      s.bucket = _bucket.text.trim();
      s.region = _region.text.trim();
      s.remotePath =
          _remotePath.text.trim().isEmpty && _provider != 'ledgerCloud'
          ? 'ledger-in-hand/backup.json'
          : _remotePath.text.trim();
      s.refreshToken = _refreshToken.text.trim();
      s.appId = _appId.text.trim();
      s.appSecret = _appSecret.text;
      s.encryptSnapshot = _encryptSnapshot;
      s.encryptionPassword = _encryptSnapshot ? _encryptionPassword.text : '';
    });
  }

  String _errorMessage(BuildContext context, Object error) {
    final l10n = L10n.of(context);
    final code = switch (error) {
      SyncException() => error.code,
      EncryptedSnapshotException() => error.code,
      FormatException() => 'invalid_snapshot',
      _ => null,
    };
    const known = <String, String>{
      'missing_encryption_password': 'sync_err_missing_encryption_password',
      'invalid_encryption_password': 'sync_err_invalid_encryption_password',
      'invalid_encrypted_snapshot': 'sync_err_invalid_encrypted_snapshot',
      'icloud_unavailable': 'sync_err_icloud_unavailable',
      'icloud_container_failed': 'sync_err_icloud_unavailable',
      'icloud_unsupported': 'sync_err_icloud_unsupported',
      'pan_missing_token': 'sync_err_pan_missing_token',
      'pan_token_invalid': 'sync_err_pan_token_invalid',
    };
    if (code != null) {
      final key = known[code];
      if (key != null) return l10n.t(key);
      return l10n.t('sync_error', {'e': code});
    }
    return l10n.t('sync_error', {'e': '$error'});
  }

  Future<void> _test() async {
    final l10n = L10n.of(context);
    await _save();
    if (!mounted) return;
    setState(() => _busy = 'test');
    try {
      final remote = await CloudSyncService(context.read<AppStore>())
          .fetchRemote();
      if (!mounted) return;
      showSnack(
        context,
        l10n.t(remote == null ? 'sync_test_empty' : 'sync_test_ok'),
      );
    } catch (e) {
      if (mounted) {
        showSnack(context, _errorMessage(context, e));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _upload({bool force = false}) async {
    final l10n = L10n.of(context);
    await _save();
    if (!mounted) return;
    setState(() => _busy = 'upload');
    try {
      await CloudSyncService(context.read<AppStore>()).upload(force: force);
      if (mounted) showSnack(context, l10n.t('sync_upload_ok'));
    } on SyncConflictException {
      if (!mounted) return;
      final confirmed = await showConfirmDialog(
        context,
        title: l10n.t('sync_conflict_title'),
        message: l10n.t('sync_conflict_msg'),
        confirmLabel: l10n.t('sync_force_upload'),
      );
      if (confirmed && mounted) {
        setState(() => _busy = null);
        await _upload(force: true);
        return;
      }
    } catch (e) {
      if (mounted) {
        showSnack(context, _errorMessage(context, e));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _download() async {
    final l10n = L10n.of(context);
    await _save();
    if (!mounted) return;
    setState(() => _busy = 'download');
    try {
      final service = CloudSyncService(context.read<AppStore>());
      final remote = await service.fetchRemote();
      if (!mounted) return;
      if (remote == null) {
        showSnack(context, l10n.t('sync_no_remote'));
        return;
      }
      final confirmed = await showConfirmDialog(
        context,
        title: l10n.t('sync_download_title'),
        message: l10n.t('sync_download_msg'),
      );
      if (!confirmed || !mounted) return;
      await service.applyRemote(remote);
      if (mounted) showSnack(context, l10n.t('sync_download_ok'));
    } catch (e) {
      if (mounted) {
        showSnack(context, _errorMessage(context, e));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _incrementalSync() async {
    final l10n = L10n.of(context);
    await _save();
    if (!mounted) return;
    setState(() => _busy = 'incremental');
    try {
      final result = await IncrementalSyncService(context.read<AppStore>())
          .sync();
      if (mounted) {
        showSnack(
          context,
          l10n.t('sync_incremental_ok', {
            'pushed': '${result.pushed}',
            'pulled': '${result.pulled}',
          }),
        );
      }
    } catch (e) {
      if (mounted) showSnack(context, _errorMessage(context, e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final lastSync = store.syncSettings.lastSyncTime;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('sync_title'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              SurfaceCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 22,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.t('sync_privacy_hint'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.6,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.62,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.t('sync_provider'),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _providerChip('webdav', 'WebDAV'),
                        _providerChip('s3', 'S3 / R2 / MinIO'),
                        _providerChip('supabase', 'Supabase'),
                        _providerChip('ledgerCloud', 'LedgerInHand Cloud'),
                        _providerChip('icloud', 'iCloud'),
                        _providerChip('aliyunpan', '阿里云盘'),
                        _providerChip('baidupan', '百度网盘'),
                      ],
                    ),
                    const Divider(height: 28),
                    ..._providerFields(l10n),
                    const SizedBox(height: 12),
                    Text(
                      l10n.t('sync_${_provider}_hint'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.55,
                        fontSize: 11,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _busy != null
                            ? null
                            : () async {
                                await _save();
                                if (context.mounted) {
                                  showSnack(context, l10n.t('sync_saved'));
                                }
                              },
                        icon: const Icon(Icons.save_outlined, size: 17),
                        label: Text(l10n.t('sync_save')),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      title: Text(l10n.t('sync_encryption_title')),
                      subtitle: Text(l10n.t('sync_encryption_desc')),
                      value: _encryptSnapshot,
                      onChanged: _busy == null
                          ? (value) => setState(() {
                              _encryptSnapshot = value;
                            })
                          : null,
                    ),
                    if (_encryptSnapshot)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: _field(
                          _encryptionPassword,
                          l10n.t('sync_encryption_password'),
                          hint: l10n.t('sync_encryption_password_hint'),
                          obscure: true,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.t('sync_actions'),
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        if (_busy != null)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      lastSync == null
                          ? l10n.t('sync_never')
                          : l10n.t('sync_last', {
                              'time': l10n.fullDate(lastSync.toLocal()),
                            }),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.45,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_provider == 'ledgerCloud')
                          FilledButton.icon(
                            onPressed: _busy == null ? _incrementalSync : null,
                            icon: const Icon(Icons.sync_rounded, size: 17),
                            label: Text(l10n.t('sync_incremental')),
                          ),
                        OutlinedButton.icon(
                          onPressed: _busy == null ? _test : null,
                          icon: const Icon(
                            Icons.wifi_tethering_rounded,
                            size: 17,
                          ),
                          label: Text(l10n.t('sync_test')),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: _busy == null ? _download : null,
                          icon: const Icon(
                            Icons.cloud_download_outlined,
                            size: 17,
                          ),
                          label: Text(l10n.t('sync_download')),
                        ),
                        FilledButton.icon(
                          onPressed: _busy == null ? () => _upload() : null,
                          icon: const Icon(
                            Icons.cloud_upload_outlined,
                            size: 17,
                          ),
                          label: Text(l10n.t('sync_upload')),
                        ),
                      ],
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

  ChoiceChip _providerChip(String provider, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _provider == provider,
      onSelected: _busy == null
          ? (_) => setState(() => _provider = provider)
          : null,
    );
  }

  List<Widget> _providerFields(L10n l10n) {
    // iCloud 使用系统账户和应用私有容器，不需要额外配置项。
    if (_provider == 'icloud') return const [];
    final fields = <Widget>[
      _field(
        _endpoint,
        l10n.t('sync_endpoint'),
        hint: switch (_provider) {
          'webdav' => 'https://nas.example.com/dav/',
          's3' => 'https://<account>.r2.cloudflarestorage.com',
          'ledgerCloud' => 'https://ledger.example.com',
          _ => 'https://<project>.supabase.co',
        },
      ),
    ];
    if (_provider == 'webdav') {
      fields.addAll([
        _field(_username, l10n.t('sync_username')),
        _field(_password, l10n.t('sync_password'), obscure: true),
      ]);
    } else if (_provider == 's3') {
      fields.addAll([
        _field(_bucket, l10n.t('sync_bucket')),
        _field(_region, l10n.t('sync_region'), hint: 'auto / us-east-1'),
        _field(_accessKey, l10n.t('sync_access_key')),
        _field(_secretKey, l10n.t('sync_secret_key'), obscure: true),
      ]);
    } else if (_provider == 'ledgerCloud') {
      // LedgerInHand Cloud 使用注册后返回的 Bearer 令牌
      fields.add(_field(_apiKey, l10n.t('sync_ledger_token'), obscure: true));
    } else if (_provider == 'aliyunpan') {
      // 阿里云盘：开放平台刷新令牌 + 应用凭据
      fields.addAll([
        _field(_refreshToken, l10n.t('sync_refresh_token'), obscure: true),
        _field(_appId, l10n.t('sync_app_id')),
        _field(_appSecret, l10n.t('sync_app_secret'), obscure: true),
      ]);
    } else if (_provider == 'baidupan') {
      // 百度网盘：开放平台凭据，路径自动归一到 /apps/ 下
      fields.addAll([
        _field(_apiKey, l10n.t('sync_api_token'), obscure: true),
        _field(_refreshToken, l10n.t('sync_refresh_token'), obscure: true),
        _field(_appId, l10n.t('sync_app_id')),
        _field(_appSecret, l10n.t('sync_app_secret'), obscure: true),
      ]);
    } else {
      fields.add(_field(_apiKey, l10n.t('sync_api_key'), obscure: true));
    }
    fields.add(
      _field(
        _remotePath,
        _provider == 'ledgerCloud'
            ? l10n.t('sync_ledger_id')
            : l10n.t('sync_remote_path'),
        hint: switch (_provider) {
          'supabase' => 'my-private-ledger',
          'ledgerCloud' => '在 Web 控制台复制的账本 ID',
          'baidupan' => '/apps/<你的应用名>/backup.json',
          _ => 'ledger-in-hand/backup.json',
        },
      ),
    );
    return fields;
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    bool obscure = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
  }
}
