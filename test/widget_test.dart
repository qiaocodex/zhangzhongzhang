import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/l10n.dart';
import 'package:ledger_in_hand/core/models.dart';
import 'package:ledger_in_hand/core/sync_snapshot.dart';
import 'package:ledger_in_hand/core/ui_utils.dart';
import 'package:ledger_in_hand/core/yaml_io.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('zh_CN');
  });

  test('Txn JSON round trip keeps key fields', () {
    final txn = Txn(
      id: 't1',
      ledgerId: 'l1',
      accountId: 'a1',
      type: TxnType.expense,
      amount: 52.5,
      categoryId: 'cat_food',
      date: DateTime(2026, 11, 19, 12),
      note: '午餐',
      tagIds: ['tag_essential'],
    );
    final restored = Txn.fromJson(txn.toJson());
    expect(restored.id, txn.id);
    expect(restored.type, TxnType.expense);
    expect(restored.amount, 52.5);
    expect(restored.categoryId, 'cat_food');
    expect(restored.date, txn.date);
    expect(restored.tagIds, ['tag_essential']);
  });

  test('L10n formats money per locale', () {
    const zh = L10n('zh');
    const en = L10n('en');
    expect(zh.money(1234.5, 'CNY'), '¥1,234.50');
    expect(zh.money(20000, 'CNY', compact: true), '¥2.0万');
    expect(en.currencySymbol('USD'), r'$');
    expect(zh.monthLabel(DateTime(2026, 11)), '2026年11月');
  });

  test('L10n translates preset category names', () {
    final category = Category(
      id: 'cat_food',
      name: 'cat_food',
      nameKey: 'cat_food',
    );
    expect(const L10n('zh').categoryName(category), '餐饮');
    expect(const L10n('en').categoryName(category), 'Food & drink');
  });

  test('parseDateLoose handles common input', () {
    expect(parseDateLoose('2026-11-19'), DateTime(2026, 11, 19));
    expect(parseDateLoose('2026年11月19日'), DateTime(2026, 11, 19));
    expect(parseDateLoose('abc'), isNull);
  });

  test('sync snapshot strips AI keys and validates its envelope', () {
    final source = AppData(
      ledgers: [Ledger(id: 'l1', name: '生活')],
      settings: AppSettings(aiApiKey: 'local-ai-secret'),
    ).toJson();
    final updatedAt = DateTime.utc(2026, 11, 19, 8, 30);
    final raw = SyncSnapshotCodec.encode(
      source,
      deviceId: 'device-1',
      updatedAt: updatedAt,
    );

    final envelope = jsonDecode(raw) as Map<String, dynamic>;
    expect(envelope['format'], SyncSnapshotCodec.format);
    expect(envelope['deviceId'], 'device-1');
    expect(SyncSnapshotCodec.updatedAt(raw), updatedAt);
    expect(envelope['data']['settings']['aiApiKey'], '');
    expect(source['settings']?['aiApiKey'], 'local-ai-secret');
    expect(SyncSnapshotCodec.decodeData(raw)['ledgers'], hasLength(1));
    expect(
      () => SyncSnapshotCodec.decodeData(
        jsonEncode({'format': 'other-format', 'data': <String, dynamic>{}}),
      ),
      throwsFormatException,
    );
  });

  test(
    'cloud restore replaces business data but preserves local settings',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore();
      await store.init();
      await store.updateSettings((settings) {
        settings.themeMode = 'dark';
        settings.locale = 'en';
        settings.aiApiKey = 'local-ai-secret';
        settings.cloudAiEnabled = true;
      });
      final deviceId = store.syncSettings.deviceId;
      final remoteData = AppData(
        ledgers: [Ledger(id: 'remote-ledger', name: 'Remote ledger')],
        settings: AppSettings(themeMode: 'light', locale: 'zh'),
      );
      final snapshot = SyncSnapshotCodec.encode(
        remoteData.toJson(),
        deviceId: 'other-device',
        updatedAt: DateTime.utc(2026, 11, 19),
      );

      await store.importSyncSnapshot(snapshot);

      expect(store.data.ledgers, hasLength(1));
      expect(store.activeLedgerId, 'remote-ledger');
      expect(store.data.transactions, isEmpty);
      expect(store.settings.themeMode, 'dark');
      expect(store.settings.locale, 'en');
      expect(store.settings.aiApiKey, 'local-ai-secret');
      expect(store.settings.cloudAiEnabled, isTrue);
      expect(store.syncSettings.deviceId, deviceId);
    },
  );

  test(
    'YAML export contains configuration but no transactions or secrets',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore();
      await store.init();
      store.settings.aiApiKey = 'do-not-export';
      store.data.ledgers.first.name = 'O\'Neil "日常"';
      store.data.transactions.first.note = 'private-transaction-note';

      final yaml = YamlService.exportConfig(store);

      for (final section in [
        'settings:',
        'ledgers:',
        'accounts:',
        'categories:',
        'tags:',
        'budgets:',
        'rules:',
      ]) {
        expect(yaml, contains(section));
      }
      expect(yaml, contains(jsonEncode('O\'Neil "日常"')));
      expect(yaml, isNot(contains('transactions:')));
      expect(yaml, isNot(contains('aiApiKey')));
      expect(yaml, isNot(contains('do-not-export')));
      expect(yaml, isNot(contains('private-transaction-note')));
    },
  );
}
