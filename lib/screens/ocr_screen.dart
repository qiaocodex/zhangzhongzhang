import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/file_io.dart';
import '../core/l10n.dart';
import '../core/local_ocr_engine.dart';
import '../core/models.dart';
import '../core/ocr_service.dart';
import '../widgets/common.dart';
import '../widgets/transaction_editor.dart';

enum _OcrStatus { processing, ready, error }

class _OcrItem {
  final OcrImage image;
  _OcrStatus status = _OcrStatus.processing;
  OcrDraft? draft;
  String? error;
  bool recorded = false;

  _OcrItem(this.image);
}

class OcrScreen extends StatefulWidget {
  const OcrScreen({super.key});

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  final ImagePicker _picker = ImagePicker();
  final List<_OcrItem> _items = [];
  bool _adding = false;
  bool _savingAll = false;
  String? _accountId;

  bool get _supportsCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _pickImages() async {
    if (_adding) return;
    try {
      final files = await pickBinaryFiles(
        extensions: const ['jpg', 'jpeg', 'png', 'webp'],
        allowMultiple: true,
      );
      if (files.isEmpty) return;
      await _addImages([
        for (final file in files)
          OcrImage(name: file.name, bytes: file.bytes, path: file.path),
      ]);
    } catch (_) {
      if (mounted) showSnack(context, L10n.of(context).t('ocr_photo_failed'));
    }
  }

