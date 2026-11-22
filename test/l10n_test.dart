import 'package:flutter_test/flutter_test.dart';

import 'package:ledger_in_hand/core/l10n.dart';
import 'package:ledger_in_hand/core/l10n/strings_en.dart';
import 'package:ledger_in_hand/core/l10n/strings_ko.dart';
import 'package:ledger_in_hand/core/l10n/strings_zh.dart';
import 'package:ledger_in_hand/core/l10n/strings_zh_hant.dart';

/// 校验四语言文案的一致性：键集合一致、占位符一致、无空值。
/// 社区贡献者提交新翻译后，跑 `flutter test test/l10n_test.dart` 应当全绿。
void main() {
  final tables = {
    'zh': kStringsZh,
    'zhHant': kStringsZhHant,
    'en': kStringsEn,
    'ko': kStringsKo,
  };

  test('所有语言键集合与 zh 完全一致', () {
    final zhKeys = kStringsZh.keys.toSet();
    for (final e in tables.entries) {
      final keys = e.value.keys.toSet();
      expect(
        keys.difference(zhKeys),
        isEmpty,
        reason: '${e.key} 多出的键: ${keys.difference(zhKeys).take(10)}',
      );
      expect(
        zhKeys.difference(keys),
        isEmpty,
        reason: '${e.key} 缺少的键: ${zhKeys.difference(keys).take(10)}',
      );
    }
  });

  test('所有值非空', () {
    for (final e in tables.entries) {
      for (final entry in e.value.entries) {
        expect(entry.value.trim(), isNotEmpty,
            reason: '${e.key}.${entry.key} 是空字符串');
      }
    }
  });

  test('占位符 {xxx} 与 zh 完全一致', () {
    final placeholder = RegExp(r'\{[^{}]+\}');
    for (final entry in kStringsZh.entries) {
      final expected =
          placeholder.allMatches(entry.value).map((m) => m.group(0)).toSet();
      for (final e in tables.entries) {
        if (e.key == 'zh') continue;
        final actual = e.value[entry.key] == null
            ? <String>{}
            : placeholder
                .allMatches(e.value[entry.key]!)
                .map((m) => m.group(0))
                .toSet();
        expect(
          actual,
          expected,
          reason: '${e.key}.${entry.key} 占位符不一致: '
              '期望 $expected，实际 $actual',
        );
      }
    }
  });

  test('四种语言都能正常取词，缺译回退 zh', () {
    for (final code in ['zh', 'zhHant', 'en', 'ko']) {
      final l10n = L10n(code);
      expect(l10n.t('app_name'), isNot(equals('app_name')));
    }
    // ko 当前可能是占位（简体中文），但不应直接回退成 key。
    expect(L10n('ko').t('nav_home'), anyOf(equals('홈'), equals('首页')));
  });

  test('韩语数字单位使用 만/억，英语使用 K/M，中文使用 万/亿', () {
    expect(L10n('zh').money(20000, 'CNY', compact: true), '¥2.0万');
    expect(L10n('zhHant').money(20000, 'CNY', compact: true), '¥2.0万');
    expect(L10n('ko').money(20000, 'KRW', compact: true), '₩2.0만');
    expect(L10n('ko').money(120000000, 'KRW', compact: true), '₩1.2억');
    expect(L10n('en').money(20000, 'USD', compact: true), '\$20K');
    expect(L10n('en').money(1200000, 'USD', compact: true), '\$1.2M');
  });

  test('韩语 intlLocale 正确', () {
    expect(L10n('ko').intlLocale, 'ko_KR');
    expect(L10n('ko').isKo, isTrue);
    expect(L10n('ko').isZh, isFalse);
  });
}
