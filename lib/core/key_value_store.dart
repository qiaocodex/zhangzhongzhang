import 'package:shared_preferences/shared_preferences.dart';

/// 平台无关的本地键值存储抽象。
///
/// [AppStore] 的加密层 [EncryptedLocalStore] 只依赖这一抽象，物理实现可以是
/// SharedPreferences（Web / 测试回退）或 SQLite（原生平台）。
abstract class KeyValueStore {
  Future<String?> getString(String key);

  Future<void> setString(String key, String value);

  Future<void> remove(String key);
}

/// 基于 SharedPreferences 的实现，用于 Web 与不支持 SQLite 的测试环境。
class SharedPreferencesKeyValueStore implements KeyValueStore {
  final SharedPreferences prefs;

  SharedPreferencesKeyValueStore(this.prefs);

  @override
  Future<String?> getString(String key) async => prefs.getString(key);

  @override
  Future<void> setString(String key, String value) async {
    await prefs.setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    await prefs.remove(key);
  }
}
