import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' hide Category;
import 'package:shared_preferences/shared_preferences.dart';

import 'backup_store.dart';
import 'budget_alerts.dart';
import 'key_value_store.dart';
import 'l10n.dart';
import 'local_database.dart';
import 'models.dart';
import 'notification_service.dart';
import 'perf_metrics.dart';
import 'security_vault.dart';
import 'sync_changes.dart';
import 'sync_settings.dart';
import 'sync_snapshot.dart';
import 'ui_utils.dart';

class AppStore extends ChangeNotifier {
  static const String _storageKey = 'ledger_in_hand_data_v1';
  static const String _syncStorageKey = 'ledger_in_hand_sync_v1';

  AppData data = AppData();
  SyncSettings syncSettings = SyncSettings();
  bool ready = false;
  String? currentLedgerId;

  final VaultKeyStore? _keyStore;
  final KeyValueStore? _storageOverride;
  final NotificationService notifications;
  SharedPreferences? _prefs;
  EncryptedLocalStore? _vault;
  bool _checkingBudgetAlerts = false;

  AppStore({
    this._keyStore,
    KeyValueStore? storage,
    NotificationService? notifications,
  }) : _storageOverride = storage,
       notifications = notifications ?? NotificationService();

  Ledger? get ledger {
    if (data.ledgers.isEmpty) return null;
    return ledgerById(currentLedgerId) ?? data.ledgers.first;
  }

  String get activeLedgerId => ledger?.id ?? '';
  String get currency => ledger?.currency ?? 'CNY';
  AppSettings get settings => data.settings;

