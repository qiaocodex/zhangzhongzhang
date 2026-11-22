import 'key_value_store.dart';

/// Web 等不支持 SQLite 的平台上的占位实现。
class LocalDatabase {
  static Future<KeyValueStore> openKeyValueStore({String? pathOverride}) async {
    throw UnsupportedError('SQLite is not available on this platform');
  }
}
