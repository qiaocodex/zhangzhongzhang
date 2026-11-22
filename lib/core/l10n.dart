import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'l10n/strings_en.dart';
import 'l10n/strings_ko.dart';
import 'l10n/strings_zh.dart';
import 'l10n/strings_zh_hant.dart';
import 'models.dart';

/// 多语言入口。文案按语言拆分在 [strings_zh] / [strings_zh_hant] /
/// [strings_en] / [strings_ko]，新增语言见 docs/i18n-guide.md。
class L10n {
  final String localeCode;

  const L10n(this.localeCode);

  bool get isZh => localeCode == 'zh' || localeCode == 'zhHant';
  bool get isEn => localeCode == 'en';
  bool get isKo => localeCode == 'ko';

  String get intlLocale {
    switch (localeCode) {
      case 'en':
        return 'en_US';
      case 'zhHant':
        return 'zh_TW';
      case 'ko':
        return 'ko_KR';
      default:
        return 'zh_CN';
    }
  }

  String get languageLabel => t('settings_language');

  String t(String key, [Map<String, String>? args]) {
    final table = switch (localeCode) {
      'en' => kStringsEn,
      'zhHant' => kStringsZhHant,
      'ko' => kStringsKo,
      _ => kStringsZh,
    };
    // 缺译回退简体中文，再不行回退 key 本身。
    String raw = table[key] ?? kStringsZh[key] ?? key;
    if (args != null) {
      args.forEach((k, v) {
        raw = raw.replaceAll('{$k}', v);
      });
    }
    return raw;
  }

  String categoryName(Category c) => c.nameKey == null ? c.name : t(c.nameKey!);

  String date(DateTime d) => DateFormat.MMMd(intlLocale).format(d);

  String fullDate(DateTime d) => DateFormat.yMMMd(intlLocale).format(d);

  String monthLabel(DateTime d) => DateFormat.yMMM(intlLocale).format(d);

  String monthShort(DateTime d) => DateFormat.MMM(intlLocale).format(d);

  String weekday(DateTime d) => DateFormat.E(intlLocale).format(d);

  static const Map<String, String> currencySymbols = {
    'CNY': '¥',
    'USD': '\$',
    'EUR': '€',
    'JPY': '¥',
    'HKD': 'HK\$',
    'GBP': '£',
    'KRW': '₩',
  };

  String currencySymbol(String code) => currencySymbols[code] ?? code;

  String money(
    double value,
    String currencyCode, {
    bool signed = false,
    bool compact = false,
  }) {
    final symbol = currencySymbol(currencyCode);
    final abs = value.abs();
    String body;
    if (compact) {
      body = _compactNumber(abs);
    } else {
      final hasFraction = (abs - abs.roundToDouble()).abs() > 0.004;
      body = NumberFormat(
        hasFraction ? '#,##0.00' : '#,##0',
        intlLocale,
      ).format(abs);
    }
    final sign = value < 0 ? '-' : (signed && value > 0 ? '+' : '');
    return '$sign$symbol$body';
  }

  String _compactNumber(double v) {
    if (isKo) {
      // 韩语数量级与中文一致：만(1e4)、억(1e8)
      if (v >= 100000000) return '${(v / 100000000).toStringAsFixed(1)}억';
      if (v >= 10000) {
        return '${(v / 10000).toStringAsFixed(v >= 100000 ? 0 : 1)}만';
      }
    } else if (isEn) {
      if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
      if (v >= 1000) return '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1)}K';
    } else {
      if (v >= 100000000) return '${(v / 100000000).toStringAsFixed(1)}亿';
      if (v >= 10000) {
        return '${(v / 10000).toStringAsFixed(v >= 100000 ? 0 : 1)}万';
      }
    }
    if (v >= 1000) return NumberFormat('#,##0', intlLocale).format(v);
    return NumberFormat('0.##', intlLocale).format(v);
  }

  String amountLabel(double value, String currencyCode) =>
      money(value, currencyCode);

  static L10n of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<L10nScope>();
    return scope?.l10n ?? const L10n('zh');
  }
}

class L10nScope extends InheritedWidget {
  final L10n l10n;

  const L10nScope({super.key, required this.l10n, required super.child});

  @override
  bool updateShouldNotify(L10nScope oldWidget) =>
      oldWidget.l10n.localeCode != l10n.localeCode;
}