  Future<void> _takePhoto() async {
    if (_adding) return;
    try {
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
        maxWidth: 4096,
      );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      await _addImages([
        OcrImage(name: photo.name, bytes: bytes, path: photo.path),
      ]);
    } catch (_) {
      if (mounted) showSnack(context, L10n.of(context).t('ocr_photo_failed'));
    }
  }

  Future<void> _addImages(List<OcrImage> images) async {
    setState(() {
      _adding = true;
      _items.addAll(images.map(_OcrItem.new));
    });
    final added = _items.sublist(_items.length - images.length);
    for (final item in added) {
      await _recognize(item);
    }
    if (mounted) setState(() => _adding = false);
  }

  Future<void> _recognize(_OcrItem item) async {
    if (!mounted || !_items.contains(item)) return;
    setState(() {
      item.status = _OcrStatus.processing;
      item.error = null;
    });
    try {
      final draft = await OcrService.recognize(
        image: item.image,
        store: context.read<AppStore>(),
        l10n: L10n.of(context),
      );
      if (!mounted || !_items.contains(item)) return;
      setState(() {
        item.draft = draft;
        item.status = _OcrStatus.ready;
      });
    } catch (error) {
      if (!mounted || !_items.contains(item)) return;
      setState(() {
        item.status = _OcrStatus.error;
        item.error = error is OcrException
            ? error.message
            : L10n.of(context).t('ocr_recognize_failed');
      });
    }
  }

  Future<void> _edit(_OcrItem item) async {
    final draft = item.draft;
    if (draft == null || item.recorded) return;
    final store = context.read<AppStore>();
    final accounts = store.accountsOf(store.activeLedgerId);
    final selected = accounts.any((a) => a.id == _accountId)
        ? _accountId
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
    if (saved == true && mounted) {
      setState(() {
        item.recorded = true;
        _accountId = selected;
      });
    }
  }

  Future<void> _saveAll() async {
    if (_savingAll) return;
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final accounts = store.accountsOf(store.activeLedgerId);
    final account = accounts.any((a) => a.id == _accountId)
        ? store.accountById(_accountId)
        : (accounts.isEmpty ? null : accounts.first);
    if (account == null) {
      showSnack(context, l10n.t('txn_accounts_empty'));
      return;
    }
    final pending = _items
        .where(
          (item) =>
              !item.recorded &&
              item.draft != null &&
              (item.draft!.amount ?? 0) > 0,
        )
        .toList();
    if (pending.isEmpty) return;
    setState(() => _savingAll = true);
    try {
      for (final item in pending) {
        final draft = item.draft!;
        await store.addTxn(
          Txn(
            id: newId('txn_'),
            ledgerId: store.activeLedgerId,
            accountId: account.id,
            type: draft.type,
            amount: draft.amount!,
            categoryId: draft.categoryId,
            date: draft.date ?? DateTime.now(),
            note: draft.merchant,
          ),
        );
        item.recorded = true;
      }
      _accountId = account.id;
      if (mounted) {
        setState(() {});
        showSnack(
          context,
          l10n.t('ocr_batch_saved', {'n': '${pending.length}'}),
        );
      }
    } finally {
      if (mounted) setState(() => _savingAll = false);
    }
  }

  void _showRawText(_OcrItem item) {
    final draft = item.draft;
    if (draft == null) return;
    final l10n = L10n.of(context);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('ocr_raw_title')),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (draft.rawText.isNotEmpty) ...[
                  Text(
                    l10n.t('ocr_engine_local'),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(draft.rawText),
                ],
                if (draft.cloudText.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text(
                    l10n.t('ocr_engine_cloud'),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(draft.cloudText),
                ],
                if (draft.rawText.isEmpty && draft.cloudText.isEmpty)
                  Text(l10n.t('ocr_no_text')),
              ],
            ),
          ),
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

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final accounts = store.accountsOf(store.activeLedgerId);
    final selectedAccount = accounts.any((a) => a.id == _accountId)
        ? _accountId
        : (accounts.isEmpty ? null : accounts.first.id);
    final pendingCount = _items
        .where(
          (item) =>
              !item.recorded &&
              item.draft != null &&
              (item.draft!.amount ?? 0) > 0,
        )
        .length;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('ocr_title')),
        actions: [
          IconButton(
            tooltip: l10n.t('ocr_add_images'),
            onPressed: _adding ? null : _pickImages,
            icon: const Icon(Icons.add_photo_alternate_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: [
              _toolbar(context, l10n),
              Expanded(
                child: _items.isEmpty
                    ? _empty(context, l10n)
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: _items.length,
                        itemBuilder: (context, index) =>
                            _itemCard(context, l10n, _items[index]),
                      ),
              ),
              if (_items.isNotEmpty)
                _batchFooter(
                  context,
                  l10n,
                  accounts,
                  selectedAccount,
                  pendingCount,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolbar(BuildContext context, L10n l10n) {
    final store = context.read<AppStore>();
    final cloud =
        store.settings.cloudAiEnabled &&
        store.settings.aiApiKey.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _adding ? null : _pickImages,
                  icon: const Icon(Icons.photo_library_outlined, size: 19),
                  label: Text(l10n.t('ocr_choose_images')),
                ),
              ),
              if (_supportsCamera) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _adding ? null : _takePhoto,
                    icon: const Icon(Icons.photo_camera_outlined, size: 19),
                    label: Text(l10n.t('ocr_take_photo')),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            cloud
                ? l10n.t('ocr_dual_hint')
                : LocalOcrEngine.isSupported
                ? l10n.t('ocr_local_hint')
                : l10n.t('ocr_local_unsupported'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.55),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context, L10n l10n) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.document_scanner_outlined,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(l10n.t('ocr_empty_title'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              l10n.t('ocr_empty_hint'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.6),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemCard(BuildContext context, L10n l10n, _OcrItem item) {
    final theme = Theme.of(context);
    final draft = item.draft;
    final store = context.read<AppStore>();
    return SurfaceCard(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 64,
              height: 76,
              child: Image.memory(
                item.image.bytes,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.receipt_long_outlined),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  draft?.merchant.isNotEmpty == true
                      ? draft!.merchant
                      : item.image.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 5),
                if (item.status == _OcrStatus.processing) ...[
                  Text(
                    l10n.t('ocr_processing'),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  const LinearProgressIndicator(minHeight: 2),
                ] else if (item.status == _OcrStatus.error) ...[
                  Text(
                    item.error ?? l10n.t('ocr_recognize_failed'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _adding ? null : () => _recognize(item),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(l10n.t('ocr_retry')),
                  ),
                ] else if (draft != null) ...[
                  Text(
                    draft.amount == null
                        ? l10n.t('ocr_amount_missing')
                        : l10n.money(
                            draft.type == TxnType.income
                                ? draft.amount!
                                : -draft.amount!,
                            store.currency,
                            signed: true,
                          ),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: draft.type == TxnType.income
                          ? const Color(0xFF12B76A)
                          : theme.colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${draft.date == null ? l10n.t('ocr_date_missing') : l10n.fullDate(draft.date!)} · ${_engineLabel(l10n, draft)}',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
                  ),
                  Wrap(
                    spacing: 4,
                    children: [
                      if (!item.recorded)
                        TextButton.icon(
                          onPressed: () => _edit(item),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: Text(l10n.t('ocr_edit_confirm')),
                        ),
                      if (item.recorded)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            l10n.t('ai_recorded'),
                            style: TextStyle(color: theme.colorScheme.primary),
                          ),
                        ),
                      IconButton(
                        tooltip: l10n.t('ocr_raw_title'),
                        onPressed: () => _showRawText(item),
                        icon: const Icon(Icons.text_snippet_outlined, size: 18),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.t('action_delete'),
            onPressed: _adding
                ? null
                : () => setState(() => _items.remove(item)),
            icon: const Icon(Icons.close_rounded, size: 19),
          ),
        ],
      ),
    );
  }

  String _engineLabel(L10n l10n, OcrDraft draft) {
    if (draft.usedLocal && draft.usedCloud) return l10n.t('ocr_engine_fused');
    if (draft.usedCloud) return l10n.t('ocr_engine_cloud');
    return l10n.t('ocr_engine_local');
  }

  Widget _batchFooter(
    BuildContext context,
    L10n l10n,
    List<Account> accounts,
    String? selectedAccount,
    int pendingCount,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: selectedAccount,
              decoration: InputDecoration(
                labelText: l10n.t('ai_draft_account'),
                isDense: true,
              ),
              items: [
                for (final account in accounts)
                  DropdownMenuItem(
                    value: account.id,
                    child: Text(account.name),
                  ),
              ],
              onChanged: (value) => setState(() => _accountId = value),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: pendingCount == 0 || _savingAll ? null : _saveAll,
            icon: _savingAll
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.playlist_add_check, size: 18),
            label: Text(l10n.t('ocr_batch_confirm', {'n': '$pendingCount'})),
          ),
        ],
      ),
    );
  }
}
