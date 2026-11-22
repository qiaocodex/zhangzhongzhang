import 'dart:convert';

import 'package:fast_gbk/fast_gbk.dart';

import 'app_store.dart';
import 'l10n.dart';
import 'models.dart';

class CsvImportResult {
  final List<Txn> txns;
  final int skipped;
  final int total;

  const CsvImportResult({
    required this.txns,
    required this.skipped,
    required this.total,
  });
}

class CsvService {
  static const String _headers = '日期,类型,分类,金额,账户,转入账户,备注,标签';

  static String exportCsv(List<Txn> txns, AppStore store, L10n l10n) {
    final buffer = StringBuffer();
    buffer.writeln(_headers);
    final sorted = List<Txn>.from(txns)
      ..sort((a, b) => b.date.compareTo(a.date));
    for (final t in sorted) {
      final category = store.categoryById(t.categoryId);
      final account = store.accountById(t.accountId);
      final toAccount = store.accountById(t.toAccountId);
      final tags = t.tagIds
          .map((id) => store.tagById(id)?.name ?? '')
          .where((e) => e.isNotEmpty)
          .join('|');
      buffer.writeln(
        [
          _escape(_dateTime(t.date)),
          _escape(_typeLabel(t.type, l10n)),
          _escape(
            category == null
                ? ''
                : (category.nameKey == null
                      ? category.name
                      : l10n.t(category.nameKey!)),
          ),
          t.amount.toStringAsFixed(2),
          _escape(account?.name ?? ''),
          _escape(toAccount?.name ?? ''),
          _escape(t.note),
          _escape(tags),
        ].join(','),
      );
    }
    return buffer.toString();
  }

  static String _typeLabel(TxnType type, L10n l10n) {
    switch (type) {
      case TxnType.expense:
        return l10n.t('type_expense');
      case TxnType.income:
        return l10n.t('type_income');
      case TxnType.transfer:
        return l10n.t('type_transfer');
    }
  }

