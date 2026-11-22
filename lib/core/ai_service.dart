import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'app_store.dart';
import 'l10n.dart';
import 'models.dart';
import 'ui_utils.dart';

enum AiIntent { record, query, advice, unknown }

class AiConversationTurn {
  final bool isUser;
  final String text;

  const AiConversationTurn({required this.isUser, required this.text});
}

class AiResult {
  final AiIntent intent;
  final TxnType type;
  final double? amount;
  final String? categoryId;
  final DateTime? date;
  final String note;
  final String reply;
  final bool usedCloud;

  const AiResult({
    required this.intent,
    required this.type,
    required this.reply,
    this.amount,
    this.categoryId,
    this.date,
    this.note = '',
    this.usedCloud = false,
  });

  bool get isRecord =>
      intent == AiIntent.record && amount != null && amount! > 0;
}

/// 本地优先的记账语义理解：金额、收支方向、分类、日期、查询与建议。
/// 可选接入智谱 GLM-4.5-Flash 增强复杂表达。
class AiService {
  static const _maxConversationTurns = 12;

  static const Map<String, String> _categoryKeywords = {
    // 餐饮
    '买菜': 'cat_grocery', '菜市场': 'cat_grocery', 'groceries': 'cat_grocery',
    '早餐': 'cat_breakfast', '早饭': 'cat_breakfast', 'breakfast': 'cat_breakfast',
    '午餐': 'cat_lunch', '午饭': 'cat_lunch', 'lunch': 'cat_lunch',
    '晚餐': 'cat_dinner', '晚饭': 'cat_dinner', 'dinner': 'cat_dinner',
    '外卖': 'cat_takeout', '美团': 'cat_takeout', '饿了么': 'cat_takeout',
    'takeout': 'cat_takeout', 'delivery': 'cat_takeout',
    '咖啡': 'cat_coffee', '奶茶': 'cat_coffee', '星巴克': 'cat_coffee',
    'coffee': 'cat_coffee', 'tea': 'cat_coffee', 'starbucks': 'cat_coffee',
    '吃饭': 'cat_food', '餐饮': 'cat_food', '餐厅': 'cat_food', '火锅': 'cat_food',
    'food': 'cat_food', 'restaurant': 'cat_food',
    // 交通
    '地铁': 'cat_metro',
    '公交': 'cat_metro',
    'subway': 'cat_metro',
    'metro': 'cat_metro',
    '打车': 'cat_taxi', '滴滴': 'cat_taxi', '出租车': 'cat_taxi', '网约车': 'cat_taxi',
    'taxi': 'cat_taxi', 'uber': 'cat_taxi', 'ride': 'cat_taxi',
    '加油': 'cat_fuel', '油费': 'cat_fuel', 'gas': 'cat_fuel', 'fuel': 'cat_fuel',
    '停车': 'cat_parking', 'parking': 'cat_parking',
    '交通': 'cat_transport', 'transport': 'cat_transport',
    // 购物
    '超市': 'cat_supermarket', 'supermarket': 'cat_supermarket',
    '山姆': 'cat_supermarket',
    '淘宝': 'cat_shopping', '京东': 'cat_shopping', '拼多多': 'cat_shopping',
    '购物': 'cat_shopping', 'shopping': 'cat_shopping',
    '衣服': 'cat_clothes', '服装': 'cat_clothes', 'clothes': 'cat_clothes',
    '数码': 'cat_digital', '耳机': 'cat_digital', 'electronics': 'cat_digital',
    '日用品': 'cat_daily', '纸巾': 'cat_daily', 'household': 'cat_daily',
    // 居住
    '房租': 'cat_rent', '租金': 'cat_rent', 'rent': 'cat_rent',
    '水电': 'cat_utilities', '燃气': 'cat_utilities', '电费': 'cat_utilities',
    '水费': 'cat_utilities', 'utilities': 'cat_utilities',
    '物业': 'cat_property', 'property': 'cat_property',
    '家具': 'cat_furniture', '家居': 'cat_furniture',
    // 娱乐
    '电影': 'cat_movies', '影城': 'cat_movies', '影院': 'cat_movies',
    'movie': 'cat_movies', 'cinema': 'cat_movies',
    '游戏': 'cat_games', 'game': 'cat_games',
    '旅行': 'cat_travel',
    '旅游': 'cat_travel',
    'travel': 'cat_travel',
    'trip': 'cat_travel',
    '健身': 'cat_fitness', 'gym': 'cat_fitness', 'fitness': 'cat_fitness',
    '娱乐': 'cat_entertainment', 'entertainment': 'cat_entertainment',
    // 医疗 / 教育
    '药': 'cat_medicine', 'medicine': 'cat_medicine', 'pharmacy': 'cat_medicine',
    '看病': 'cat_clinic', '门诊': 'cat_clinic', 'hospital': 'cat_clinic',
    '体检': 'cat_checkup', 'checkup': 'cat_checkup',
    '书': 'cat_books', 'book': 'cat_books', 'books': 'cat_books',
    '课程': 'cat_courses', '学费': 'cat_courses', 'course': 'cat_courses',
    '教育': 'cat_education', 'education': 'cat_education',
    // 收入
    '工资': 'cat_salary',
    '薪水': 'cat_salary',
    'salary': 'cat_salary',
    'paycheck': 'cat_salary',
    '奖金': 'cat_bonus', 'bonus': 'cat_bonus',
    '副业': 'cat_sidejob', '兼职': 'cat_sidejob', 'side job': 'cat_sidejob',
    '理财收益': 'cat_investment',
    '利息': 'cat_investment',
    'investment': 'cat_investment',
    '退款': 'cat_refund', 'refund': 'cat_refund',
    '红包': 'cat_social',
    '报销': 'cat_refund', 'reimburse': 'cat_refund',
  };

