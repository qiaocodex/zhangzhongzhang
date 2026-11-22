import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ledger_in_hand/core/sync_service.dart';
import 'package:ledger_in_hand/core/sync_settings.dart';

SyncSettings _settings({
  String endpoint = 'https://ledger.example.com',
  String token = 'token-123',
  String ledgerId = '81f7c39a-0000-4000-8000-000000000001',
}) => SyncSettings(
  provider: 'ledgerCloud',
  endpoint: endpoint,
  apiKey: token,
  remotePath: ledgerId,
);

void main() {
  test('reads the shared ledger snapshot with a Bearer token', () async {
    final snapshot = {
      'format': 'ledger-in-hand-sync',
      'version': 1,
      'updatedAt': '2026-11-20T00:00:00.000Z',
      'data': {'accounts': [], 'transactions': []},
    };
    final client = MockClient((request) async {
      expect(
        request.url.toString(),
        'https://ledger.example.com/api/ledgers/'
        '81f7c39a-0000-4000-8000-000000000001/snapshot',
      );
      expect(request.method, 'GET');
      expect(request.headers['Authorization'], 'Bearer token-123');
      return http.Response(
        jsonEncode(snapshot),
        200,
        headers: {'etag': '"abc123"'},
      );
    });

    final remote = LedgerCloudSyncClient(_settings(), client);
    final result = await remote.download();
    expect(result, isNotNull);
    expect(jsonDecode(result!.body), snapshot);
    expect(result.etag, '"abc123"');
    expect(result.updatedAt, DateTime.utc(2026, 11, 20));
  });

  test('returns null when the ledger has no snapshot yet', () async {
    final remote = LedgerCloudSyncClient(
      _settings(),
      MockClient(
        (_) async => http.Response('{"error":"snapshot_not_found"}', 404),
      ),
    );
    expect(await remote.download(), isNull);
  });

  test('uploads the snapshot as the raw JSON body', () async {
    const body = '{"format":"ledger-in-hand-sync","data":{"tags":[]}}';
    String? uploaded;
    final client = MockClient((request) async {
      expect(request.method, 'PUT');
      expect(request.headers['Authorization'], 'Bearer token-123');
      expect(request.headers['Content-Type'], contains('application/json'));
      uploaded = utf8.decode(request.bodyBytes);
      return http.Response('{"updatedAt":"2026-11-20T00:00:00.000Z"}', 200);
    });

    await LedgerCloudSyncClient(_settings(), client).upload(body);
    expect(uploaded, body);
  });

  test('surfaces server errors with a stable code', () async {
    final remote = LedgerCloudSyncClient(
      _settings(),
      MockClient((_) async => http.Response('{"error":"invalid_token"}', 401)),
    );
    await expectLater(
      remote.download(),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'ledger_cloud_http_401',
        ),
      ),
    );
  });

  test('requires an access token and a ledger id', () async {
    expect(
      () => LedgerCloudSyncClient(
        _settings(token: '  '),
        MockClient((_) async => http.Response('', 200)),
      ).snapshotUri,
      returnsNormally,
    );
    await expectLater(
      LedgerCloudSyncClient(
        _settings(token: '  '),
        MockClient((_) async => http.Response('', 200)),
      ).download(),
      throwsA(
        isA<SyncException>().having(
          (e) => e.code,
          'code',
          'missing_ledger_token',
        ),
      ),
    );
    expect(
      () => LedgerCloudSyncClient(
        _settings(ledgerId: ''),
        MockClient((_) async => http.Response('', 200)),
      ).snapshotUri,
      throwsA(
        isA<SyncException>().having((e) => e.code, 'code', 'missing_ledger_id'),
      ),
    );
  });

  test('factory wires ledgerCloud and reports it as supported', () {
    final client = SyncRemoteClientFactory.create(
      _settings(),
      httpClient: MockClient((_) async => http.Response('', 200)),
    );
    expect(client, isA<LedgerCloudSyncClient>());
    expect(_settings().isSupported, isTrue);
  });
}
