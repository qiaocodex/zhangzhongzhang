import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'app_store.dart';
import 'encrypted_snapshot.dart';
import 'pan_sync_clients.dart';
import 'perf_metrics.dart';
import 'sync_changes.dart';
import 'sync_settings.dart';
import 'sync_snapshot.dart';

class SyncException implements Exception {
  final String code;
  const SyncException(this.code);

  @override
  String toString() => code;
}

class SyncConflictException implements Exception {
  final DateTime? remoteUpdatedAt;
  const SyncConflictException(this.remoteUpdatedAt);
}

class RemoteSnapshot {
  final String body;
  final String? etag;

  const RemoteSnapshot(this.body, {this.etag});

  DateTime? get updatedAt => EncryptedSnapshotCodec.isEncrypted(body)
      ? EncryptedSnapshotCodec.updatedAt(body)
      : SyncSnapshotCodec.updatedAt(body);
}

abstract interface class SyncRemoteClient {
  Future<RemoteSnapshot?> download();
  Future<void> upload(String body);
}

Future<http.Response> _send(http.Client client, http.Request request) async {
  final streamed = await client
      .send(request)
      .timeout(
        const Duration(seconds: 25),
        onTimeout: () => throw const SyncException('network_timeout'),
      );
  return http.Response.fromStream(streamed);
}

Uri _httpsUri(String endpoint) {
  final uri = Uri.tryParse(endpoint.trim());
  if (uri == null ||
      !uri.hasScheme ||
      !(uri.scheme == 'https' || uri.scheme == 'http') ||
      uri.host.isEmpty) {
    throw const SyncException('invalid_endpoint');
  }
  return uri;
}

class WebDavSyncClient implements SyncRemoteClient {
  final SyncSettings settings;
  final http.Client client;

  WebDavSyncClient(this.settings, this.client);

  Uri get objectUri {
    final endpoint = settings.endpoint.trim();
    final base = _httpsUri(endpoint);
    if (base.path.toLowerCase().endsWith('.json')) return base;
    final normalized = base.toString().endsWith('/')
        ? base.toString()
        : '${base.toString()}/';
    return Uri.parse(normalized)
        .resolve(settings.remotePath.trim().replaceFirst(RegExp(r'^/+'), ''));
  }

  Map<String, String> get _headers {
    final headers = <String, String>{'Accept': 'application/json'};
    if (settings.username.isNotEmpty || settings.password.isNotEmpty) {
      final token = base64Encode(
        utf8.encode('${settings.username}:${settings.password}'),
      );
      headers['Authorization'] = 'Basic $token';
    }
    return headers;
  }

  @override
  Future<RemoteSnapshot?> download() async {
    final request = http.Request('GET', objectUri)..headers.addAll(_headers);
    final response = await _send(client, request);
    if (response.statusCode == 404 || response.statusCode == 410) return null;
    if (response.statusCode != 200) {
      throw SyncException('webdav_http_${response.statusCode}');
    }
    return RemoteSnapshot(
      utf8.decode(response.bodyBytes, allowMalformed: false),
      etag: response.headers['etag'],
    );
  }

  @override
  Future<void> upload(String body) async {
    final request = http.Request('PUT', objectUri)
      ..headers.addAll(_headers)
      ..headers['Content-Type'] = 'application/json; charset=utf-8'
      ..bodyBytes = utf8.encode(body);
    final response = await _send(client, request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException('webdav_http_${response.statusCode}');
    }
  }
}

class S3SyncClient implements SyncRemoteClient {
  final SyncSettings settings;
  final http.Client client;
  final DateTime Function() clock;