  static String _dateTime(DateTime d) =>
      '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _escape(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  // ---------------------------------------------------------------- import
  static CsvImportResult importCsv(
    String content,
    AppStore store,
    L10n l10n, {
    String? defaultAccountId,
  }) {
    var text = content;
    if (text.isNotEmpty && text.codeUnitAt(0) == 0xFEFF) {
      text = text.substring(1);
    }
    final rows = _parseRows(text);
    if (rows.isEmpty) {
      return const CsvImportResult(txns: [], skipped: 0, total: 0);
    }

    var headerIndex = 0;
    for (var i = 0; i < rows.length; i++) {
      final joined = rows[i].join(',');
      if (joined.contains('日期') ||
          joined.contains('交易时间') ||
          joined.toLowerCase().contains('date')) {
        headerIndex = i;
        break;
      }
    }
    final header = rows[headerIndex].map((e) => e.trim()).toList();
    int indexOf(List<String> candidates) {
      for (var i = 0; i < header.length; i++) {
        for (final c in candidates) {
          if (header[i] == c || header[i].contains(c)) return i;
        }
      }
      return -1;
    }

    final dateIdx = indexOf(['日期', '交易时间', '时间', 'date']);
    final amountIdx = indexOf(['金额', '金额(元)', 'amount']);
    final typeIdx = indexOf(['类型', '收/支', '收支', 'type']);
    final categoryIdx = indexOf(['分类', '交易分类', 'category']);
    final noteIdx = indexOf(['备注', '商品说明', '商品', '交易对方', 'note']);
    final merchantIdx = indexOf(['交易对方', '对方', 'merchant']);
    final accountIdx = indexOf(['账户', '支付方式', '收/付款方式', 'account']);
    final toAccountIdx = indexOf(['转入账户']);
    final statusIdx = indexOf(['状态', '当前状态', '交易状态']);

    if (dateIdx < 0 || amountIdx < 0) {
      throw const FormatException('CSV 缺少日期或金额列');
    }

    final accounts = store.accountsOf(store.activeLedgerId);
    final fallbackAccount =
        defaultAccountId ?? (accounts.isNotEmpty ? accounts.first.id : null);
    if (fallbackAccount == null) {
      throw const FormatException('当前账本没有可用账户');
    }

    final txns = <Txn>[];
    var skipped = 0;
    var total = 0;

    for (var i = headerIndex + 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.length <= amountIdx) continue;
      final joined = row.join('').trim();
      if (joined.isEmpty) continue;
      total++;

      final date = _parseDateTime(_cell(row, dateIdx));
      final amount = _parseAmount(_cell(row, amountIdx));
      if (date == null || amount == null || amount <= 0) {
        skipped++;
        continue;
      }

      final status = _cell(row, statusIdx);
      if (status.contains('失败') ||
          status.contains('关闭') ||
          status.contains('已全额退款')) {
        skipped++;
        continue;
      }

      var typeText = _cell(row, typeIdx);
      if (typeText.contains('不计收支')) {
        skipped++;
        continue;
      }
      TxnType type;
      if (typeText.contains('收入') ||
          typeText.toUpperCase().contains('INCOME') ||
          typeText.toUpperCase() == 'CR') {
        type = TxnType.income;
      } else if (typeText.contains('支出') ||
          typeText.toUpperCase().contains('EXPENSE') ||
          typeText.toUpperCase() == 'DR') {
        type = TxnType.expense;
      } else if (typeText.contains('转账')) {
        type = TxnType.transfer;
      } else {
        type = _cell(row, amountIdx).trim().startsWith('-')
            ? TxnType.expense
            : TxnType.expense;
        if (_cell(row, amountIdx).trim().startsWith('+')) {
          type = TxnType.income;
        }
      }

      var categoryText = _cell(row, categoryIdx);
      final noteText = [
        _cell(row, noteIdx),
        _cell(row, merchantIdx),
      ].where((e) => e.trim().isNotEmpty).join(' · ');
      if (categoryText.isEmpty && type == TxnType.income) {
        categoryText = '收入';
      }

      final categoryId = type == TxnType.transfer
          ? null
          : _matchCategory(categoryText, noteText, store, type, l10n);

      final accountId = _matchAccount(
        _cell(row, accountIdx),
        accounts,
        fallbackAccount,
      );
      final toAccountId = type == TxnType.transfer
          ? _matchAccount(_cell(row, toAccountIdx), accounts, fallbackAccount)
          : null;

      txns.add(
        Txn(
          id: newId('csv_'),
          ledgerId: store.activeLedgerId,
          accountId: accountId,
          type: type,
          amount: amount,
          categoryId: categoryId,
          toAccountId: toAccountId,
          toAmount: type == TxnType.transfer ? amount : null,
          date: date,
          note: _cleanNote(noteText),
        ),
      );
    }

