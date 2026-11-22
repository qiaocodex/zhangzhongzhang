import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/key_value_store.dart';
import 'package:ledger_in_hand/core/local_database_io.dart';
import 'package:ledger_in_hand/core/models.dart';
import 'package:ledger_in_hand/core/security_vault.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 打开一个临时文件数据库，返回其 [SqliteKeyValueStore]。
  Future<SqliteKeyValueStore> openTempStore() async {
    final dir = await Directory.systemTemp.createTemp('lih_sqlite_test_');
    final path = '${dir.path}${Platform.pathSeparator}test.db';
    final store = await LocalDatabase.openKeyValueStore(pathOverride: path);
    return store as SqliteKeyValueStore;
  }

  group('SqliteKeyValueStore', () {
    test('字符串读写与删除正常往返', () async {
      final store = await openTempStore();
      await store.setString('k', 'v');
      expect(await store.getString('k'), 'v');
      await store.setString('k', 'v2');
      expect(await store.getString('k'), 'v2');
      await store.remove('k');
      expect(await store.getString('k'), isNull);
    });

    test('updated_at 字段随写入更新', () async {
      final store = await openTempStore();
      await store.setString('k', 'v');
      final row = (await store.db.query(
        'kv',
        where: 'key = ?',
        whereArgs: ['k'],
      )).first;
      expect(row['updated_at'], isA<int>());
      expect((row['updated_at'] as int) > 0, isTrue);
    });
  });

  group('EncryptedLocalStore over SQLite', () {
    test('密文落盘到 kv 表，明文不落库，且可正常解密回读', () async {
      final store = await openTempStore();
      const key = 'ledger_in_hand_data_v1';
      final vault = EncryptedLocalStore(store, MemoryVaultKeyStore());

      await vault.writeString(key, '{"plaintext-marker":"visible"}');

      final encRows = await store.db.query(
        'kv',
        where: 'key = ?',
        whereArgs: ['$key\$enc'],
      );
      expect(encRows, hasLength(1));
      final encValue = encRows.first['value'] as String;
      expect(encValue.contains('visible'), isFalse, reason: '明文不应出现在密文中');

      final plainRows = await store.db.query(
        'kv',
        where: 'key = ?',
        whereArgs: [key],
      );
      expect(plainRows, isEmpty, reason: '明文键应被移除');

      expect(await vault.readString(key), contains('visible'));
    });
  });

  group('AppStore SQLite 集成与迁移', () {
    test('空库初始化后会写入默认账本，并跨实例持久化', () async {
      SharedPreferences.setMockInitialValues({});
      final store = await openTempStore();
      final keyStore = MemoryVaultKeyStore();

      final app = AppStore(keyStore: keyStore, storage: store);
      await app.init();
      expect(app.data.ledgers, isNotEmpty);

      // 用同一存储创建新实例，应能从 SQLite 回读到已持久化的数据。
      final restored = AppStore(keyStore: keyStore, storage: store);
      await restored.init();
      expect(restored.data.ledgers.length, app.data.ledgers.length);
    });

    test('从 SharedPreferences 旧数据迁移到 SQLite 后清理旧位置', () async {
      // 1) 先用 SharedPreferences 后端写入一份“旧版”数据（含一笔标记交易）。
      SharedPreferences.setMockInitialValues({});
      final keyStore = MemoryVaultKeyStore();
      final legacyApp = AppStore(keyStore: keyStore);
      await legacyApp.init();
      final account = legacyApp.accountsOf(legacyApp.activeLedgerId).first;
      await legacyApp.addTxn(
        Txn(
          id: 'txn_sqlite_migration_marker',
          ledgerId: legacyApp.activeLedgerId,
          accountId: account.id,
          type: TxnType.expense,
          amount: 42,
          categoryId: 'cat_other',
          date: DateTime(2026),
        ),
      );

      final prefs = await SharedPreferences.getInstance();
      const dataKey = 'ledger_in_hand_data_v1';
      expect(prefs.containsKey('$dataKey\$enc'), isTrue);

      // 2) 注入全新 SQLite 存储，应自动迁移并加载旧数据。
      final sqliteStore = await openTempStore();
      final migratedApp = AppStore(keyStore: keyStore, storage: sqliteStore);
      await migratedApp.init();
      expect(
        migratedApp.data.transactions.any(
          (t) => t.id == 'txn_sqlite_migration_marker',
        ),
        isTrue,
      );

      // 3) 旧 SharedPreferences 位置应已被清理，密文只存在于 SQLite。
      expect(prefs.containsKey('$dataKey\$enc'), isFalse);
      expect(prefs.containsKey(dataKey), isFalse);

      final encRows = await sqliteStore.db.query(
        'kv',
        where: 'key = ?',
        whereArgs: ['$dataKey\$enc'],
      );
      expect(encRows, hasLength(1));

      // 4) 再次以同一 SQLite 存储初始化，数据仍在。
      final restored = AppStore(keyStore: keyStore, storage: sqliteStore);
      await restored.init();
      expect(
        restored.data.transactions.any(
          (t) => t.id == 'txn_sqlite_migration_marker',
        ),
        isTrue,
      );
    });

    test('新库已有数据时迁移不覆盖，仅清理旧位置', () async {
      SharedPreferences.setMockInitialValues({});
      final keyStore = MemoryVaultKeyStore();
      final sqliteStore = await openTempStore();

      // 先在 SQLite 中写入自己的数据。
      final first = AppStore(keyStore: keyStore, storage: sqliteStore);
      await first.init();
      await first.addTxn(
        Txn(
          id: 'txn_keep',
          ledgerId: first.activeLedgerId,
          accountId: first.accountsOf(first.activeLedgerId).first.id,
          type: TxnType.expense,
          amount: 7,
          categoryId: 'cat_other',
          date: DateTime(2026),
        ),
      );

      // 再往 SharedPreferences 塞入一份旧数据（与 SQLite 内容不同）。
      final prefs = await SharedPreferences.getInstance();
      const dataKey = 'ledger_in_hand_data_v1';
      final legacyVault = EncryptedLocalStore(
        SharedPreferencesKeyValueStore(prefs),
        keyStore,
      );
      await legacyVault.writeString(
        dataKey,
        '{"version":1,"ledgers":[],"accounts":[],"categories":[],'
        '"transactions":[],"budgets":[],"rules":[],"tags":[],"settings":{}}',
      );

      final second = AppStore(keyStore: keyStore, storage: sqliteStore);
      await second.init();
      // 保留 SQLite 已有数据，不被旧空数据覆盖。
      expect(second.data.transactions.any((t) => t.id == 'txn_keep'), isTrue);
      // 旧位置被清理。
      expect(prefs.containsKey('$dataKey\$enc'), isFalse);
    });
  });
}