  S3SyncClient(this.settings, this.client, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;

  Uri get objectUri {
    final base = _httpsUri(settings.endpoint);
    if (settings.bucket.trim().isEmpty) {
      throw const SyncException('missing_bucket');
    }
    final baseText = base.toString().replaceFirst(RegExp(r'/+$'), '');
    final objectPath = settings.remotePath
        .trim()
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .map(Uri.encodeComponent)
        .join('/');
    return Uri.parse(
      '$baseText/${Uri.encodeComponent(settings.bucket.trim())}/$objectPath',
    );
  }

  static String _dateStamp(DateTime time) =>
      '${time.year.toString().padLeft(4, '0')}'
      '${time.month.toString().padLeft(2, '0')}'
      '${time.day.toString().padLeft(2, '0')}';

  static String _amzDate(DateTime time) =>
      '${_dateStamp(time)}T'
      '${time.hour.toString().padLeft(2, '0')}'
      '${time.minute.toString().padLeft(2, '0')}'
      '${time.second.toString().padLeft(2, '0')}Z';

  Map<String, String> _signedHeaders(
    String method,
    Uri uri,
    List<int> payload,
  ) {
    final now = clock().toUtc();
    final date = _dateStamp(now);
    final amzDate = _amzDate(now);
    final payloadHash = sha256.convert(payload).toString();
    final host = uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
    final canonicalHeaders =
        'host:$host\nx-amz-content-sha256:$payloadHash\nx-amz-date:$amzDate\n';
    const signedHeaders = 'host;x-amz-content-sha256;x-amz-date';
    final canonicalRequest = [
      method,
      uri.path.isEmpty ? '/' : uri.path,
      '',
      canonicalHeaders,
      signedHeaders,
      payloadHash,
    ].join('\n');
    final scope = '$date/${settings.region}/s3/aws4_request';
    final stringToSign = [
      'AWS4-HMAC-SHA256',
      amzDate,
      scope,
      sha256.convert(utf8.encode(canonicalRequest)).toString(),
    ].join('\n');

    List<int> hmac(List<int> key, String value) =>
        Hmac(sha256, key).convert(utf8.encode(value)).bytes;
    final dateKey = hmac(utf8.encode('AWS4${settings.secretKey}'), date);
    final regionKey = hmac(dateKey, settings.region);
    final serviceKey = hmac(regionKey, 's3');
    final signingKey = hmac(serviceKey, 'aws4_request');
    final signature = Hmac(
      sha256,
      signingKey,
    ).convert(utf8.encode(stringToSign)).toString();

    return {
      'host': host,
      'x-amz-content-sha256': payloadHash,
      'x-amz-date': amzDate,
      'Authorization':
          'AWS4-HMAC-SHA256 '
          'Credential=${settings.accessKey}/$scope, '
          'SignedHeaders=$signedHeaders, Signature=$signature',
    };
  }

  Future<http.Response> _request(String method, [List<int>? payload]) async {
    if (settings.accessKey.isEmpty || settings.secretKey.isEmpty) {
      throw const SyncException('missing_s3_credentials');
    }
    final body = payload ?? <int>[];
    final uri = objectUri;
    final request = http.Request(method, uri)
      ..headers.addAll(_signedHeaders(method, uri, body));
    if (payload != null) {
      request
        ..headers['Content-Type'] = 'application/json; charset=utf-8'
        ..bodyBytes = payload;
    }
    return _send(client, request);
  }

  @override
  Future<RemoteSnapshot?> download() async {
    final response = await _request('GET');
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw SyncException('s3_http_${response.statusCode}');
    }
    return RemoteSnapshot(
      utf8.decode(response.bodyBytes),
      etag: response.headers['etag'],
    );
  }

  @override
  Future<void> upload(String body) async {
    final response = await _request('PUT', utf8.encode(body));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException('s3_http_${response.statusCode}');
    }
  }
}

class SupabaseSyncClient implements SyncRemoteClient {
  final SyncSettings settings;
  final http.Client client;

  SupabaseSyncClient(this.settings, this.client);

  Uri get _tableUri {
    final base = _httpsUri(settings.endpoint).toString();
    return Uri.parse(
      '${base.replaceFirst(RegExp(r'/+$'), '')}/rest/v1/ledger_snapshots',
    );
  }

  Map<String, String> get _headers => {
    'apikey': settings.apiKey,
    'Authorization': 'Bearer ${settings.apiKey}',
    'Content-Type': 'application/json',
  };

  @override
  Future<RemoteSnapshot?> download() async {
    if (settings.apiKey.isEmpty) {
      throw const SyncException('missing_supabase_key');
    }
    final uri = _tableUri.replace(
      queryParameters: {
        'id': 'eq.${settings.remotePath}',
        'select': 'payload,updated_at',
        'limit': '1',
      },
    );
    final request = http.Request('GET', uri)..headers.addAll(_headers);
    final response = await _send(client, request);
    if (response.statusCode != 200) {
      throw SyncException('supabase_http_${response.statusCode}');
    }
    final rows = jsonDecode(response.body);
    if (rows is! List || rows.isEmpty) return null;
    final row = rows.first;
    if (row is! Map<String, dynamic> || row['payload'] == null) return null;
    final payload = row['payload'];
    return RemoteSnapshot(
      payload is String ? payload : jsonEncode(payload),
      etag: row['updated_at'] as String?,
    );
  }