  static const List<String> _incomeKeywords = [
    '收入',
    '工资',
    '薪水',
    '奖金',
    '报销',
    '退款',
    '收到',
    '赚',
    '进账',
    'income',
    'salary',
    'bonus',
    'refund',
    'received',
    'earned',
  ];

  static const List<String> _queryKeywords = [
    '多少',
    '查询',
    '查一下',
    '查查',
    '统计',
    '合计',
    '总支出',
    '总收入',
    '花了多少',
    '用掉',
    '支出情况',
    '消费情况',
    'how much',
    'spending',
    'spent',
    'total',
    'summary',
  ];

  static const List<String> _adviceKeywords = [
    '建议',
    '省',
    '超支',
    '控制',
    '分析',
    'advice',
    'suggest',
    'save',
    'save more',
    'overspend',
    'tip',
  ];

  static final RegExp _amountPattern = RegExp(
    r'(?:[¥￥$€£]\s*)?(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)\s*(?:元|块钱|块|人民币|rmb|cny|dollars?|usd|\$)?',
    caseSensitive: false,
  );

  static AiResult interpretLocally({
    required String text,
    required AppStore store,
    required L10n l10n,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return AiResult(
        intent: AiIntent.unknown,
        type: TxnType.expense,
        reply: l10n.t('ai_resp_unknown'),
      );
    }
    return _localInterpret(trimmed, store, l10n);
  }

  static Future<AiResult> interpret({
    required String text,
    required AppStore store,
    required L10n l10n,
    List<AiConversationTurn> history = const [],
    http.Client? client,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return AiResult(
        intent: AiIntent.unknown,
        type: TxnType.expense,
        reply: l10n.t('ai_resp_unknown'),
      );
    }
    final cloudEnabled =
        store.settings.cloudAiEnabled &&
        store.settings.aiApiKey.trim().isNotEmpty;
    if (cloudEnabled) {
      try {
        return await _cloudInterpret(
          trimmed,
          store,
          l10n,
          history: history,
          client: client,
        );
      } catch (_) {
        final local = _localInterpret(trimmed, store, l10n);
        return AiResult(
          intent: local.intent,
          type: local.type,
          amount: local.amount,
          categoryId: local.categoryId,
          date: local.date,
          note: local.note,
          reply: '${l10n.t('ai_error')}\n${local.reply}',
          usedCloud: false,
        );
      }
    }
    return _localInterpret(trimmed, store, l10n);
  }

