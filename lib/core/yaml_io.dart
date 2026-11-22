import 'dart:convert';

import 'app_store.dart';

class YamlService {
  static String exportConfig(AppStore store) {
    final settings = Map<String, dynamic>.from(store.settings.toJson())
      ..remove('aiApiKey');
    final config = <String, dynamic>{
      'format': 'ledger-in-hand-config',
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'settings': settings,
      'ledgers': store.data.ledgers.map((e) => e.toJson()).toList(),
      'accounts': store.data.accounts.map((e) => e.toJson()).toList(),
      'categories': store.data.categories.map((e) => e.toJson()).toList(),
      'tags': store.data.tags.map((e) => e.toJson()).toList(),
      'budgets': store.data.budgets.map((e) => e.toJson()).toList(),
      'rules': store.data.rules.map((e) => e.toJson()).toList(),
    };
    final output = StringBuffer(
      '# LedgerInHand configuration; transactions and secrets are excluded.\n',
    );
    _writeMap(output, config, 0);
    return output.toString();
  }

  static void _writeMap(
    StringBuffer output,
    Map<String, dynamic> map,
    int indent,
  ) {
    for (final entry in map.entries) {
      final prefix = ' ' * indent;
      final value = entry.value;
      if (value is Map) {
        output.writeln('$prefix${entry.key}:');
        _writeMap(output, Map<String, dynamic>.from(value), indent + 2);
      } else if (value is List) {
        if (value.isEmpty) {
          output.writeln('$prefix${entry.key}: []');
        } else {
          output.writeln('$prefix${entry.key}:');
          _writeList(output, value, indent + 2);
        }
      } else {
        output.writeln('$prefix${entry.key}: ${_scalar(value)}');
      }
    }
  }

  static void _writeList(StringBuffer output, List value, int indent) {
    final prefix = ' ' * indent;
    for (final item in value) {
      if (item is Map) {
        if (item.isEmpty) {
          output.writeln('$prefix- {}');
        } else {
          output.writeln('$prefix-');
          _writeMap(output, Map<String, dynamic>.from(item), indent + 2);
        }
      } else if (item is List) {
        output.writeln('$prefix-');
        _writeList(output, item, indent + 2);
      } else {
        output.writeln('$prefix- ${_scalar(item)}');
      }
    }
  }

  static String _scalar(Object? value) {
    if (value == null) return 'null';
    if (value is bool || value is num) return '$value';
    return jsonEncode('$value');
  }
}