  @override
  Future<void> upload(String body) async {
    if (settings.apiKey.isEmpty) {
      throw const SyncException('missing_supabase_key');
    }
    final uri = _tableUri.replace(queryParameters: {'on_conflict': 'id'});
    final request = http.Request('POST', uri)
      ..headers.addAll(_headers)
      ..headers['Prefer'] = 'resolution=merge-duplicates,return=minimal'
      ..body = jsonEncode({
        'id': settings.remotePath,
        'payload': jsonDecode(body),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    final response = await _send(client, request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException('supabase_http_${response.statusCode}');
    }
  }
}

/// iCloud 零配置快照同步。文件操作由 iOS 原生 Ubiquity Documents 容器完成。
class ICloudSyncClient implements SyncRemoteClient {
  static const String channelName = 'ledger_in_hand/icloud';
  static const String remotePath = 'ledger-in-hand/backup.json';

  final MethodChannel channel;

  ICloudSyncClient({MethodChannel? channel})
    : channel = channel ?? const MethodChannel(channelName);

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await channel
          .invokeMethod<T>(method, arguments)
          .timeout(
            const Duration(seconds: 25),
            onTimeout: () => throw const SyncException('network_timeout'),
          );
    } on PlatformException catch (error) {
      final code = error.code.startsWith('icloud_')
          ? error.code
          : 'icloud_${error.code}';
      throw SyncException(code);
    } on MissingPluginException {
      throw const SyncException('icloud_unsupported');
    }
  }

  @override
  Future<RemoteSnapshot?> download() async {
    final result = await _invoke<Map<dynamic, dynamic>>('download');
    if (result == null) return null;
    final body = result['body'];
    if (body is! String) {
      throw const SyncException('icloud_invalid_snapshot');
    }
    return RemoteSnapshot(body, etag: result['etag'] as String?);
  }

  @override
  Future<void> upload(String body) => _invoke<void>('upload', body);
}

abstract interface class IncrementalSyncRemoteClient {
  Future<int> pushChanges(List<SyncOp> ops);
  Future<({int seq, List<SyncOp> ops})> pullChanges(int since);
}