  // ------------------------------------------------------------- local parse
  static AiResult _localInterpret(String text, AppStore store, L10n l10n) {
    final lower = text.toLowerCase();
    final mentionsTransfer = text.contains('转账') || lower.contains('transfer');
    final isAdvice = _adviceKeywords.any(lower.contains);
    final isQuery = _queryKeywords.any(lower.contains);
    final month = _detectMonth(text);
    final categoryId = _detectCategory(text, store);
    final category = store.categoryById(categoryId);
    final categoryName = category == null ? '' : l10n.categoryName(category);

    if (mentionsTransfer) {
      return AiResult(
        intent: AiIntent.unknown,
        type: TxnType.transfer,
        reply: l10n.t('ai_resp_transfer'),
      );
    }

    if (isAdvice && !isQuery) {
      return AiResult(
        intent: AiIntent.advice,
        type: TxnType.expense,
        reply: _adviceReply(store, l10n, month),
      );
    }

    if (isQuery) {
      if (categoryId != null) {
        final spent = _categoryExpense(store, month, categoryId);
        final total = store.monthTotals(month).expense;
        final percent = total > 0
            ? (spent / total * 100).toStringAsFixed(0)
            : '0';
        return AiResult(
          intent: AiIntent.query,
          type: TxnType.expense,
          categoryId: categoryId,
          amount: spent,
          date: month,
          reply: l10n.t('ai_resp_query_category', {
            'month': l10n.monthLabel(month),
            'category': categoryName,
            'amount': l10n.money(spent, store.currency),
            'percent': '$percent%',
          }),
        );
      }
      if (text.contains('预算') || lower.contains('budget')) {
        final budget = store.totalBudget(store.activeLedgerId);
        if (budget == null) {
          return AiResult(
            intent: AiIntent.query,
            type: TxnType.expense,
            date: month,
            reply: l10n.t('ai_resp_query_empty', {
              'scope': l10n.t('ai_scope_month'),
            }),
          );
        }
        final used = store.budgetSpent(budget, month);
        final percent = budget.amount > 0
            ? (used / budget.amount * 100).toStringAsFixed(0)
            : '0';
        return AiResult(
          intent: AiIntent.query,
          type: TxnType.expense,
          date: month,
          reply: l10n.t('ai_resp_query_budget', {
            'month': l10n.monthLabel(month),
            'budget': l10n.money(budget.amount, store.currency),
            'used': l10n.money(used, store.currency),
            'percent': '$percent%',
          }),
        );
      }
      final totals = store.monthTotals(month);
      if (totals.income == 0 && totals.expense == 0) {
        return AiResult(
          intent: AiIntent.query,
          type: TxnType.expense,
          date: month,
          reply: l10n.t('ai_resp_query_empty', {
            'scope': l10n.monthLabel(month),
          }),
        );
      }
      return AiResult(
        intent: AiIntent.query,
        type: TxnType.expense,
        amount: totals.expense,
        date: month,
        reply: l10n.t('ai_resp_query_total', {
          'month': l10n.monthLabel(month),
          'amount': l10n.money(totals.expense, store.currency),
          'income': l10n.money(totals.income, store.currency),
          'balance': l10n.money(totals.income - totals.expense, store.currency),
        }),
      );
    }

    final amount = _detectAmount(text);
    if (amount == null) {
      return AiResult(
        intent: AiIntent.unknown,
        type: TxnType.expense,
        note: text,
        reply: l10n.t('ai_resp_no_amount'),
      );
    }

    final isIncome = _incomeKeywords.any(lower.contains);
    var type = isIncome ? TxnType.income : TxnType.expense;
    var resolvedCategoryId = categoryId;
    if (resolvedCategoryId == null && isIncome) {
      resolvedCategoryId = 'cat_other_income';
      if (text.contains('红包')) resolvedCategoryId = 'cat_social';
    }
    resolvedCategoryId ??= 'cat_other';
    final resolvedCategory = store.categoryById(resolvedCategoryId);
    final note = _cleanNote(text);

    return AiResult(
      intent: AiIntent.record,
      type: type,
      amount: amount,
      categoryId: resolvedCategoryId,
      date: _detectDate(text),
      note: note.isEmpty
          ? (resolvedCategory == null
                ? ''
                : l10n.categoryName(resolvedCategory))
          : note,
      reply: l10n.t('ai_resp_record', {
        'type': l10n.t(type == TxnType.income ? 'type_income' : 'type_expense'),
        'category': resolvedCategory == null
            ? l10n.t('cat_other')
            : l10n.categoryName(resolvedCategory),
        'amount': l10n.money(amount, store.currency),
        'note': note.isEmpty ? '' : '（$note）',
      }),
    );
  }