  List<Txn> get allTxns => data.transactions;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final keys = _keyStore ?? FlutterVaultKeyStore(prefs: _prefs!);
    final store = await _openStorage(keys);
    _vault = EncryptedLocalStore(store, keys);
    final syncRaw = await _vault!.readString(_syncStorageKey);
    if (syncRaw != null && syncRaw.isNotEmpty) {
      try {
        syncSettings = SyncSettings.fromJson(
          jsonDecode(syncRaw) as Map<String, dynamic>,
        );
      } catch (e) {
        debugPrint('Failed to load sync settings: $e');
      }
    }
    if (syncSettings.deviceId.isEmpty) {
      syncSettings.deviceId =
          'device_${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
      await _persistSyncSettings();
    }
    final raw = await _vault!.readString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        data = AppData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('Failed to load data: $e');
        data = AppData();
      }
    }
    if (data.ledgers.isEmpty) {
      _seedDefaults(withDemo: true);
    }
    currentLedgerId = settings.defaultLedgerId ?? data.ledgers.first.id;
    if (ledgerById(currentLedgerId) == null) {
      currentLedgerId = data.ledgers.first.id;
    }
    final generated = _materializeRecurring();
    ready = true;
    notifyListeners();
    if (generated > 0 || raw == null) {
      await _persist();
    }
    unawaited(notifications.initialize());
    _maybeNotifyBudgetAlerts();
    unawaited(BackupStore.writeDailyBackupIfAbsent(exportBackupJson()));
  }

  Future<void> _persist() async {
    final watch = Stopwatch()..start();
    final vault = _vault;
    if (vault == null) {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(data.toJson()));
    } else {
      await vault.writeString(_storageKey, jsonEncode(data.toJson()));
    }
    PerfMetrics.instance.lastPersistMs = watch.elapsedMilliseconds;
  }

  /// 供同步客户端在轮换网盘刷新令牌后持久化凭据。
  Future<void> persistSyncSettings() => _persistSyncSettings();

  Future<void> _persistSyncSettings() async {
    final vault = _vault;
    if (vault == null) {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setString(_syncStorageKey, jsonEncode(syncSettings.toJson()));
      return;
    }
    await vault.writeString(_syncStorageKey, jsonEncode(syncSettings.toJson()));
  }

  /// 选择底层物理存储：
  /// - 注入的存储优先（测试用）；
  /// - Web 端使用 SharedPreferences；
  /// - 原生端优先打开 SQLite，若打开失败（如测试环境 path_provider 不可用）
  ///   则回退到 SharedPreferences，保证既有测试夹具行为不变。
  Future<KeyValueStore> _openStorage(VaultKeyStore keys) async {
    final prefs = _prefs!;
    final KeyValueStore store;
    if (_storageOverride != null) {
      store = _storageOverride;
    } else if (kIsWeb) {
      store = SharedPreferencesKeyValueStore(prefs);
    } else {
      KeyValueStore? resolved;
      try {
        resolved = await LocalDatabase.openKeyValueStore();
      } catch (_) {
        resolved = null;
      }
      store = resolved ?? SharedPreferencesKeyValueStore(prefs);
    }
    // 目标不是旧版 SharedPreferences 位置时，才从旧位置迁移数据，避免回环。
    if (store is! SharedPreferencesKeyValueStore) {
      await _migrateLegacyIfNeeded(store, prefs, keys);
    }
    return store;
  }

  /// 把旧版 SharedPreferences 中的加密数据迁移到 SQLite，校验回读成功后清理旧位置。
  Future<void> _migrateLegacyIfNeeded(
    KeyValueStore target,
    SharedPreferences prefs,
    VaultKeyStore keys,
  ) async {
    final legacy = EncryptedLocalStore(
      SharedPreferencesKeyValueStore(prefs),
      keys,
    );
    final migrated = EncryptedLocalStore(target, keys);
    for (final key in const [_storageKey, _syncStorageKey]) {
      final value = await legacy.readString(key);
      if (value == null || value.isEmpty) continue;
      final current = await migrated.readString(key);
      if (current != null && current.isNotEmpty) {
        // 新存储已有数据，不覆盖，仅清理旧位置避免双写。
        await legacy.remove(key);
        continue;
      }
      await migrated.writeString(key, value);
      final check = await migrated.readString(key);
      if (check == value) {
        await legacy.remove(key);
      }
    }
  }

  Future<void> _commit() async {
    notifyListeners();
    _maybeNotifyBudgetAlerts();
    await _persist();
  }

  /// 预算超支系统通知：启动后与每次数据变更后各检查一次。
  /// 同一预算同一月只提醒一次（去重键持久化在 settings 中）。
  void _maybeNotifyBudgetAlerts() {
    if (!ready || !settings.notifyBudget) return;
    if (!notifications.platformSupported) return;
    if (_checkingBudgetAlerts) return;
    _checkingBudgetAlerts = true;
    unawaited(() async {
      try {
        final now = DateTime.now();
        final l10n = L10n(settings.locale);
        final alerts = computeOverBudgetAlerts(
          month: now,
          candidates: [
            for (final b in data.budgets)
              BudgetAlertCandidate(
                budgetId: b.id,
                ledgerId: b.ledgerId,
                categoryId: b.categoryId,
                spent: budgetSpent(b, now),
                amount: b.amount,
              ),
          ],
          sentKeys: settings.budgetAlertsSentKeys.toSet(),
        );
        if (alerts.isEmpty) return;
        for (final a in alerts) {
          final category = a.categoryId == null ? null : categoryById(a.categoryId);
          final scope = a.categoryId == null
              ? l10n.t('budget_total')
              : (category == null
                    ? l10n.t('label_unknown')
                    : l10n.categoryName(category));
          final currency = ledgerById(a.ledgerId)?.currency ?? 'CNY';
          await notifications.showBudgetAlert(
            title: l10n.t('budget_exceeded_title'),
            body: l10n.t('notif_budget_over_body', {
              'scope': scope,
              'spent': l10n.money(a.spent, currency),
              'amount': l10n.money(a.amount, currency),
            }),
            channelName: l10n.t('notif_channel_budget'),
            channelDescription: l10n.t('notif_channel_budget_desc'),
          );
          settings.budgetAlertsSentKeys.add(a.key);
        }
        // 只保留最近的去重键，避免无限增长。
        if (settings.budgetAlertsSentKeys.length > 300) {
          settings.budgetAlertsSentKeys.removeRange(
            0,
            settings.budgetAlertsSentKeys.length - 300,
          );
        }
        await _persist();
      } catch (e) {
        debugPrint('Budget alert check failed: $e');
      } finally {
        _checkingBudgetAlerts = false;
      }
    }());
  }

  Future<void> setNotifyBudget(bool value) async {
    settings.notifyBudget = value;
    await _commit();
  }

  Future<bool> requestNotificationPermission() =>
      notifications.requestPermission();

  // ---------------------------------------------------------------- lookups
  Ledger? ledgerById(String? id) {
    for (final l in data.ledgers) {
      if (l.id == id) return l;
    }
    return null;
  }

  Account? accountById(String? id) {
    for (final a in data.accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  Category? categoryById(String? id) {
    if (id == null) return null;
    for (final c in data.categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  TagItem? tagById(String? id) {
    for (final t in data.tags) {
      if (t.id == id) return t;
    }
    return null;
  }

  List<Account> accountsOf(String ledgerId) =>
      data.accounts.where((a) => a.ledgerId == ledgerId).toList();

  List<Category> topCategories(TxnType type) =>
      data.categories.where((c) => c.type == type && c.isTopLevel).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  List<Category> childCategories(String parentId) =>
      data.categories.where((c) => c.parentId == parentId).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  List<Category> categoriesOf(TxnType type) =>
      data.categories.where((c) => c.type == type).toList();

  Set<String> categorySubtreeIds(String categoryId) {
    final ids = <String>{categoryId};
    for (final c in data.categories) {
      if (c.parentId == categoryId) {
        ids.addAll(categorySubtreeIds(c.id));
      }
    }
    return ids;
  }

  Category? topCategoryOf(String? categoryId) {
    var current = categoryById(categoryId);
    var guard = 0;
    while (current != null && current.parentId != null && guard < 8) {
      current = categoryById(current.parentId);
      guard++;
    }
    return current;
  }

  // ------------------------------------------------------------ ledger CRUD
  Future<void> selectLedger(String id) async {
    if (ledgerById(id) == null) return;
    currentLedgerId = id;
    settings.defaultLedgerId = id;
    await _commit();
  }

  Future<void> addLedger(
    Ledger l, {
    LedgerTemplate template = LedgerTemplate.blank,
    L10n l10n = const L10n('zh'),
  }) async {
    data.ledgers.add(l);
    settings.defaultLedgerId ??= l.id;
    currentLedgerId ??= l.id;
    _applyLedgerTemplate(l, template, l10n);
    await _commit();
  }

  void _applyLedgerTemplate(Ledger ledger, LedgerTemplate template, L10n l10n) {
    switch (template) {
      case LedgerTemplate.blank:
        return;
      case LedgerTemplate.life:
        _addTemplateAccount(
          ledger,
          l10n.t('account_cash'),
          AccountType.cash,
          'cash',
          0xFF10B981,
        );
        _addTemplateAccount(
          ledger,
          l10n.t('account_debit'),
          AccountType.debit,
          'bank',
          0xFF3B82F6,
        );
        _addTemplateAccount(
          ledger,
          l10n.t('account_credit'),
          AccountType.credit,
          'credit_card',
          0xFF8B5CF6,
        );
        _ensureTemplateCategory('cat_food', 'food', 0xFFF97316);
        _ensureTemplateCategory(
          'cat_grocery',
          'grocery',
          0xFF84CC16,
          parentId: 'cat_food',
        );
        _ensureTemplateCategory(
          'cat_takeout',
          'takeout',
          0xFFFB923C,
          parentId: 'cat_food',
        );
        _ensureTemplateCategory('cat_transport', 'transport', 0xFF3B82F6);
        _ensureTemplateCategory(
          'cat_metro',
          'metro',
          0xFF60A5FA,
          parentId: 'cat_transport',
        );
        _ensureTemplateCategory(
          'cat_taxi',
          'taxi',
          0xFF2563EB,
          parentId: 'cat_transport',
        );
        _ensureTemplateCategory('cat_shopping', 'shopping', 0xFFEC4899);
        _ensureTemplateCategory(
          'cat_supermarket',
          'supermarket',
          0xFFF9A8D4,
          parentId: 'cat_shopping',
        );
        _ensureTemplateCategory('cat_housing', 'housing', 0xFF8B5CF6);
        _ensureTemplateCategory(
          'cat_rent',
          'rent',
          0xFFA78BFA,
          parentId: 'cat_housing',
        );
        _ensureTemplateCategory(
          'cat_utilities',
          'utilities',
          0xFF7C3AED,
          parentId: 'cat_housing',
        );
        _ensureTemplateCategory(
          'cat_entertainment',
          'entertainment',
          0xFF06B6D4,
        );
        _ensureTemplateCategory('cat_medical', 'medical', 0xFFEF4444);
        _ensureTemplateCategory('cat_other', 'other', 0xFF64748B);
        _ensureTemplateCategory(
          'cat_salary',
          'salary',
          0xFF10B981,
          type: TxnType.income,
        );
        _ensureTemplateCategory(
          'cat_other_income',
          'other_income',
          0xFF64748B,
          type: TxnType.income,
        );
        break;
      case LedgerTemplate.work:
        _addTemplateAccount(
          ledger,
          l10n.t('preset_work_card'),
          AccountType.debit,
          'bank',
          0xFFF59E0B,
        );
        _addTemplateAccount(
          ledger,
          l10n.t('account_cash'),
          AccountType.cash,
          'cash',
          0xFF10B981,
        );
        _ensureTemplateCategory('cat_work', 'briefcase', 0xFFF59E0B);
        _ensureTemplateCategory(
          'cat_business_travel',
          'travel',
          0xFF3B82F6,
          parentId: 'cat_work',
        );
        _ensureTemplateCategory(
          'cat_office_supplies',
          'receipt',
          0xFF8B5CF6,
          parentId: 'cat_work',
        );
        _ensureTemplateCategory(
          'cat_client_meals',
          'food',
          0xFFF97316,
          parentId: 'cat_work',
        );
        _ensureTemplateCategory(
          'cat_salary',
          'salary',
          0xFF10B981,
          type: TxnType.income,
        );
        _ensureTemplateCategory(
          'cat_bonus',
          'bonus',
          0xFF22C55E,
          type: TxnType.income,
        );
        _ensureTemplateCategory(
          'cat_reimbursement',
          'refund',
          0xFF06B6D4,
          type: TxnType.income,
        );
        break;
      case LedgerTemplate.investment:
        _addTemplateAccount(
          ledger,
          l10n.t('account_investment'),
          AccountType.investment,
          'savings',
          0xFF8B5CF6,
        );
        _addTemplateAccount(
          ledger,
          l10n.t('account_crypto'),
          AccountType.crypto,
          'crypto',
          0xFFF59E0B,
        );
        _ensureTemplateCategory('cat_portfolio_fees', 'receipt', 0xFFEF4444);
        _ensureTemplateCategory(
          'cat_commission',
          'receipt',
          0xFFF97316,
          parentId: 'cat_portfolio_fees',
        );
        _ensureTemplateCategory(
          'cat_custody_fee',
          'savings',
          0xFFF59E0B,
          parentId: 'cat_portfolio_fees',
        );
        _ensureTemplateCategory(
          'cat_investment',
          'investment',
          0xFF14B8A6,
          type: TxnType.income,
        );
        _ensureTemplateCategory(
          'cat_dividends',
          'investment',
          0xFF10B981,
          parentId: 'cat_investment',
          type: TxnType.income,
        );
        _ensureTemplateCategory(
          'cat_interest',
          'savings',
          0xFF22C55E,
          parentId: 'cat_investment',
          type: TxnType.income,
        );
        _ensureTemplateCategory(
          'cat_capital_gains',
          'investment',
          0xFF84CC16,
          parentId: 'cat_investment',
          type: TxnType.income,
        );
        break;
    }
  }

  void _addTemplateAccount(
    Ledger ledger,
    String name,
    AccountType type,
    String iconKey,
    int colorValue,
  ) {
    data.accounts.add(
      Account(
        id: newId('acc_'),
        ledgerId: ledger.id,
        name: name,
        type: type,
        iconKey: iconKey,
        colorValue: colorValue,
      ),
    );
  }

  void _ensureTemplateCategory(
    String id,
    String iconKey,
    int colorValue, {
    String? parentId,
    TxnType type = TxnType.expense,
  }) {
    final exists = data.categories.any(
      (c) => c.nameKey == id && c.type == type,
    );
    if (exists) return;
    data.categories.add(
      Category(
        id: id,
        parentId: parentId,
        name: id,
        nameKey: id,
        type: type,
        iconKey: iconKey,
        colorValue: colorValue,
      ),
    );
  }

  Future<void> updateLedger(Ledger l) async {
    final index = data.ledgers.indexWhere((e) => e.id == l.id);
    if (index >= 0) data.ledgers[index] = l;
    await _commit();
  }

  Future<bool> deleteLedger(String id) async {
    if (data.ledgers.length <= 1) return false;
    data.ledgers.removeWhere((e) => e.id == id);
    data.accounts.removeWhere((e) => e.ledgerId == id);
    data.transactions.removeWhere((e) => e.ledgerId == id);
    data.budgets.removeWhere((e) => e.ledgerId == id);
    data.rules.removeWhere((e) => e.ledgerId == id);
    if (currentLedgerId == id) currentLedgerId = data.ledgers.first.id;
    if (settings.defaultLedgerId == id) {
      settings.defaultLedgerId = data.ledgers.first.id;
    }
    await _commit();
    return true;
  }

  // ----------------------------------------------------------- account CRUD
  double accountBalance(Account account) {
    var balance = account.initialBalance;
    for (final t in data.transactions) {
      if (t.type == TxnType.transfer) {
        if (t.accountId == account.id) balance -= t.amount;
        if (t.toAccountId == account.id) balance += t.toAmount ?? t.amount;
      } else if (t.accountId == account.id) {
        balance += t.type == TxnType.income ? t.amount : -t.amount;
      }
    }
    return balance;
  }

  double netAssets(String ledgerId) {
    var total = 0.0;
    for (final a in accountsOf(ledgerId)) {
      total += accountBalance(a);
    }
    return total;
  }

  Future<void> addAccount(Account a) async {
    data.accounts.add(a);
    await _commit();
  }

  Future<void> updateAccount(Account a) async {
    final index = data.accounts.indexWhere((e) => e.id == a.id);
    if (index >= 0) data.accounts[index] = a;
    await _commit();
  }

  Future<void> deleteAccount(String id) async {
    data.accounts.removeWhere((e) => e.id == id);
    data.transactions.removeWhere(
      (t) => t.accountId == id || t.toAccountId == id,
    );
    await _commit();
  }

  // ---------------------------------------------------------- category CRUD
  Future<void> addCategory(Category c) async {
    data.categories.add(c);
    await _commit();
  }

  Future<void> updateCategory(Category c) async {
    final index = data.categories.indexWhere((e) => e.id == c.id);
    if (index >= 0) data.categories[index] = c;
    await _commit();
  }

  Future<void> deleteCategory(String id) async {
    final ids = categorySubtreeIds(id);
    data.categories.removeWhere((e) => ids.contains(e.id));
    for (final t in data.transactions) {
      if (ids.contains(t.categoryId)) t.categoryId = null;
    }
    data.budgets.removeWhere((b) => ids.contains(b.categoryId));
    for (final r in data.rules) {
      if (ids.contains(r.categoryId)) r.categoryId = null;
    }
    await _commit();
  }

  // --------------------------------------------------------------- tag CRUD
  Future<void> addTag(TagItem t) async {
    data.tags.add(t);
    await _commit();
  }

  Future<void> updateTag(TagItem t) async {
    final index = data.tags.indexWhere((e) => e.id == t.id);
    if (index >= 0) data.tags[index] = t;
    await _commit();
  }

  Future<void> deleteTag(String id) async {
    data.tags.removeWhere((e) => e.id == id);
    for (final t in data.transactions) {
      t.tagIds.remove(id);
    }
    await _commit();
  }

  // -------------------------------------------------------- transaction CRUD
  Future<void> addTxn(Txn t) async {
    data.transactions.add(t);
    await _commit();
  }

  Future<void> updateTxn(Txn t) async {
    t.updatedAt = DateTime.now();
    final index = data.transactions.indexWhere((e) => e.id == t.id);
    if (index >= 0) {
      data.transactions[index] = t;
    } else {
      data.transactions.add(t);
    }
    await _commit();
  }

  Future<void> deleteTxn(String id) async {
    data.transactions.removeWhere((e) => e.id == id);
    await _commit();
  }

  List<Txn> queryTxns({
    String? ledgerId,
    DateTime? month,
    TxnType? type,
    String? accountId,
    String? categoryId,
    Set<String>? tagIds,
    String query = '',
  }) {
    final needle = query.trim().toLowerCase();
    final catIds = categoryId == null ? null : categorySubtreeIds(categoryId);
    final list =
        data.transactions.where((t) {
          if (ledgerId != null && t.ledgerId != ledgerId) return false;
          if (month != null && !sameMonth(t.date, month)) return false;
          if (type != null && t.type != type) return false;
          if (accountId != null &&
              t.accountId != accountId &&
              t.toAccountId != accountId) {
            return false;
          }
          if (catIds != null && !catIds.contains(t.categoryId)) return false;
          if (tagIds != null &&
              tagIds.isNotEmpty &&
              !t.tagIds.any(tagIds.contains)) {
            return false;
          }
          if (needle.isNotEmpty) {
            final cat = categoryById(t.categoryId);
            final account = accountById(t.accountId);
            final haystack = [
              t.note,
              cat?.name ?? '',
              cat?.nameKey ?? '',
              account?.name ?? '',
              ...t.tagIds.map((id) => tagById(id)?.name ?? ''),
            ].join(' ').toLowerCase();
            if (!haystack.contains(needle)) return false;
          }
          return true;
        }).toList()..sort((a, b) {
          final byDate = b.date.compareTo(a.date);
          return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
        });
    return list;
  }

  // ------------------------------------------------------------------ stats
  ({double income, double expense}) monthTotals(
    DateTime month, {
    String? ledgerId,
  }) {
    final id = ledgerId ?? activeLedgerId;
    var income = 0.0;
    var expense = 0.0;
    for (final t in data.transactions) {
      if (t.ledgerId != id || !sameMonth(t.date, month)) continue;
      if (t.type == TxnType.income) income += t.amount;
      if (t.type == TxnType.expense) expense += t.amount;
    }
    return (income: income, expense: expense);
  }

  ({double income, double expense}) rangeTotals(
    DateTime from,
    DateTime to, {
    String? ledgerId,
  }) {
    final id = ledgerId ?? activeLedgerId;
    var income = 0.0;
    var expense = 0.0;
    for (final t in data.transactions) {
      if (t.ledgerId != id) continue;
      if (t.date.isBefore(from) || t.date.isAfter(to)) continue;
      if (t.type == TxnType.income) income += t.amount;
      if (t.type == TxnType.expense) expense += t.amount;
    }
    return (income: income, expense: expense);
  }

  Map<String, double> expenseByTopCategory(DateTime month, {String? ledgerId}) {
    final id = ledgerId ?? activeLedgerId;
    final map = <String, double>{};
    for (final t in data.transactions) {
      if (t.ledgerId != id ||
          t.type != TxnType.expense ||
          !sameMonth(t.date, month)) {
        continue;
      }
      final top = topCategoryOf(t.categoryId);
      final key = top?.id ?? 'uncategorized';
      map[key] = (map[key] ?? 0) + t.amount;
    }
    return map;
  }

  Map<String, double> incomeByTopCategory(DateTime month, {String? ledgerId}) {
    final id = ledgerId ?? activeLedgerId;
    final map = <String, double>{};
    for (final t in data.transactions) {
      if (t.ledgerId != id ||
          t.type != TxnType.income ||
          !sameMonth(t.date, month)) {
        continue;
      }
      final top = topCategoryOf(t.categoryId);
      final key = top?.id ?? 'uncategorized';
      map[key] = (map[key] ?? 0) + t.amount;
    }
    return map;
  }

  List<({DateTime month, double income, double expense})> monthlySeries({
    int monthsBack = 5,
    DateTime? anchor,
    String? ledgerId,
  }) {
    final base = anchor ?? DateTime.now();
    final list = <({DateTime month, double income, double expense})>[];
    for (var i = monthsBack; i >= 0; i--) {
      final m = addMonths(DateTime(base.year, base.month), -i);
      final totals = monthTotals(m, ledgerId: ledgerId);
      list.add((month: m, income: totals.income, expense: totals.expense));
    }
    return list;
  }

  List<double> dailyExpenses(DateTime month, {String? ledgerId}) {
    final id = ledgerId ?? activeLedgerId;
    final days = daysInMonth(month);
    final result = List<double>.filled(days, 0);
    for (final t in data.transactions) {
      if (t.ledgerId != id ||
          t.type != TxnType.expense ||
          !sameMonth(t.date, month)) {
        continue;
      }
      final index = t.date.day - 1;
      if (index >= 0 && index < days) result[index] += t.amount;
    }
    return result;
  }

  Map<String, double> tagTotals(DateTime month, {String? ledgerId}) {
    final id = ledgerId ?? activeLedgerId;
    final map = <String, double>{};
    for (final t in data.transactions) {
      if (t.ledgerId != id ||
          t.type != TxnType.expense ||
          !sameMonth(t.date, month)) {
        continue;
      }
      for (final tag in t.tagIds) {
        map[tag] = (map[tag] ?? 0) + t.amount;
      }
    }
    return map;
  }

  // --------------------------------------------------------------- budgets
  List<Budget> budgetsOf(String ledgerId) =>
      data.budgets.where((b) => b.ledgerId == ledgerId).toList();

  Budget? totalBudget(String ledgerId) {
    for (final b in data.budgets) {
      if (b.ledgerId == ledgerId && b.categoryId == null) return b;
    }
    return null;
  }

  double budgetSpent(Budget budget, DateTime month) {
    if (budget.categoryId == null) {
      return monthTotals(month, ledgerId: budget.ledgerId).expense;
    }
    final ids = categorySubtreeIds(budget.categoryId!);
    var total = 0.0;
    for (final t in data.transactions) {
      if (t.ledgerId == budget.ledgerId &&
          t.type == TxnType.expense &&
          ids.contains(t.categoryId) &&
          sameMonth(t.date, month)) {
        total += t.amount;
      }
    }
    return total;
  }

  Future<void> upsertBudget({
    required String ledgerId,
    String? categoryId,
    required double amount,
  }) async {
    final existing = data.budgets.where(
      (b) => b.ledgerId == ledgerId && b.categoryId == categoryId,
    );
    if (existing.isNotEmpty) {
      existing.first.amount = amount;
    } else {
      data.budgets.add(
        Budget(
          id: newId('budget_'),
          ledgerId: ledgerId,
          categoryId: categoryId,
          amount: amount,
        ),
      );
    }
    await _commit();
  }

  Future<void> deleteBudget(String id) async {
    data.budgets.removeWhere((e) => e.id == id);
    await _commit();
  }

  // -------------------------------------------------------------- recurring
  DateTime nextRunDate(RecurringRule rule) {
    var next = rule.lastRunDate == null
        ? startOfDay(rule.startDate)
        : _advance(startOfDay(rule.lastRunDate!), rule.frequency);
    final today = startOfDay(DateTime.now());
    var guard = 0;
    while (next.isBefore(today) && guard < 1000) {
      next = _advance(next, rule.frequency);
      guard++;
    }
    return next;
  }

  DateTime _advance(DateTime date, Frequency f) {
    switch (f) {
      case Frequency.daily:
        return DateTime(date.year, date.month, date.day + 1);
      case Frequency.weekly:
        return DateTime(date.year, date.month, date.day + 7);
      case Frequency.monthly:
        return DateTime(date.year, date.month + 1, date.day);
      case Frequency.yearly:
        return DateTime(date.year + 1, date.month, date.day);
    }
  }

  int _materializeRecurring() {
    var generated = 0;
    final today = startOfDay(DateTime.now());
    for (final rule in data.rules) {
      if (!rule.enabled) continue;
      if (accountById(rule.accountId) == null) continue;
      var cursor = rule.lastRunDate == null
          ? startOfDay(rule.startDate)
          : _advance(startOfDay(rule.lastRunDate!), rule.frequency);
      var guard = 0;
      while (!cursor.isAfter(today) && guard < 400) {
        data.transactions.add(
          Txn(
            id: newId('txn_'),
            ledgerId: rule.ledgerId,
            accountId: rule.accountId,
            type: rule.type,
            amount: rule.amount,
            categoryId: rule.categoryId,
            toAccountId: rule.toAccountId,
            toAmount: rule.toAmount,
            date: DateTime(cursor.year, cursor.month, cursor.day, 9),
            note: rule.note,
            tagIds: List<String>.from(rule.tagIds),
            recurringId: rule.id,
          ),
        );
        rule.lastRunDate = cursor;
        cursor = _advance(cursor, rule.frequency);
        generated++;
        guard++;
      }
    }
    return generated;
  }

  Future<void> addRule(RecurringRule rule) async {
    data.rules.add(rule);
    _materializeRecurring();
    await _commit();
  }

  Future<void> updateRule(RecurringRule rule) async {
    final index = data.rules.indexWhere((e) => e.id == rule.id);
    if (index >= 0) data.rules[index] = rule;
    _materializeRecurring();
    await _commit();
  }

  Future<void> deleteRule(String id) async {
    data.rules.removeWhere((e) => e.id == id);
    await _commit();
  }

  // --------------------------------------------------------------- settings
  Future<void> updateSettings(void Function(AppSettings s) updater) async {
    updater(settings);
    await _commit();
  }

  Future<void> updateSyncSettings(void Function(SyncSettings s) updater) async {
    final oldProvider = syncSettings.provider;
    final oldEndpoint = syncSettings.endpoint;
    final oldRemotePath = syncSettings.remotePath;
    updater(syncSettings);
    if (syncSettings.provider != oldProvider ||
        syncSettings.endpoint != oldEndpoint ||
        syncSettings.remotePath != oldRemotePath) {
      // 切换远端后不能复用旧游标，否则会跳过新账本的历史变更。
      syncSettings.lastChangeSeq = 0;
      syncSettings.syncBaseline = null;
      syncSettings.recordClocks.clear();
      syncSettings.lastSyncAt = null;
      syncSettings.lastRemoteUpdatedAt = null;
    }
    notifyListeners();
    await _persistSyncSettings();
  }

  Future<void> markSynced(DateTime remoteUpdatedAt) async {
    syncSettings.lastSyncAt = DateTime.now().toUtc().toIso8601String();
    syncSettings.lastRemoteUpdatedAt = remoteUpdatedAt
        .toUtc()
        .toIso8601String();
    notifyListeners();
    await _persistSyncSettings();
  }

  // ------------------------------------------------------ incremental sync
  /// 计算本地相对上次同步基线的变更，并记录逐记录时间戳用于冲突解决。
  List<SyncOp> pendingSyncOps({DateTime? now}) {
    final baselineRaw = syncSettings.syncBaseline;
    Map<String, dynamic>? baseline;
    if (baselineRaw != null && baselineRaw.isNotEmpty) {
      try {
        baseline = jsonDecode(baselineRaw) as Map<String, dynamic>;
      } catch (_) {
        baseline = null;
      }
    }
    final ops = SyncChangeEngine.diff(
      baseline: baseline,
      current: data.toJson(),
      now: now ?? DateTime.now().toUtc(),
      deviceId: syncSettings.deviceId,
    );
    for (final op in ops) {
      syncSettings.recordClocks[op.key] = op.updatedAt
          .toUtc()
          .toIso8601String();
    }
    return ops;
  }

  /// 应用远端变更，仅接受不旧于本地记录时间戳的操作。
  Future<int> applySyncOps(Iterable<SyncOp> ops) async {
    final applied = SyncChangeEngine.apply(
      data,
      ops,
      syncSettings.recordClocks,
    );
    if (applied > 0) await _commit();
    return applied;
  }

  /// 同步完成后推进游标并刷新基线，避免重复上传相同数据。
  Future<void> markChangesSynced(int seq) async {
    syncSettings.lastChangeSeq = seq;
    syncSettings.syncBaseline = jsonEncode(data.toJson());
    await markSynced(DateTime.now().toUtc());
  }

  Future<void> setLocale(String locale) async {
    settings.locale = locale;
    await _commit();
  }

  Future<void> setThemeMode(String mode) async {
    settings.themeMode = mode;
    await _commit();
  }

  Future<void> setThemeColor(int color) async {
    settings.themeColor = color;
    await _commit();
  }

  Future<void> toggleHideAmounts() async {
    settings.hideAmounts = !settings.hideAmounts;
    await _commit();
  }

  // ----------------------------------------------------------------- import
  Future<void> importTransactions(List<Txn> txns) async {
    data.transactions.addAll(txns);
    await _commit();
  }

  String exportBackupJson() =>
      const JsonEncoder.withIndent('  ').convert(data.toJson());

  String exportSyncSnapshot({DateTime? updatedAt}) => SyncSnapshotCodec.encode(
    data.toJson(),
    deviceId: syncSettings.deviceId,
    updatedAt: updatedAt,
    pretty: true,
  );

  Future<void> importSyncSnapshot(String raw) async {
    final imported = SyncSnapshotCodec.decodeData(raw);
    await importBackupJson(jsonEncode(imported), preserveLocalSettings: true);
  }

  Future<void> importBackupJson(
    String raw, {
    bool preserveLocalSettings = false,
  }) async {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid backup file');
    }
    final imported = AppData.fromJson(decoded);
    if (imported.ledgers.isEmpty) {
      throw const FormatException('Backup contains no ledgers');
    }
    final localSettings = data.settings;
    data = imported;
    if (preserveLocalSettings) data.settings = localSettings;
    currentLedgerId = imported.ledgers.first.id;
    if (ledgerById(settings.defaultLedgerId) == null) {
      settings.defaultLedgerId = currentLedgerId;
    }
    await _commit();
  }

  Future<void> clearAllData() async {
    _seedDefaults(withDemo: false);
    currentLedgerId = data.ledgers.first.id;
    await _commit();
  }

  Future<void> loadDemoData() async {
    _seedDemoTransactions();
    _seedDemoBudgets();
    _seedDemoRules();
    _materializeRecurring();
    await _commit();
  }

  // ------------------------------------------------------------------ seed
  void _seedDefaults({required bool withDemo}) {
    final now = DateTime.now();
    data = AppData();

    final life = Ledger(
      id: 'ledger_life',
      name: '生活账本',
      currency: 'CNY',
      colorValue: 0xFF0E9F87,
      iconKey: 'wallet',
      createdAt: now,
    );
    final work = Ledger(
      id: 'ledger_work',
      name: '工作账本',
      currency: 'CNY',
      colorValue: 0xFF3B82F6,
      iconKey: 'briefcase',
      createdAt: now,
    );
    data.ledgers = [life, work];
    data.settings = AppSettings(defaultLedgerId: life.id);
    currentLedgerId = life.id;

    data.accounts = [
      Account(
        id: 'acc_cash',
        ledgerId: life.id,
        name: '现金钱包',
        type: AccountType.cash,
        initialBalance: 800,
        iconKey: 'cash',
        colorValue: 0xFF10B981,
      ),
      Account(
        id: 'acc_debit',
        ledgerId: life.id,
        name: '招商银行储蓄卡',
        type: AccountType.debit,
        initialBalance: 18600,
        iconKey: 'bank',
        colorValue: 0xFF3B82F6,
      ),
      Account(
        id: 'acc_credit',
        ledgerId: life.id,
        name: '信用卡',
        type: AccountType.credit,
        initialBalance: 0,
        iconKey: 'credit_card',
        colorValue: 0xFF8B5CF6,
      ),
      Account(
        id: 'acc_work',
        ledgerId: work.id,
        name: '公司报销卡',
        type: AccountType.debit,
        initialBalance: 5000,
        iconKey: 'bank',
        colorValue: 0xFFF59E0B,
      ),
    ];

    data.categories = <Category>[];
    _addCategory('cat_food', 'food', 0xFFF97316, [
      ('cat_breakfast', 'breakfast', 0xFFFBBF24),
      ('cat_lunch', 'lunch', 0xFFF59E0B),
      ('cat_dinner', 'dinner', 0xFFF97316),
      ('cat_takeout', 'takeout', 0xFFFB923C),
      ('cat_coffee', 'coffee', 0xFFB45309),
      ('cat_grocery', 'grocery', 0xFF84CC16),
    ]);
    _addCategory('cat_transport', 'transport', 0xFF3B82F6, [
      ('cat_metro', 'metro', 0xFF60A5FA),
      ('cat_taxi', 'taxi', 0xFF2563EB),
      ('cat_fuel', 'fuel', 0xFF1D4ED8),
      ('cat_parking', 'parking', 0xFF38BDF8),
    ]);
    _addCategory('cat_shopping', 'shopping', 0xFFEC4899, [
      ('cat_daily', 'daily', 0xFFF472B6),
      ('cat_clothes', 'clothes', 0xFFDB2777),
      ('cat_digital', 'digital', 0xFFBE185D),
      ('cat_supermarket', 'supermarket', 0xFFF9A8D4),
    ]);
    _addCategory('cat_housing', 'housing', 0xFF8B5CF6, [
      ('cat_rent', 'rent', 0xFFA78BFA),
      ('cat_utilities', 'utilities', 0xFF7C3AED),
      ('cat_property', 'property', 0xFF6D28D9),
      ('cat_furniture', 'furniture', 0xFFC4B5FD),
    ]);
    _addCategory('cat_entertainment', 'entertainment', 0xFF06B6D4, [
      ('cat_movies', 'movies', 0xFF22D3EE),
      ('cat_games', 'games', 0xFF0891B2),
      ('cat_travel', 'travel', 0xFF0E7490),
      ('cat_fitness', 'fitness', 0xFF67E8F9),
    ]);
    _addCategory('cat_medical', 'medical', 0xFFEF4444, [
      ('cat_medicine', 'medicine', 0xFFF87171),
      ('cat_clinic', 'clinic', 0xFFDC2626),
      ('cat_checkup', 'checkup', 0xFFB91C1C),
    ]);
    _addCategory('cat_education', 'education', 0xFF6366F1, [
      ('cat_books', 'books', 0xFF818CF8),
      ('cat_courses', 'courses', 0xFF4F46E5),
    ]);
    _addCategory('cat_social', 'social', 0xFFF43F5E, [
      ('cat_redpacket', 'redpacket', 0xFFFB7185),
      ('cat_gift', 'gift', 0xFFE11D48),
    ]);
    _addCategory('cat_other', 'other', 0xFF64748B, []);

    _addCategory('cat_salary', 'salary', 0xFF10B981, [], type: TxnType.income);
    _addCategory('cat_bonus', 'bonus', 0xFF22C55E, [], type: TxnType.income);
    _addCategory(
      'cat_sidejob',
      'sidejob',
      0xFF84CC16,
      [],
      type: TxnType.income,
    );
    _addCategory(
      'cat_investment',
      'investment',
      0xFF14B8A6,
      [],
      type: TxnType.income,
    );
    _addCategory('cat_refund', 'refund', 0xFF06B6D4, [], type: TxnType.income);
    _addCategory(
      'cat_other_income',
      'other_income',
      0xFF64748B,
      [],
      type: TxnType.income,
    );

    data.tags = [
      TagItem(id: 'tag_essential', name: '必要支出', colorValue: 0xFF0E9F87),
      TagItem(id: 'tag_optimize', name: '可优化', colorValue: 0xFFF59E0B),
      TagItem(id: 'tag_reimburse', name: '可报销', colorValue: 0xFF3B82F6),
      TagItem(id: 'tag_family', name: '家庭', colorValue: 0xFFEC4899),
    ];

    if (withDemo) {
      _seedDemoTransactions();
      _seedDemoBudgets();
      _seedDemoRules();
    }
  }

  void _addCategory(
    String id,
    String iconKey,
    int color,
    List<(String, String, int)> children, {
    TxnType type = TxnType.expense,
  }) {
    final nameKey = 'cat_${id.substring(4)}';
    data.categories.add(
      Category(
        id: id,
        name: nameKey,
        nameKey: nameKey,
        type: type,
        iconKey: iconKey,
        colorValue: color,
      ),
    );
    for (final child in children) {
      final childKey = 'cat_${child.$1.substring(4)}';
      data.categories.add(
        Category(
          id: child.$1,
          parentId: id,
          name: childKey,
          nameKey: childKey,
          type: type,
          iconKey: child.$2,
          colorValue: child.$3,
        ),
      );
    }
  }

  void _seedDemoBudgets() {
    data.budgets = [
      Budget(id: 'budget_total', ledgerId: 'ledger_life', amount: 6000),
      Budget(
        id: 'budget_food',
        ledgerId: 'ledger_life',
        categoryId: 'cat_food',
        amount: 1500,
      ),
      Budget(
        id: 'budget_transport',
        ledgerId: 'ledger_life',
        categoryId: 'cat_transport',
        amount: 500,
      ),
      Budget(
        id: 'budget_shopping',
        ledgerId: 'ledger_life',
        categoryId: 'cat_shopping',
        amount: 1000,
      ),
      Budget(
        id: 'budget_entertainment',
        ledgerId: 'ledger_life',
        categoryId: 'cat_entertainment',
        amount: 600,
      ),
    ];
  }

  void _seedDemoRules() {
    final now = DateTime.now();
    data.rules = [
      RecurringRule(
        id: 'rule_rent',
        ledgerId: 'ledger_life',
        accountId: 'acc_debit',
        type: TxnType.expense,
        amount: 3200,
        categoryId: 'cat_rent',
        note: '房租',
        tagIds: const ['tag_essential'],
        frequency: Frequency.monthly,
        startDate: DateTime(now.year, now.month - 5, 5),
        lastRunDate: DateTime(now.year, now.month, 5),
      ),
      RecurringRule(
        id: 'rule_salary',
        ledgerId: 'ledger_life',
        accountId: 'acc_debit',
        type: TxnType.income,
        amount: 18000,
        categoryId: 'cat_salary',
        note: '月薪',
        frequency: Frequency.monthly,
        startDate: DateTime(now.year, now.month - 5, 10),
        lastRunDate: DateTime(now.year, now.month, 10),
      ),
    ];
  }

  void _seedDemoTransactions() {
    final now = DateTime.now();
    final random = Random(20261119);
    final txns = <Txn>[];

    Txn addTxn({
      required DateTime date,
      required TxnType type,
      required double amount,
      required String accountId,
      String? categoryId,
      String note = '',
      int hour = 12,
      List<String> tagIds = const [],
    }) {
      final t = Txn(
        id: newId('demo_'),
        ledgerId: 'ledger_life',
        accountId: accountId,
        type: type,
        amount: amount,
        categoryId: categoryId,
        date: DateTime(date.year, date.month, date.day, hour),
        note: note,
        tagIds: List<String>.from(tagIds),
        createdAt: DateTime(date.year, date.month, date.day, hour),
      );
      txns.add(t);
      return t;
    }

    for (var back = 5; back >= 0; back--) {
      final month = DateTime(now.year, now.month - back);
      final lastDay = back == 0 ? now.day : daysInMonth(month);
      final monthTag = DateTime(month.year, month.month, 1);

      if (lastDay >= 5) {
        addTxn(
          date: DateTime(month.year, month.month, 5),
          type: TxnType.expense,
          amount: 3200,
          accountId: 'acc_debit',
          categoryId: 'cat_rent',
          note: '房租',
          hour: 9,
          tagIds: const ['tag_essential'],
        );
      }
      if (lastDay >= 8) {
        addTxn(
          date: DateTime(month.year, month.month, 8),
          type: TxnType.expense,
          amount: 160 + random.nextInt(120).toDouble(),
          accountId: 'acc_debit',
          categoryId: 'cat_utilities',
          note: '水电燃气',
          hour: 20,
        );
      }
      if (lastDay >= 10) {
        addTxn(
          date: DateTime(month.year, month.month, 10),
          type: TxnType.income,
          amount: 18000,
          accountId: 'acc_debit',
          categoryId: 'cat_salary',
          note: '月薪',
          hour: 10,
        );
      }
      if (back == 2 && lastDay >= 15) {
        addTxn(
          date: DateTime(month.year, month.month, 15),
          type: TxnType.income,
          amount: 2400,
          accountId: 'acc_debit',
          categoryId: 'cat_bonus',
          note: '季度奖金',
          hour: 15,
        );
      }

      final patterns =
          <({String? cat, String note, double min, double max, String acc})>[
            (
              cat: 'cat_lunch',
              note: '公司楼下午餐',
              min: 22,
              max: 48,
              acc: 'acc_credit',
            ),
            (
              cat: 'cat_dinner',
              note: '晚餐',
              min: 35,
              max: 120,
              acc: 'acc_credit',
            ),
            (
              cat: 'cat_breakfast',
              note: '早餐',
              min: 8,
              max: 22,
              acc: 'acc_cash',
            ),
            (
              cat: 'cat_coffee',
              note: '咖啡',
              min: 18,
              max: 38,
              acc: 'acc_credit',
            ),
            (
              cat: 'cat_takeout',
              note: '外卖',
              min: 25,
              max: 68,
              acc: 'acc_credit',
            ),
            (
              cat: 'cat_grocery',
              note: '买菜',
              min: 30,
              max: 110,
              acc: 'acc_debit',
            ),
            (cat: 'cat_metro', note: '地铁通勤', min: 4, max: 12, acc: 'acc_debit'),
            (cat: 'cat_taxi', note: '打车', min: 18, max: 60, acc: 'acc_credit'),
            (
              cat: 'cat_supermarket',
              note: '超市采购',
              min: 40,
              max: 220,
              acc: 'acc_debit',
            ),
            (
              cat: 'cat_daily',
              note: '日用百货',
              min: 15,
              max: 90,
              acc: 'acc_credit',
            ),
            (
              cat: 'cat_movies',
              note: '电影票',
              min: 35,
              max: 80,
              acc: 'acc_credit',
            ),
            (
              cat: 'cat_clothes',
              note: '衣服',
              min: 99,
              max: 460,
              acc: 'acc_credit',
            ),
            (cat: 'cat_books', note: '买书', min: 32, max: 128, acc: 'acc_debit'),
            (
              cat: 'cat_medicine',
              note: '药品',
              min: 20,
              max: 120,
              acc: 'acc_cash',
            ),
            (
              cat: 'cat_fitness',
              note: '健身',
              min: 30,
              max: 90,
              acc: 'acc_debit',
            ),
            (
              cat: 'cat_games',
              note: '游戏充值',
              min: 30,
              max: 128,
              acc: 'acc_credit',
            ),
          ];

      for (var day = 1; day <= lastDay; day++) {
        final date = DateTime(month.year, month.month, day);
        final count = day % 7 == 0 ? 0 : (random.nextDouble() < 0.78 ? 1 : 0);
        for (var i = 0; i < count; i++) {
          final p = patterns[random.nextInt(patterns.length)];
          final amount = (p.min + random.nextDouble() * (p.max - p.min));
          addTxn(
            date: date,
            type: TxnType.expense,
            amount: double.parse(amount.toStringAsFixed(2)),
            accountId: p.acc,
            categoryId: p.cat,
            note: p.note,
            hour: 8 + random.nextInt(13),
          );
        }
        if (random.nextDouble() < 0.08) {
          addTxn(
            date: date,
            type: TxnType.expense,
            amount: double.parse(
              (60 + random.nextDouble() * 260).toStringAsFixed(2),
            ),
            accountId: 'acc_debit',
            categoryId: 'cat_shopping',
            note: '网购',
            hour: 21,
          );
        }
      }

      if (back == 1) {
        addTxn(
          date: DateTime(month.year, month.month, 20),
          type: TxnType.income,
          amount: 1200,
          accountId: 'acc_debit',
          categoryId: 'cat_sidejob',
          note: '副业设计费',
          hour: 16,
        );
      }
      if (monthTag.month == 1) {
        addTxn(
          date: DateTime(month.year, 1, 2),
          type: TxnType.expense,
          amount: 380,
          accountId: 'acc_debit',
          categoryId: 'cat_travel',
          note: '新年短途旅行',
          hour: 11,
        );
      }
    }

    for (final t in txns.where(
      (t) => t.date.isAfter(DateTime(now.year, now.month, now.day, 23, 59)),
    )) {
      t.date = DateTime(now.year, now.month, now.day, 12);
    }
    data.transactions.addAll(txns);
  }
}
