import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/key_value_store.dart';
import 'package:ledger_in_hand/core/models.dart';
import 'package:ledger_in_hand/core/security_vault.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('本地数据会以加密形式存储，写入后移除明文', () async {
    final prefs = await SharedPreferences.getInstance();
    final keyStore = MemoryVaultKeyStore();
    final vault = EncryptedLocalStore(
      SharedPreferencesKeyValueStore(prefs),
      keyStore,
    );

    await vault.writeString('secret', 'ledger-data');

    expect(prefs.getString('secret'), isNull);
    expect(prefs.containsKey('secret\$enc'), isTrue);
    expect(await vault.readString('secret'), 'ledger-data');
    expect(keyStore.key, isNotNull);
    expect(keyStore.key!.length, greaterThan(20));
  });

  test('兼容旧版明文数据，重新写入后完成加密迁移', () async {
    final prefs = await SharedPreferences.getInstance();
    const legacyData =
        '{"version":1,"ledgers":[],"accounts":[],'
        '"categories":[],"transactions":[],"budgets":[],"rules":[],'
        '"tags":[],"settings":{}}';
    await prefs.setString('ledger_in_hand_data_v1', legacyData);

    final keyStore = MemoryVaultKeyStore();
    final store = AppStore(keyStore: keyStore);
    await store.init();

    expect(store.data.ledgers, isNotEmpty);
    await store.addTxn(
      Txn(
        id: 'txn_migration',
        ledgerId: store.activeLedgerId,
        accountId: store.accountsOf(store.activeLedgerId).first.id,
        type: TxnType.expense,
        amount: 12,
        categoryId: 'cat_other',
        date: DateTime(2026),
      ),
    );

    expect(prefs.getString('ledger_in_hand_data_v1'), isNull);
    expect(prefs.containsKey('ledger_in_hand_data_v1\$enc'), isTrue);

    final restored = AppStore(keyStore: keyStore);
    await restored.init();
    expect(
      restored.data.transactions.any((t) => t.id == 'txn_migration'),
      isTrue,
    );
  });
}