  static double? _detectAmount(String text) {
    var cleaned = text
        .replaceAll(RegExp(r'\d{4}[-/年]\d{1,2}[-/月]\d{1,2}日?'), ' ')
        .replaceAll(RegExp(r'\d{1,2}月\d{1,2}[日号]'), ' ')
        .replaceAll(RegExp(r'\d{1,2}[点时:：]\d{0,2}'), ' ');
    final matches = _amountPattern.allMatches(cleaned).toList();
    if (matches.isEmpty) return null;
    // 优先取带货币单位的金额
    for (final m in matches.reversed) {
      final raw = m.group(0) ?? '';
      if (RegExp(
        r'元|块|rmb|cny|dollar|usd|[¥￥$€£]',
        caseSensitive: false,
      ).hasMatch(raw)) {
        final value = double.tryParse((m.group(1) ?? '').replaceAll(',', ''));
        if (value != null && value > 0) return value;
      }
    }
    for (final m in matches.reversed) {
      final value = double.tryParse((m.group(1) ?? '').replaceAll(',', ''));
      if (value != null && value > 0) return value;
    }
    return null;
  }

  static String? _detectCategory(String text, AppStore store) {
    final lower = text.toLowerCase();
    String? best;
    var bestLength = 0;
    _categoryKeywords.forEach((keyword, id) {
      // 纯 ASCII 关键词要求整词匹配，避免子串碰撞（如 steam 里含 tea 误判成咖啡）。
      final hit = _isAsciiKeyword(keyword)
          ? RegExp(r'\b' + RegExp.escape(keyword.toLowerCase()) + r'\b').hasMatch(lower)
          : lower.contains(keyword.toLowerCase());
      if (hit && keyword.length > bestLength) {
        best = id;
        bestLength = keyword.length;
      }
    });
    if (best != null && store.categoryById(best) != null) return best;
    // 尝试直接命中分类名称
    for (final c in store.data.categories) {
      final label = c.nameKey == null ? c.name : null;
      if (label != null && label.isNotEmpty && text.contains(label)) {
        return c.id;
      }
    }
    return null;
  }

  static bool _isAsciiKeyword(String keyword) =>
      RegExp(r'^[a-z0-9 ]+$', caseSensitive: false).hasMatch(keyword);

  /// 供 OCR / 语音等非聊天场景直接做分类识别，不经过聊天意图判断
  /// （聊天里的「转账」引导语不应让账单丢失分类）。
  static String? detectCategoryId(String text, AppStore store) =>
      _detectCategory(text, store);

  static DateTime _detectMonth(String text) {
    final now = DateTime.now();
    final iso = RegExp(r'(\d{4})[-/年](\d{1,2})').firstMatch(text);
    if (iso != null) {
      return DateTime(int.parse(iso.group(1)!), int.parse(iso.group(2)!), 1);
    }
    if (text.contains('上个月') ||
        text.contains('上月') ||
        text.contains('last month')) {
      return addMonths(DateTime(now.year, now.month), -1);
    }
    return DateTime(now.year, now.month);
  }