// LedgerInHand Cloud：自托管服务（cloud/ 目录），Bearer 令牌 + 账本 ID
class LedgerCloudSyncClient
    implements SyncRemoteClient, IncrementalSyncRemoteClient {
  static const int changeBatchSize = 500;

  final SyncSettings settings;
  final http.Client client;

  LedgerCloudSyncClient(this.settings, this.client);

  Uri _ledgerUri(String resource) {
    final ledgerId = settings.remotePath.trim();
    if (ledgerId.isEmpty) throw const SyncException('missing_ledger_id');
    final base = _httpsUri(settings.endpoint)
        .toString()
        .replaceFirst(RegExp(r'/+$'), '');
    return Uri.parse(
      '$base/api/ledgers/${Uri.encodeComponent(ledgerId)}/$resource',
    );
  }

  Uri get snapshotUri => _ledgerUri('snapshot');

  Uri changesUri(int since) =>
      _ledgerUri('changes')
          .replace(queryParameters: {'since': '${since < 0 ? 0 : since}'});

  Map<String, String> get _headers {
    final token = settings.apiKey.trim();
    if (token.isEmpty) throw const SyncException('missing_ledger_token');
    return {'Accept': 'application/json', 'Authorization': 'Bearer $token'};
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException('ledger_cloud_http_${response.statusCode}');
    }
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // 统一转换为可展示的同步协议错误。
    }
    throw const SyncException('ledger_cloud_invalid_response');
  }

  @override
  Future<RemoteSnapshot?> download() async {
    final request = http.Request('GET', snapshotUri)..headers.addAll(_headers);
    final response = await _send(client, request);
    if (response.statusCode == 404 || response.statusCode == 410) return null;
    if (response.statusCode != 200) {
      throw SyncException('ledger_cloud_http_${response.statusCode}');
    }
    return RemoteSnapshot(
      utf8.decode(response.bodyBytes),
      etag: response.headers['etag'],
    );
  }

  @override
  Future<void> upload(String body) async {
    final request = http.Request('PUT', snapshotUri)
      ..headers.addAll(_headers)
      ..headers['Content-Type'] = 'application/json; charset=utf-8'
      ..bodyBytes = utf8.encode(body);
    final response = await _send(client, request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException('ledger_cloud_http_${response.statusCode}');
    }
  }

  @override
  Future<int> pushChanges(List<SyncOp> ops) async {
    var latestSeq = 0;
    for (var start = 0; start < ops.length; start += changeBatchSize) {
      final end = start + changeBatchSize < ops.length
          ? start + changeBatchSize
          : ops.length;
      final request = http.Request('POST', _ledgerUri('changes'))
        ..headers.addAll(_headers)
        ..headers['Content-Type'] = 'application/json; charset=utf-8'
        ..body = jsonEncode({
          'deviceId': settings.deviceId,
          'ops': ops.sublist(start, end).map((op) => op.toJson()).toList(),
        });
      final decoded = _decodeResponse(await _send(client, request));
      final seq = (decoded['seq'] as num?)?.toInt();
      if (seq == null) {
        throw const SyncException('ledger_cloud_invalid_response');
      }
      latestSeq = seq;
    }
    return latestSeq;
  }

  @override
  Future<({int seq, List<SyncOp> ops})> pullChanges(int since) async {
    final request = http.Request('GET', changesUri(since))
      ..headers.addAll(_headers);
    final decoded = _decodeResponse(await _send(client, request));
    final seq = (decoded['seq'] as num?)?.toInt();
    final rawOps = decoded['ops'];
    if (seq == null || rawOps is! List) {
      throw const SyncException('ledger_cloud_invalid_response');
    }
    try {
      return (
        seq: seq,
        ops: rawOps
            .map((raw) => SyncOp.fromJson(raw as Map<String, dynamic>))
            .toList(),
      );
    } catch (_) {
      throw const SyncException('ledger_cloud_invalid_response');
    }
  }
}

class IncrementalSyncResult {
  final int pushed;
  final int pulled;
  final int applied;
  final int seq;

  const IncrementalSyncResult({
    required this.pushed,
    required this.pulled,
    required this.applied,
    required this.seq,
  });
}

/// LedgerInHand Cloud 增量同步：本地差异推送后，从旧游标拉取并合并。
class IncrementalSyncService {
  final AppStore store;
  final IncrementalSyncRemoteClient client;
  final DateTime Function() clock;

  IncrementalSyncService(
    this.store, {
    IncrementalSyncRemoteClient? client,
    DateTime Function()? clock,
  }) : client =
           client ?? LedgerCloudSyncClient(store.syncSettings, http.Client()),
       clock = clock ?? DateTime.now;

  Future<SyncOp> _encodeOp(SyncOp op) async {
    final settings = store.syncSettings;
    if (op.isDelete || op.payload == null || !settings.encryptSnapshot) {
      return op;
    }
    final encrypted = await EncryptedSnapshotCodec.encrypt(
      jsonEncode(op.payload),
      password: settings.encryptionPassword,
      deviceId: settings.deviceId,
      updatedAt: op.updatedAt,
    );
    return op.copyWith(payload: {'encrypted': true, 'body': encrypted});
  }

  Future<SyncOp> _decodeOp(SyncOp op) async {
    final payload = op.payload;
    if (op.isDelete || payload == null || payload['encrypted'] != true) {
      return op;
    }
    final body = payload['body'];
    final raw = body is String
        ? body
        : body is Map<String, dynamic>
        ? jsonEncode(body)
        : null;
    if (raw == null) throw const SyncException('invalid_change_payload');
    final plaintext = await EncryptedSnapshotCodec.decrypt(
      raw,
      password: store.syncSettings.encryptionPassword,
    );
    try {
      final decoded = jsonDecode(plaintext);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      return op.copyWith(payload: decoded);
    } catch (_) {
      throw const SyncException('invalid_change_payload');
    }
  }

