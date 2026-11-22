import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_store.dart';
import 'l10n.dart';
import 'models.dart';
import 'ocr_service.dart';

class AutoCaptureItem {
  final String id;
  final String text;
  final String? path;
  final Uint8List? bytes;
  final String source;
  final DateTime createdAt;

  const AutoCaptureItem({
    required this.id,
    required this.text,
    required this.path,
    required this.bytes,
    required this.source,
    required this.createdAt,
  });

  factory AutoCaptureItem.fromMap(Map<Object?, Object?> map) {
    final raw = map['createdAt'];
    final createdAt = raw is num
        ? DateTime.fromMillisecondsSinceEpoch(raw.toInt())
        : DateTime.tryParse(raw?.toString() ?? '') ?? DateTime.now();
    final bytes = map['bytes'];
    return AutoCaptureItem(
      id: map['id']?.toString() ?? '',
      text: map['text']?.toString() ?? '',
      path: map['path']?.toString(),
      bytes: bytes is Uint8List
          ? bytes
          : bytes is List<int>
          ? Uint8List.fromList(bytes)
          : null,
      source: map['source']?.toString() ?? 'unknown',
      createdAt: createdAt,
    );
  }
}

class AutoCaptureService extends ChangeNotifier {
  static const channelName = 'ledger_in_hand/auto_capture';
  static const supportedSources = ['alipay', 'wechat', 'unionpay'];

  final AppStore store;
  final MethodChannel channel;

  bool initialized = false;
  bool supported = false;
  bool enabled = false;
  bool processing = false;
  final List<AutoCaptureItem> _pending = [];

  AutoCaptureService(this.store, {MethodChannel? channel})
    : channel = channel ?? const MethodChannel(channelName);

  List<AutoCaptureItem> get pending => List.unmodifiable(_pending);
  int get pendingCount => _pending.length;

  Future<void> initialize() async {
    if (!_supportedPlatform) {
      supported = false;
      initialized = true;
      notifyListeners();
      return;
    }
    channel.setMethodCallHandler(_onNativeMessage);
    try {
      supported = await channel.invokeMethod<bool>('isSupported') ?? false;
    } catch (_) {
      supported = false;
    }
    if (!supported) {
      initialized = true;
      notifyListeners();
      return;
    }
    await _syncProviders();
    await refreshStatus();
    await refresh();
    initialized = true;
    notifyListeners();
    unawaited(processAutomatic());
  }

  Future<void> refresh() async {
    if (!supported) return;
    try {
      final items =
          await channel.invokeListMethod<Map<Object?, Object?>>('pending') ??
          const [];
      _pending
        ..clear()
        ..addAll(items.map(AutoCaptureItem.fromMap));
      notifyListeners();
    } catch (_) {
      // 原生通道不可用时保持已有队列，避免误删待确认数据。
    }
  }

  Future<void> refreshStatus() async {
    if (!supported) return;
    try {
      enabled = await channel.invokeMethod<bool>('isEnabled') ?? false;
      notifyListeners();
    } catch (_) {
      // 权限查询失败时不影响待确认队列显示。
    }
  }

  Future<void> openSettings() async {
    if (!supported) return;
    try {
      await channel.invokeMethod<void>('openSettings');
    } catch (_) {
      // 用户可从系统设置手动开启，失败不阻断 UI。
    }
  }

  Future<void> setAutoConfirm(bool value) async {
    if (store.settings.autoCaptureConfirm == value) return;
    await store.updateSettings((s) {
      s.autoCaptureConfirm = value;
    });
    notifyListeners();
    if (value) unawaited(processAutomatic());
  }

  Future<void> setAccountId(String? accountId) async {
    final accounts = store.accountsOf(store.activeLedgerId);
    final next = accounts.any((a) => a.id == accountId)
        ? accountId
        : (accounts.isEmpty ? null : accounts.first.id);
    await store.updateSettings((s) {
      s.autoCaptureAccountId = next;
    });
    notifyListeners();
  }

  Future<void> setProvider(String source, bool value) async {
    final next = List<String>.from(store.settings.autoCaptureProviders);
    if (value) {
      if (!next.contains(source)) next.add(source);
    } else {
      next.remove(source);
    }
    await store.updateSettings((s) {
      s.autoCaptureProviders = next;
    });
    await _syncProviders();
    notifyListeners();
  }

  OcrDraft parse(AutoCaptureItem item) {
    return ReceiptParser.parse(item.text, store, L10n(store.settings.locale));
  }

  Future<bool> consume(String id) async {
    _pending.removeWhere((item) => item.id == id);
    notifyListeners();
    try {
      await channel.invokeMethod<void>('consume', {'id': id});
      return true;
    } catch (_) {
      // 下次刷新仍会带出这条原生队列，避免重复记录。
      await refresh();
      return false;
    }
  }

  Future<bool> discard(AutoCaptureItem item) async {
    final ok = await consume(item.id);
    if (!ok) await refresh();
    return ok;
  }

  Future<void> processAutomatic() async {
    if (processing || !supported || !store.settings.autoCaptureConfirm) return;
    processing = true;
    notifyListeners();
    try {
      final queue = List<AutoCaptureItem>.from(_pending);
      for (final item in queue) {
        if (!store.settings.autoCaptureConfirm) break;
        final recorded = await _recordOnce(item);
        if (recorded) {
          await consume(item.id);
        }
      }
    } finally {
      processing = false;
      notifyListeners();
    }
  }

  Account? get _autoCaptureAccount {
    final accounts = store.accountsOf(store.activeLedgerId);
    if (accounts.isEmpty) return null;
    return accounts.firstWhere(
      (account) => account.id == store.settings.autoCaptureAccountId,
      orElse: () => accounts.first,
    );
  }

  Future<bool> _recordOnce(AutoCaptureItem item) async {
    final account = _autoCaptureAccount;
    if (account == null) return false;
    final draft = parse(item);
    final amount = draft.amount;
    if (amount == null || amount <= 0) return false;
    await store.addTxn(
      Txn(
        id: newId('txn_'),
        ledgerId: store.activeLedgerId,
        accountId: account.id,
        type: draft.type,
        amount: amount,
        categoryId: draft.categoryId,
        date: draft.date ?? DateTime.now(),
        note: draft.merchant,
      ),
    );
    return true;
  }

  Future<dynamic> _onNativeMessage(MethodCall call) async {
    if (call.method != 'captureAdded') return null;
    final arguments = call.arguments;
    if (arguments is Map) {
      final item = AutoCaptureItem.fromMap(arguments);
      if (!_pending.any((existing) => existing.id == item.id)) {
        _pending.insert(0, item);
        notifyListeners();
      }
    }
    unawaited(processAutomatic());
    return null;
  }

  Future<void> _syncProviders() async {
    if (!supported) return;
    try {
      await channel.invokeMethod<void>('setProviders', {
        'providers': store.settings.autoCaptureProviders
            .where(supportedSources.contains)
            .toList(),
      });
    } catch (_) {
      // 设置失败时保留上一次原生配置。
    }
  }

  bool get _supportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    super.dispose();
  }
}
