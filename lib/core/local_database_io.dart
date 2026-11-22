import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'key_value_store.dart';

/// 原生平台（Android / iOS / Windows / macOS / Linux）的 SQLite 实现。
class LocalDatabase {
  static const _dbFileName = 'ledger_in_hand.db';

  static Future<KeyValueStore> openKeyValueStore({String? pathOverride}) async {
    // flutter test 环境下不开真实数据库：Widget 测试的 pumpAndSettle 会因
    // sqflite 的异步操作无法 settle，且 path_provider 会返回真实路径导致
    // 跨测试共享同一文件。这里抛错由 AppStore 捕获后回退到 SharedPreferences，
    // 保持既有测试夹具行为不变。显式传入 pathOverride 的集成测试不受影响。
    final noOverride = pathOverride == null || pathOverride.isEmpty;
    if (noOverride && Platform.environment.containsKey('FLUTTER_TEST')) {
      throw UnsupportedError(
        'SQLite is disabled in the flutter test environment',
      );
    }

    // 桌面端需要手动初始化 FFI；移动端使用原生实现。
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final String path;
    if (pathOverride != null && pathOverride.isNotEmpty) {
      path = pathOverride;
    } else {
      final dir = await getApplicationSupportDirectory();
      path = p.join(dir.path, _dbFileName);
    }

    final db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE IF NOT EXISTS kv ('
          'key TEXT PRIMARY KEY, '
          'value TEXT NOT NULL, '
          'updated_at INTEGER NOT NULL)',
        );
      },
    );
    return SqliteKeyValueStore(db);
  }
}

/// 基于 SQLite `kv` 表的键值存储实现。
class SqliteKeyValueStore implements KeyValueStore {
  /// 暴露底层数据库以便测试校验密文落盘情况。
  final Database db;

  SqliteKeyValueStore(this.db);

  @override
  Future<String?> getString(String key) async {
    final rows = await db.query(
      'kv',
      columns: const ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  @override
  Future<void> setString(String key, String value) async {
    await db.insert('kv', <String, Object?>{
      'key': key,
      'value': value,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> remove(String key) async {
    await db.delete('kv', where: 'key = ?', whereArgs: [key]);
  }
}
