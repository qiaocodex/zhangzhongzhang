import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

class EncryptedSnapshotException implements Exception {
  final String code;
  const EncryptedSnapshotException(this.code);

  @override
  String toString() => code;
}

abstract final class EncryptedSnapshotCodec {
  static const format = 'ledger-in-hand-sync-encrypted';
  static const kdf = 'pbkdf2-sha256';
  static const iterations = 200000;
  static const _saltBytes = 16;

  static bool isEncrypted(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> && decoded['format'] == format;
    } catch (_) {
      return false;
    }
  }

  static DateTime? updatedAt(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> || decoded['format'] != format) {
        return null;
      }
      return DateTime.tryParse(decoded['updatedAt'] as String? ?? '');
    } catch (_) {
      return null;
    }
  }

  static Future<String> encrypt(
    String plaintext, {
    required String password,
    required String deviceId,
    DateTime? updatedAt,
  }) async {
    if (password.trim().isEmpty) {
      throw const EncryptedSnapshotException('missing_encryption_password');
    }
    final salt = _randomBytes(_saltBytes);
    final key = await _deriveKey(password, salt);
    final algorithm = AesGcm.with256bits();
    final box = await algorithm.encrypt(
      utf8.encode(plaintext),
      secretKey: key,
      nonce: algorithm.newNonce(),
    );
    final envelope = <String, dynamic>{
      'format': format,
      'version': 1,
      'kdf': kdf,
      'iterations': iterations,
      'deviceId': deviceId,
      'updatedAt': (updatedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'salt': base64Encode(salt),
      'payload': base64Encode(box.concatenation()),
    };
    return jsonEncode(envelope);
  }

  static Future<String> decrypt(String raw, {required String password}) async {
    if (password.trim().isEmpty) {
      throw const EncryptedSnapshotException('missing_encryption_password');
    }
    final Map<String, dynamic> envelope;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> || decoded['format'] != format) {
        throw const EncryptedSnapshotException('not_encrypted');
      }
      envelope = decoded;
    } on EncryptedSnapshotException {
      rethrow;
    } catch (_) {
      throw const EncryptedSnapshotException('invalid_encrypted_snapshot');
    }

    final salt = _decodeBytes(envelope['salt']);
    final payload = _decodeBytes(envelope['payload']);
    if (salt == null || payload == null) {
      throw const EncryptedSnapshotException('invalid_encrypted_snapshot');
    }

    try {
      final key = await _deriveKey(password, salt);
      final box = SecretBox.fromConcatenation(
        payload,
        nonceLength: 12,
        macLength: 16,
      );
      final bytes = await AesGcm.with256bits().decrypt(box, secretKey: key);
      return utf8.decode(bytes);
    } catch (_) {
      throw const EncryptedSnapshotException('invalid_encryption_password');
    }
  }

  static Future<SecretKey> _deriveKey(String password, List<int> salt) {
    return Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    ).deriveKeyFromPassword(password: password, nonce: salt);
  }

  static List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  static List<int>? _decodeBytes(Object? value) {
    if (value is! String) return null;
    try {
      return base64Decode(value);
    } catch (_) {
      return null;
    }
  }
}