  static DateTime _detectDate(String text) {
    final now = DateTime.now();
    final iso = RegExp(r'(\d{4})[-/](\d{1,2})[-/](\d{1,2})').firstMatch(text);
    if (iso != null) {
      return DateTime(
        int.parse(iso.group(1)!),
        int.parse(iso.group(2)!),
        int.parse(iso.group(3)!),
      );
    }
    final cn = RegExp(r'(\d{1,2})月(\d{1,2})[日号]').firstMatch(text);
    if (cn != null) {
      return DateTime(
        now.year,
        int.parse(cn.group(1)!),
        int.parse(cn.group(2)!),
      );
    }
    if (text.contains('昨天') || text.toLowerCase().contains('yesterday')) {
      return DateTime(now.year, now.month, now.day - 1);
    }
    if (text.contains('前天')) {
      return DateTime(now.year, now.month, now.day - 2);
    }
    if (text.contains('上周')) {
      return DateTime(now.year, now.month, now.day - 7);
    }
    return now;
  }

  static String _cleanNote(String text) {
    var s = text
        .replaceAll(RegExp(r'\d{4}[-/年]\d{1,2}[-/月]\d{1,2}日?'), ' ')
        .replaceAll(RegExp(r'\d{1,2}月\d{1,2}[日号]'), ' ')
        .replaceAll(
          RegExp(
            r'(?:[¥￥$€£]\s*)?\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?\s*(?:元|块钱|块|rmb|cny|dollars?|usd)?',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'今天|昨天|前天|上周|本月|这个月|花了|花|支出|收入|记一笔|记账|帮我|请|了'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    s = s.replaceAll(RegExp(r'^[，,。.、:：]+|[，,。.、:：]+$'), '').trim();
    if (s.length > 40) s = s.substring(0, 40);
    return s;
  }

  static double _categoryExpense(
    AppStore store,
    DateTime month,
    String categoryId,
  ) {
    final ids = store.categorySubtreeIds(categoryId);
    var total = 0.0;
    for (final t in store.data.transactions) {
      if (t.ledgerId == store.activeLedgerId &&
          t.type == TxnType.expense &&
          ids.contains(t.categoryId) &&
          sameMonth(t.date, month)) {
        total += t.amount;
      }
    }
    return total;
  }

  static String _adviceReply(AppStore store, L10n l10n, DateTime month) {
    final currency = store.currency;
    final budget = store.totalBudget(store.activeLedgerId);
    final spending = store.expenseByTopCategory(month);
    final sorted = spending.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.isEmpty ? null : store.categoryById(sorted.first.key);
    final topName = top == null ? l10n.t('cat_other') : l10n.categoryName(top);
    final now = DateTime.now();
    if (budget != null) {
      final used = store.budgetSpent(budget, month);
      if (used > budget.amount) {
        return l10n.t('ai_resp_advice_over', {
          'amount': l10n.money(used - budget.amount, currency),
          'category': topName,
        });
      }
      final remaining = budget.amount - used;
      final daysLeft = max(
        1,
        daysInMonth(month) - (sameMonth(month, now) ? now.day : 0),
      );
      return l10n.t('ai_resp_advice_ok', {
        'amount': l10n.money(remaining, currency),
        'daily': l10n.money(remaining / daysLeft, currency),
      });
    }
    final totals = store.monthTotals(month);
    if (totals.expense == 0) {
      return l10n.t('ai_resp_query_empty', {'scope': l10n.monthLabel(month)});
    }
    return l10n.t('ai_resp_advice_over', {
      'amount': l10n.money(totals.expense * 0.1, currency),
      'category': topName,
    });
  }

  // ------------------------------------------------------------- cloud parse
  static Future<AiResult> _cloudInterpret(
    String text,
    AppStore store,
    L10n l10n, {
    required List<AiConversationTurn> history,
    http.Client? client,
  }) async {
    final month = DateTime.now();
    final totals = store.monthTotals(month);
    final categories = store.data.categories
        .map(
          (c) => '${c.id}:${c.nameKey == null ? c.name : l10n.t(c.nameKey!)}',
        )
        .join(', ');
    final system =
        '''
你是「掌中账」的记账助手。当前日期 ${DateTime.now().toIso8601String().substring(0, 10)}，
账本「${store.ledger?.name ?? ''}」，币种 ${store.currency}，本月支出 ${totals.expense}，本月收入 ${totals.income}。
可用分类（id:名称）：$categories

请只输出一个 JSON 对象，不要输出任何其他文字：
{"intent":"record|query|advice|chat","type":"expense|income","amount":数字或null,"categoryId":"分类id或null","date":"YYYY-MM-DD或null","note":"简短备注","reply":"给用户的中文/英文回复"}
规则：
1. 用户描述一笔收支时 intent=record，必须给出 amount 与 categoryId。
2. 用户询问统计时 intent=query，reply 中可以引用已给出的数据。
3. 用户寻求建议时 intent=advice，reply 给出不超过 2 句的具体建议。
4. 分类必须从给定 id 中选择，无法判断用 cat_other 或 cat_other_income。
5. 所有金额为数字，不要带货币符号。
6. 结合最近对话理解“它”“那笔”“再记一笔”等指代，但只处理最新用户消息，不要重复记录历史收支。
''';

    final recentHistory = history
        .where((turn) => turn.text.trim().isNotEmpty)
        .toList(growable: false);
    final historyStart = max(0, recentHistory.length - _maxConversationTurns);
    final messages = <Map<String, String>>[
      {'role': 'system', 'content': system},
      for (final turn in recentHistory.skip(historyStart))
        {
          'role': turn.isUser ? 'user' : 'assistant',
          'content': turn.text.trim(),
        },
      {'role': 'user', 'content': text},
    ];
    final uri = Uri.parse(store.settings.aiEndpoint);
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${store.settings.aiApiKey}',
    };
    final requestBody = jsonEncode({
      'model': store.settings.aiModel,
      'temperature': 0.2,
      'messages': messages,
    });
    final response =
        await (client == null
                ? http.post(uri, headers: headers, body: requestBody)
                : client.post(uri, headers: headers, body: requestBody))
            .timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }

    final decoded =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final choices = decoded['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      throw Exception('Empty response');
    }
    final message = choices.first['message'] as Map<String, dynamic>?;
    final content = message?['content'] as String? ?? '';
    final match = RegExp(r'\{[\s\S]*\}').firstMatch(content);
    if (match == null) throw Exception('No JSON found');
    final obj = jsonDecode(match.group(0)!) as Map<String, dynamic>;

    final intentName = obj['intent']?.toString() ?? 'chat';
    final intent = switch (intentName) {
      'record' => AiIntent.record,
      'query' => AiIntent.query,
      'advice' => AiIntent.advice,
      _ => AiIntent.unknown,
    };
    final typeRaw = obj['type']?.toString() ?? 'expense';
    final type = typeRaw == 'income' ? TxnType.income : TxnType.expense;
    final amount = (obj['amount'] as num?)?.toDouble();
    var categoryId = obj['categoryId']?.toString();
    if (store.categoryById(categoryId) == null) categoryId = null;
    if (categoryId == null && intent == AiIntent.record) {
      categoryId = type == TxnType.income ? 'cat_other_income' : 'cat_other';
    }
    final date =
        parseDateLoose(obj['date']?.toString() ?? '') ?? DateTime.now();
    final reply = obj['reply']?.toString().trim();
    final note = obj['note']?.toString().trim() ?? '';

    return AiResult(
      intent: intent,
      type: type,
      amount: amount,
      categoryId: categoryId,
      date: date,
      note: note,
      reply: reply == null || reply.isEmpty ? l10n.t('ai_resp_unknown') : reply,
      usedCloud: true,
    );
  }
}
