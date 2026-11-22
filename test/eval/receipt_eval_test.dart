/// OCR/AI 字段提取准确率评测。
///
/// 运行：flutter test test/eval/receipt_eval_test.dart --reporter expanded
/// 输出各字段准确率报告；同时断言不低于基线阈值，防止后续改动悄悄回退。
/// 目标基线（PRD）：整体 >95% —— 金额/类型须 ≥95%，日期 ≥90%，商家 ≥85%，分类 ≥80%。
/// 扩充语料请编辑 receipt_corpus.dart；真实截图的评测流程见 docs/performance.md。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/l10n.dart';
import 'package:ledger_in_hand/core/ocr_service.dart';

// ignore_for_file: avoid_print — 准确率报告需要打印到测试输出

import 'receipt_corpus.dart';

void main() {
  const l10n = L10n('zh');
  late AppStore store;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    store = AppStore();
    await store.init();
  });

  test('账单字段提取准确率达到基线阈值', () {
    final misses = <String, List<String>>{
      'amount': [],
      'merchant': [],
      'date': [],
      'type': [],
      'category': [],
    };
    var merchantTotal = 0;

    for (final c in kReceiptCorpus) {
      final draft = ReceiptParser.parse(c.text, store, l10n);
      void check(String field, bool ok) {
        if (!ok) misses[field]!.add(c.name);
      }

      if (c.expectAmount != null) {
        check(
          'amount',
          draft.amount != null &&
              (draft.amount! - c.expectAmount!).abs() < 0.01,
        );
      }
      if (c.expectMerchant != null) {
        merchantTotal++;
        String norm(String s) => s.replaceAll(RegExp(r'\s+'), '');
        final got = norm(draft.merchant);
        final want = norm(c.expectMerchant!);
        check('merchant', got.isNotEmpty && (got == want || got.contains(want) || want.contains(got)));
      }
      if (c.expectDate != null) {
        final d = draft.date;
        check(
          'date',
          d != null &&
              d.year == c.expectDate!.year &&
              d.month == c.expectDate!.month &&
              d.day == c.expectDate!.day,
        );
      }
      if (c.expectType != null) {
        check('type', draft.type == c.expectType);
      }
      if (c.expectCategory != null) {
        check('category', draft.categoryId == c.expectCategory);
      }
    }

    // —— 输出报告 ——
    final buffer = StringBuffer()
      ..writeln()
      ..writeln('======== 账单解析准确率报告（${kReceiptCorpus.length} 条语料） ========');
    String rate(String field, {required int total}) {
      final missCount = misses[field]!.length;
      return '$field: ${(total - missCount) * 100 / total}%'
          '（${total - missCount}/$total，未通过: ${misses[field]!.join(", ")}）';
    }

    buffer.writeln(rate('amount', total: kReceiptCorpus.length));
    buffer.writeln(rate('merchant', total: merchantTotal));
    buffer.writeln(rate('date', total: kReceiptCorpus.length));
    buffer.writeln(rate('type', total: kReceiptCorpus.length));
    buffer.writeln(rate('category', total: kReceiptCorpus.length));
    buffer.writeln('=' * 46);
    print(buffer);

    // —— 回归阈值 ——
    double acc(String field) =>
        (kReceiptCorpus.length - misses[field]!.length) / kReceiptCorpus.length;
    double accMerchant() => (merchantTotal - misses['merchant']!.length) / merchantTotal;

    expect(acc('amount'), greaterThanOrEqualTo(0.95), reason: '金额准确率不足');
    expect(accMerchant(), greaterThanOrEqualTo(0.85), reason: '商家准确率不足');
    expect(acc('date'), greaterThanOrEqualTo(0.90), reason: '日期准确率不足');
    expect(acc('type'), greaterThanOrEqualTo(0.95), reason: '收支类型准确率不足');
    expect(acc('category'), greaterThanOrEqualTo(0.80), reason: '分类准确率不足');
  });
}
