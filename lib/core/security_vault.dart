import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'key_value_store.dart';

abstract class VaultKeyStore {
  Future<String?> readKey();
  Future<void> writeKey(String value);
}

class FlutterVaultKeyStore implements VaultKeyStore {
  static const _secureKey = 'ledger_in_hand_master_key_v1';
  static const _fallbackKey = 'ledger_in_hand_master_key_fallback_v1';
  static const _secureTimeout = Duration(seconds: 3);

  final SharedPreferences prefs;
  final FlutterSecureStorage storage;

  FlutterVaultKeyStore({required this.prefs, FlutterSecureStorage? storage})
    : storage = storage ?? const FlutterSecureStorage();

  @override
  Future<String?> readKey() async {
    try {
      final secure = await storage
          .read(key: _secureKey)
          .timeout(_secureTimeout);
      if (secure != null && secure.isNotEmpty) return secure;
    } catch (_) {
      // 不受支持的平台回退到应用私有配置中的密钥。
    }
    return prefs.getString(_fallbackKey);
  }

  @override
  Future<void> writeKey(String value) async {
    bool wroteSecure = false;
    try {
      await storage
          .write(key: _secureKey, value: value)
          .timeout(_secureTimeout);
      wroteSecure = true;
    } catch (_) {
      // 回退写入 SharedPreferences，保证加密流程可用。
    }
    if (wroteSecure) {
      await prefs.remove(_fallbackKey);
    } else {
      await prefs.setString(_fallbackKey, value);
    }
  }
}

class MemoryVaultKeyStore implements VaultKeyStore {
  String? key;

  @override
  Future<String?> readKey() async => key;

  @override
  Future<void> writeKey(String value) async {
    key = value;
  }
}

class EncryptedLocalStore {
  static const _encryptedSuffix = r'$enc';

  final KeyValueStore store;
  final VaultKeyStore keys;
  final AesGcm _cipher = AesGcm.with256bits();

  EncryptedLocalStore(this.store, this.keys);

  Future<String?> readString(String key) async {
    final encrypted = await store.getString('$key$_encryptedSuffix');
    if (encrypted != null && encrypted.isNotEmpty) {
      try {
        final secretKey = await _secretKey();
        final box = SecretBox.fromConcatenation(
          base64Decode(encrypted),
          nonceLength: 12,
          macLength: 16,
        );
        final bytes = await _cipher.decrypt(box, secretKey: secretKey);
        return utf8.decode(bytes);
      } catch (_) {
        return null;
      }
    }
    // 兼容旧版本尚未加密的数据，读取后下一次写入会自动迁移。
    return store.getString(key);
  }

  Future<void> writeString(String key, String value) async {
    final secretKey = await _secretKey();
    final box = await _cipher.encrypt(
      utf8.encode(value),
      secretKey: secretKey,
      nonce: _cipher.newNonce(),
    );
    await store.setString(
      '$key$_encryptedSuffix',
      base64Encode(box.concatenation()),
    );
    await store.remove(key);
  }

  /// 同时移除加密形态与旧版明文形态，用于迁移完成后清理旧存储。
  Future<void> remove(String key) async {
    await store.remove('$key$_encryptedSuffix');
    await store.remove(key);
  }

  Future<SecretKey> _secretKey() async {
    var key = await keys.readKey();
    if (key == null || base64Decode(key).length != 32) {
      final generated = await SecretKeyData.random(length: 32).extract();
      key = base64Encode(generated.bytes);
      await keys.writeKey(key);
    }
    return SecretKeyData(base64Decode(key));
  }
}
