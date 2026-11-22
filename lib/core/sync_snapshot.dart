import 'dart:convert';

class SyncSnapshotCodec {
  static const String format = 'ledger-in-hand-sync';

  static String encode(
    Map<String, dynamic> source, {
    required String deviceId,
    DateTime? updatedAt,
    bool pretty = false,
  }) {
    final data = Map<String, dynamic>.from(source);
    final settings = Map<String, dynamic>.from(
      data['settings'] as Map? ?? const <String, dynamic>{},
    );
    // 云端不同步本机 AI 密钥；同步服务自身的凭据也不存放在 AppData 中。
    settings['aiApiKey'] = '';
    data['settings'] = settings;
    final envelope = {
      'format': format,
      'version': 1,
      'deviceId': deviceId,
      'updatedAt': (updatedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'data': data,
    };
    return pretty
        ? const JsonEncoder.withIndent('  ').convert(envelope)
        : jsonEncode(envelope);
  }

  static Map<String, dynamic> decodeData(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != format ||
        decoded['data'] is! Map<String, dynamic>) {
      throw const FormatException('Invalid LedgerInHand sync snapshot');
    }
    return decoded['data'] as Map<String, dynamic>;
  }

  static DateTime? updatedAt(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return null;
    return DateTime.tryParse(decoded['updatedAt'] as String? ?? '');
  }
}