  Future<IncrementalSyncResult> sync() async {
    final watch = Stopwatch()..start();
    final since = store.syncSettings.lastChangeSeq;
    final pending = store.pendingSyncOps(now: clock().toUtc());
    final outgoing = <SyncOp>[];
    for (final op in pending) {
      outgoing.add(await _encodeOp(op));
    }

    try {
      final pushedSeq = await client.pushChanges(outgoing);
      final page = await client.pullChanges(since);
      final incoming = <SyncOp>[];
      for (final op in page.ops) {
        incoming.add(await _decodeOp(op));
      }
      final applied = await store.applySyncOps(incoming);
      final seq = pushedSeq > page.seq ? pushedSeq : page.seq;
      await store.markChangesSynced(seq);
      PerfMetrics.instance.lastSyncMs = watch.elapsedMilliseconds;
      PerfMetrics.instance.lastSyncResult =
          'push ${pending.length} / pull ${page.ops.length}';
      return IncrementalSyncResult(
        pushed: pending.length,
        pulled: page.ops.length,
        applied: applied,
        seq: seq,
      );
    } catch (e) {
      PerfMetrics.instance.lastSyncMs = watch.elapsedMilliseconds;
      PerfMetrics.instance.lastSyncResult = 'failed: $e';
      rethrow;
    }
  }
}

class SyncRemoteClientFactory {
  static SyncRemoteClient create(
    SyncSettings settings, {
    http.Client? httpClient,
    DateTime Function()? clock,
    Future<void> Function()? onTokensChanged,
  }) {
    final client = httpClient ?? http.Client();
    switch (settings.provider) {
      case 'webdav':
        return WebDavSyncClient(settings, client);
      case 's3':
        return S3SyncClient(settings, client, clock: clock);
      case 'supabase':
        return SupabaseSyncClient(settings, client);
      case 'ledgerCloud':
        return LedgerCloudSyncClient(settings, client);
      case 'icloud':
        return ICloudSyncClient();
      case 'aliyunpan':
        return AliyunPanSyncClient(settings, client,
            onTokensChanged: onTokensChanged);
      case 'baidupan':
        return BaiduPanSyncClient(settings, client,
            onTokensChanged: onTokensChanged);
      default:
        throw const SyncException('provider_not_ready');
    }
  }
}

class CloudSyncService {
  final AppStore store;
  final SyncRemoteClient client;

  CloudSyncService(this.store, {SyncRemoteClient? client})
    : client = client ??
          SyncRemoteClientFactory.create(
            store.syncSettings,
            onTokensChanged: store.persistSyncSettings,
          );

  Future<RemoteSnapshot?> fetchRemote() => client.download();

  Future<String> _encodeOutgoing() async {
    final body = store.exportSyncSnapshot(updatedAt: DateTime.now().toUtc());
    final settings = store.syncSettings;
    if (!settings.encryptSnapshot) return body;
    return EncryptedSnapshotCodec.encrypt(
      body,
      password: settings.encryptionPassword,
      deviceId: settings.deviceId,
      updatedAt: SyncSnapshotCodec.updatedAt(body),
    );
  }

  Future<String> _decodeIncoming(RemoteSnapshot snapshot) async {
    if (!EncryptedSnapshotCodec.isEncrypted(snapshot.body)) {
      return snapshot.body;
    }
    return EncryptedSnapshotCodec.decrypt(
      snapshot.body,
      password: store.syncSettings.encryptionPassword,
    );
  }

  Future<void> upload({bool force = false}) async {
    if (!force) {
      final remote = await client.download();
      final remoteTime = remote?.updatedAt;
      final lastSeen = store.syncSettings.lastRemoteTime;
      if (remoteTime != null &&
          (lastSeen == null || remoteTime.isAfter(lastSeen))) {
        throw SyncConflictException(remoteTime);
      }
    }
    final body = await _encodeOutgoing();
    await client.upload(body);
    await store.markSynced(
      SyncSnapshotCodec.updatedAt(body) ?? DateTime.now().toUtc(),
    );
  }

  Future<void> applyRemote(RemoteSnapshot snapshot) async {
    final plaintext = await _decodeIncoming(snapshot);
    await store.importSyncSnapshot(plaintext);
    await store.markSynced(snapshot.updatedAt ?? DateTime.now().toUtc());
  }
}