    return CsvImportResult(txns: txns, skipped: skipped, total: total);
  }

  static String _cell(List<String> row, int index) =>
      index >= 0 && index < row.length ? row[index].trim() : '';

  static String _matchCategory(
    String categoryText,
    String noteText,
    AppStore store,
    TxnType type,
    L10n l10n,
  ) {
    final candidates = store.data.categories.where((c) => c.type == type);
    for (final c in candidates) {
      final name = c.nameKey == null ? c.name : l10n.t(c.nameKey!);
      if (categoryText.isNotEmpty &&
          (categoryText.contains(name) || name.contains(categoryText))) {
        return c.id;
      }
    }
    final hint = '$categoryText $noteText';
    const rules = <String, List<String>>{
      'cat_food': ['餐饮', '美食', 'food', 'restaurant', '快餐', '食堂'],
      'cat_takeout': ['外卖', '美团', '饿了么'],
      'cat_coffee': ['咖啡', '奶茶', '茶饮', '星巴克'],
      'cat_grocery': ['买菜', '生鲜', '菜市场'],
      'cat_supermarket': ['超市', '便利店', '盒马'],
      'cat_transport': ['交通', '出行'],
      'cat_taxi': ['打车', '滴滴', '出租车', '网约车'],
      'cat_metro': ['地铁', '公交'],
      'cat_shopping': ['购物', '淘宝', '京东', '拼多多', '网购'],
      'cat_clothes': ['服饰', '衣服'],
      'cat_digital': ['数码', '电子'],
      'cat_housing': ['居住', '住房'],
      'cat_rent': ['房租', '租金'],
      'cat_utilities': ['水电', '燃气', '电费', '水费'],
      'cat_entertainment': ['娱乐', '电影', '游戏'],
      'cat_medical': ['医疗', '医院', '药店'],
      'cat_education': ['教育', '培训', '课程'],
      'cat_salary': ['工资', '薪资', 'salary'],
      'cat_refund': ['退款', 'refund'],
      'cat_bonus': ['奖金', '红包'],
    };
    final lower = hint.toLowerCase();
    for (final entry in rules.entries) {
      if (entry.value.any((k) => lower.contains(k.toLowerCase()))) {
        final c = store.categoryById(entry.key);
        if (c != null && c.type == type) return c.id;
      }
    }
    return type == TxnType.income ? 'cat_other_income' : 'cat_other';
  }

  static String _matchAccount(
    String hint,
    List<Account> accounts,
    String fallback,
  ) {
    if (hint.isEmpty) return fallback;
    for (final a in accounts) {
      if (hint.contains(a.name) || a.name.contains(hint)) return a.id;
    }
    final lower = hint.toLowerCase();
    if (lower.contains('现金') || lower.contains('cash')) {
      for (final a in accounts) {
        if (a.type == AccountType.cash) return a.id;
      }
    }
    if (lower.contains('信用卡') || lower.contains('credit')) {
      for (final a in accounts) {
        if (a.type == AccountType.credit) return a.id;
      }
    }
    return fallback;
  }

  static String _cleanNote(String note) {
    var s = note.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s == '/' || s == '') return '';
    if (s.length > 60) s = s.substring(0, 60);
    return s;
  }

  static DateTime? _parseDateTime(String raw) {
    if (raw.trim().isEmpty) return null;
    final text = raw.trim();
    final normalized = text
        .replaceAll('/', '-')
        .replaceAll('年', '-')
        .replaceAll('月', '-')
        .replaceAll('日', ' ');
    final parsed = DateTime.tryParse(normalized);
    if (parsed != null) return parsed;
    final m = RegExp(r'(\d{4})-(\d{1,2})-(\d{1,2})(?:\s+(\d{1,2}):(\d{1,2}))?')
        .firstMatch(normalized);
    if (m != null) {
      return DateTime(
        int.parse(m.group(1)!),
        int.parse(m.group(2)!),
        int.parse(m.group(3)!),
        int.tryParse(m.group(4) ?? '0') ?? 0,
        int.tryParse(m.group(5) ?? '0') ?? 0,
      );
    }
    return null;
  }

  static double? _parseAmount(String raw) {
    var text = raw.replaceAll(RegExp(r'[¥￥$€£,\s]'), '');
    text = text.replaceAll('元', '');
    final negative = text.startsWith('-');
    text = text.replaceAll('-', '');
    final value = double.tryParse(text);
    if (value == null) return null;
    return negative ? -value : value;
  }

  static List<List<String>> _parseRows(String input) {
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(ch);
        }
        continue;
      }
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        row.add(field.toString());
        field.clear();
      } else if (ch == '\n') {
        row.add(field.toString());
        field.clear();
        rows.add(row);
        row = <String>[];
      } else if (ch == '\r') {
        // ignore
      } else {
        field.write(ch);
      }
    }
    if (field.isNotEmpty || row.isNotEmpty) {
      row.add(field.toString());
      rows.add(row);
    }
    return rows;
  }

  static String decodeBytes(List<int> bytes) {
    try {
      final utf8Text = utf8.decode(bytes);
      if (!utf8Text.contains('\uFFFD')) return utf8Text;
    } catch (_) {
      // 尝试 GBK
    }
    try {
      // 支付宝 / 微信导出的 CSV 常为 GBK 编码
      return gbk.decode(bytes);
    } catch (_) {
      return utf8.decode(bytes, allowMalformed: true);
    }
  }
}
