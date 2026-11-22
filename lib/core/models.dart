import 'dart:math';

/// 交易类型：支出 / 收入 / 转账
enum TxnType { expense, income, transfer }

/// 账户类型
enum AccountType { cash, debit, credit, investment, crypto }

/// 新建账本时可用的初始化模板
enum LedgerTemplate { blank, life, work, investment }

/// 周期类型
enum Frequency { daily, weekly, monthly, yearly }

String newId([String prefix = '']) {
  final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  // 上限取 2^31 以内：dart2js 的 JS Random.nextInt 对 1<<32 会抛 RangeError，
  // 曾导致 Web 端启动即黑屏（seed 数据生成 ID 时崩溃）。
  final rand = Random().nextInt(0x3FFFFFFF).toRadixString(36);
  return '$prefix$ts$rand';
}

T _enumByName<T extends Enum>(List<T> values, String? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

class Ledger {
  final String id;
  String name;
  String currency;
  String iconKey;
  int colorValue;
  final DateTime createdAt;

  Ledger({
    required this.id,
    required this.name,
    this.currency = 'CNY',
    this.iconKey = 'wallet',
    this.colorValue = 0xFF0E9F87,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'currency': currency,
    'iconKey': iconKey,
    'colorValue': colorValue,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Ledger.fromJson(Map<String, dynamic> j) => Ledger(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    currency: j['currency'] as String? ?? 'CNY',
    iconKey: j['iconKey'] as String? ?? 'wallet',
    colorValue: (j['colorValue'] as num?)?.toInt() ?? 0xFF0E9F87,
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
  );
}

class Account {
  final String id;
  final String ledgerId;
  String name;
  AccountType type;
  double initialBalance;
  String iconKey;
  int colorValue;
  final DateTime createdAt;

  Account({
    required this.id,
    required this.ledgerId,
    required this.name,
    this.type = AccountType.debit,
    this.initialBalance = 0,
    this.iconKey = 'bank',
    this.colorValue = 0xFF3B82F6,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'ledgerId': ledgerId,
    'name': name,
    'type': type.name,
    'initialBalance': initialBalance,
    'iconKey': iconKey,
    'colorValue': colorValue,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Account.fromJson(Map<String, dynamic> j) => Account(
    id: j['id'] as String,
    ledgerId: j['ledgerId'] as String,
    name: j['name'] as String? ?? '',
    type: _enumByName(
      AccountType.values,
      j['type'] as String?,
      AccountType.debit,
    ),
    initialBalance: (j['initialBalance'] as num?)?.toDouble() ?? 0,
    iconKey: j['iconKey'] as String? ?? 'bank',
    colorValue: (j['colorValue'] as num?)?.toInt() ?? 0xFF3B82F6,
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
  );
}

/// 分类：parentId 为空表示一级分类；type 区分支出/收入分类
class Category {
  final String id;
  String? parentId;
  String name;
  String? nameKey;
  TxnType type;
  String iconKey;
  int colorValue;
  final DateTime createdAt;

  Category({
    required this.id,
    required this.name,
    this.parentId,
    this.nameKey,
    this.type = TxnType.expense,
    this.iconKey = 'more',
    this.colorValue = 0xFF64748B,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isTopLevel => parentId == null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'parentId': parentId,
    'name': name,
    'nameKey': nameKey,
    'type': type.name,
    'iconKey': iconKey,
    'colorValue': colorValue,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Category.fromJson(Map<String, dynamic> j) => Category(
    id: j['id'] as String,
    parentId: j['parentId'] as String?,
    name: j['name'] as String? ?? '',
    nameKey: j['nameKey'] as String?,
    type: _enumByName(TxnType.values, j['type'] as String?, TxnType.expense),
    iconKey: j['iconKey'] as String? ?? 'more',
    colorValue: (j['colorValue'] as num?)?.toInt() ?? 0xFF64748B,
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
  );
}

class TagItem {
  final String id;
  String name;
  int colorValue;
  final DateTime createdAt;

  TagItem({
    required this.id,
    required this.name,
    this.colorValue = 0xFF0E9F87,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'colorValue': colorValue,
    'createdAt': createdAt.toIso8601String(),
  };

  factory TagItem.fromJson(Map<String, dynamic> j) => TagItem(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    colorValue: (j['colorValue'] as num?)?.toInt() ?? 0xFF0E9F87,
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
  );
}

class Txn {
  final String id;
  final String ledgerId;
  String accountId;
  TxnType type;
  double amount;
  String? categoryId;
  String? toAccountId;
  double? toAmount;
  DateTime date;
  String note;
  List<String> tagIds;
  String? recurringId;
  final DateTime createdAt;
  DateTime updatedAt;

  Txn({
    required this.id,
    required this.ledgerId,
    required this.accountId,
    required this.type,
    required this.amount,
    this.categoryId,
    this.toAccountId,
    this.toAmount,
    required this.date,
    this.note = '',
    List<String>? tagIds,
    this.recurringId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : tagIds = tagIds ?? <String>[],
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'ledgerId': ledgerId,
    'accountId': accountId,
    'type': type.name,
    'amount': amount,
    'categoryId': categoryId,
    'toAccountId': toAccountId,
    'toAmount': toAmount,
    'date': date.toIso8601String(),
    'note': note,
    'tagIds': tagIds,
    'recurringId': recurringId,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory Txn.fromJson(Map<String, dynamic> j) => Txn(
    id: j['id'] as String,
    ledgerId: j['ledgerId'] as String,
    accountId: j['accountId'] as String? ?? '',
    type: _enumByName(TxnType.values, j['type'] as String?, TxnType.expense),
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    categoryId: j['categoryId'] as String?,
    toAccountId: j['toAccountId'] as String?,
    toAmount: (j['toAmount'] as num?)?.toDouble(),
    date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
    note: j['note'] as String? ?? '',
    tagIds: (j['tagIds'] as List?)?.map((e) => e.toString()).toList(),
    recurringId: j['recurringId'] as String?,
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
    updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? ''),
  );
}

class Budget {
  final String id;
  final String ledgerId;
  String? categoryId; // null 表示总预算
  double amount;
  final DateTime createdAt;

  Budget({
    required this.id,
    required this.ledgerId,
    this.categoryId,
    required this.amount,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isTotal => categoryId == null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'ledgerId': ledgerId,
    'categoryId': categoryId,
    'amount': amount,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Budget.fromJson(Map<String, dynamic> j) => Budget(
    id: j['id'] as String,
    ledgerId: j['ledgerId'] as String,
    categoryId: j['categoryId'] as String?,
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
  );
}

class RecurringRule {
  final String id;
  final String ledgerId;
  String accountId;
  TxnType type;
  double amount;
  String? categoryId;
  String? toAccountId;
  double? toAmount;
  String note;
  List<String> tagIds;
  Frequency frequency;
  DateTime startDate;
  DateTime? lastRunDate;
  bool enabled;
  final DateTime createdAt;

  RecurringRule({
    required this.id,
    required this.ledgerId,
    required this.accountId,
    required this.type,
    required this.amount,
    this.categoryId,
    this.toAccountId,
    this.toAmount,
    this.note = '',
    List<String>? tagIds,
    this.frequency = Frequency.monthly,
    required this.startDate,
    this.lastRunDate,
    this.enabled = true,
    DateTime? createdAt,
  }) : tagIds = tagIds ?? <String>[],
       createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'ledgerId': ledgerId,
    'accountId': accountId,
    'type': type.name,
    'amount': amount,
    'categoryId': categoryId,
    'toAccountId': toAccountId,
    'toAmount': toAmount,
    'note': note,
    'tagIds': tagIds,
    'frequency': frequency.name,
    'startDate': startDate.toIso8601String(),
    'lastRunDate': lastRunDate?.toIso8601String(),
    'enabled': enabled,
    'createdAt': createdAt.toIso8601String(),
  };

  factory RecurringRule.fromJson(Map<String, dynamic> j) => RecurringRule(
    id: j['id'] as String,
    ledgerId: j['ledgerId'] as String,
    accountId: j['accountId'] as String? ?? '',
    type: _enumByName(TxnType.values, j['type'] as String?, TxnType.expense),
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    categoryId: j['categoryId'] as String?,
    toAccountId: j['toAccountId'] as String?,
    toAmount: (j['toAmount'] as num?)?.toDouble(),
    note: j['note'] as String? ?? '',
    tagIds: (j['tagIds'] as List?)?.map((e) => e.toString()).toList(),
    frequency: _enumByName(
      Frequency.values,
      j['frequency'] as String?,
      Frequency.monthly,
    ),
    startDate:
        DateTime.tryParse(j['startDate'] as String? ?? '') ?? DateTime.now(),
    lastRunDate: DateTime.tryParse(j['lastRunDate'] as String? ?? ''),
    enabled: j['enabled'] as bool? ?? true,
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
  );
}

class AppSettings {
  String themeMode; // system / light / dark
  int themeColor;
  String locale; // zh / zhHant / en / ko
  bool hideAmounts;
  bool cloudAiEnabled;
  String aiApiKey;
  String aiModel;
  String aiEndpoint;
  String? defaultLedgerId;
  bool autoCaptureConfirm;
  String? autoCaptureAccountId;
  List<String> autoCaptureProviders;
  bool requireBiometric;
  bool notifyBudget; // 预算超支系统通知开关
  List<String> budgetAlertsSentKeys; // 已发送过的提醒去重键

  AppSettings({
    this.themeMode = 'system',
    this.themeColor = 0xFF0E9F87,
    this.locale = 'zh',
    this.hideAmounts = false,
    this.cloudAiEnabled = false,
    this.aiApiKey = '',
    this.aiModel = 'glm-4.5-flash',
    this.aiEndpoint = 'https://open.bigmodel.cn/api/paas/v4/chat/completions',
    this.defaultLedgerId,
    this.autoCaptureConfirm = false,
    this.autoCaptureAccountId,
    this.autoCaptureProviders = const ['alipay', 'wechat', 'unionpay'],
    this.requireBiometric = false,
    this.notifyBudget = true,
    List<String>? budgetAlertsSentKeys,
  }) : budgetAlertsSentKeys = budgetAlertsSentKeys ?? [];

  Map<String, dynamic> toJson() => {
    'themeMode': themeMode,
    'themeColor': themeColor,
    'locale': locale,
    'hideAmounts': hideAmounts,
    'cloudAiEnabled': cloudAiEnabled,
    'aiApiKey': aiApiKey,
    'aiModel': aiModel,
    'aiEndpoint': aiEndpoint,
    'defaultLedgerId': defaultLedgerId,
    'autoCaptureConfirm': autoCaptureConfirm,
    'autoCaptureAccountId': autoCaptureAccountId,
    'autoCaptureProviders': autoCaptureProviders,
    'requireBiometric': requireBiometric,
    'notifyBudget': notifyBudget,
    'budgetAlertsSentKeys': budgetAlertsSentKeys,
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    themeMode: j['themeMode'] as String? ?? 'system',
    themeColor: (j['themeColor'] as num?)?.toInt() ?? 0xFF0E9F87,
    locale: j['locale'] as String? ?? 'zh',
    hideAmounts: j['hideAmounts'] as bool? ?? false,
    cloudAiEnabled: j['cloudAiEnabled'] as bool? ?? false,
    aiApiKey: j['aiApiKey'] as String? ?? '',
    aiModel: j['aiModel'] as String? ?? 'glm-4.5-flash',
    aiEndpoint:
        j['aiEndpoint'] as String? ??
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
    defaultLedgerId: j['defaultLedgerId'] as String?,
    autoCaptureConfirm: j['autoCaptureConfirm'] as bool? ?? false,
    autoCaptureAccountId: j['autoCaptureAccountId'] as String?,
    autoCaptureProviders:
        (j['autoCaptureProviders'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        const ['alipay', 'wechat', 'unionpay'],
    requireBiometric: j['requireBiometric'] as bool? ?? false,
    notifyBudget: j['notifyBudget'] as bool? ?? true,
    budgetAlertsSentKeys:
        (j['budgetAlertsSentKeys'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        [],
  );
}

class AppData {
  List<Ledger> ledgers;
  List<Account> accounts;
  List<Category> categories;
  List<Txn> transactions;
  List<Budget> budgets;
  List<RecurringRule> rules;
  List<TagItem> tags;
  AppSettings settings;

  AppData({
    List<Ledger>? ledgers,
    List<Account>? accounts,
    List<Category>? categories,
    List<Txn>? transactions,
    List<Budget>? budgets,
    List<RecurringRule>? rules,
    List<TagItem>? tags,
    AppSettings? settings,
  }) : ledgers = ledgers ?? [],
       accounts = accounts ?? [],
       categories = categories ?? [],
       transactions = transactions ?? [],
       budgets = budgets ?? [],
       rules = rules ?? [],
       tags = tags ?? [],
       settings = settings ?? AppSettings();

  Map<String, dynamic> toJson() => {
    'version': 1,
    'ledgers': ledgers.map((e) => e.toJson()).toList(),
    'accounts': accounts.map((e) => e.toJson()).toList(),
    'categories': categories.map((e) => e.toJson()).toList(),
    'transactions': transactions.map((e) => e.toJson()).toList(),
    'budgets': budgets.map((e) => e.toJson()).toList(),
    'rules': rules.map((e) => e.toJson()).toList(),
    'tags': tags.map((e) => e.toJson()).toList(),
    'settings': settings.toJson(),
  };

  factory AppData.fromJson(Map<String, dynamic> j) => AppData(
    ledgers: (j['ledgers'] as List? ?? [])
        .map((e) => Ledger.fromJson(e as Map<String, dynamic>))
        .toList(),
    accounts: (j['accounts'] as List? ?? [])
        .map((e) => Account.fromJson(e as Map<String, dynamic>))
        .toList(),
    categories: (j['categories'] as List? ?? [])
        .map((e) => Category.fromJson(e as Map<String, dynamic>))
        .toList(),
    transactions: (j['transactions'] as List? ?? [])
        .map((e) => Txn.fromJson(e as Map<String, dynamic>))
        .toList(),
    budgets: (j['budgets'] as List? ?? [])
        .map((e) => Budget.fromJson(e as Map<String, dynamic>))
        .toList(),
    rules: (j['rules'] as List? ?? [])
        .map((e) => RecurringRule.fromJson(e as Map<String, dynamic>))
        .toList(),
    tags: (j['tags'] as List? ?? [])
        .map((e) => TagItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    settings: j['settings'] is Map<String, dynamic>
        ? AppSettings.fromJson(j['settings'] as Map<String, dynamic>)
        : AppSettings(),
  );
}
