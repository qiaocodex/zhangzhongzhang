import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/encrypted_snapshot.dart';
import 'package:ledger_in_hand/core/key_value_store.dart';
import 'package:ledger_in_hand/core/models.dart';
import 'package:ledger_in_hand/core/sync_changes.dart';
import 'package:ledger_in_hand/core/sync_service.dart';
import 'package:ledger_in_hand/core/sync_settings.dart';
import 'package:ledger_in_hand/core/sync_snapshot.dart';

class _FakeRemoteClient implements SyncRemoteClient {
  _FakeRemoteClient(this.remote);

  RemoteSnapshot? remote;
  String? uploadedBody;
  int uploadCount = 0;

  @override
  Future<RemoteSnapshot?> download() async => remote;

  @override
  Future<void> upload(String body) async {
    uploadedBody = body;
    uploadCount++;
  }
}

class _FakeIncrementalClient implements IncrementalSyncRemoteClient {
  final ops = <SyncOp>[];
  final batches = <int>[];
  int seq = 0;

  @override
  Future<int> pushChanges(List<SyncOp> incoming) async {
    if (incoming.isEmpty) return 0;
    batches.add(incoming.length);
    for (final op in incoming) {
      seq++;
      ops.add(op.copyWith(seq: seq));
    }
    return seq;
  }

  @override
  Future<({int seq, List<SyncOp> ops})> pullChanges(int since) async =>
      (seq: seq, ops: ops.where((op) => op.seq > since).toList());
}

class _MemoryKeyValueStore extends KeyValueStore {
  final values = <String, String>{};

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> remove(String key) async => values.remove(key);

  @override
  Future<void> setString(String key, String value) async => values[key] = value;
}

AppData _syncFixture() => AppData(
  ledgers: [
    Ledger(id: 'ledger', name: '共享账本', createdAt: DateTime.utc(2026, 1, 1)),
  ],
  accounts: [
    Account(
      id: 'account',
      ledgerId: 'ledger',
      name: '现金',
      createdAt: DateTime.utc(2026, 1, 1),
    ),
  ],
);

Future<AppStore> _newIncrementalStore(String deviceId) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(storage: _MemoryKeyValueStore());
  await store.init();
  store.data = _syncFixture();
  store.currentLedgerId = 'ledger';
  await store.updateSyncSettings((s) => s.deviceId = deviceId);
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WebDAV sync', () {
    test(
      'uses Basic Auth and downloads/uploads the configured object',
      () async {
        final settings = SyncSettings(
          endpoint: 'https://example.com/dav/',
          username: 'user',
          password: 'pass',
        );
        String? uploaded;
        final client = MockClient((request) async {
          expect(
            request.url.toString(),
            'https://example.com/dav/ledger-in-hand/backup.json',
          );
          expect(
            request.headers['Authorization'],
            'Basic ${base64Encode(utf8.encode('user:pass'))}',
          );
          if (request.method == 'GET') {
            return http.Response(
              '{"remote":true}',
              200,
              headers: {'etag': 'v1'},
            );
          }
          if (request.method == 'PUT') {
            uploaded = utf8.decode(request.bodyBytes);
            expect(
              request.headers['Content-Type'],
              contains('application/json'),
            );
            return http.Response('', 201);
          }
          fail('Unexpected method: ${request.method}');
        });
        final remote = WebDavSyncClient(settings, client);

        final snapshot = await remote.download();
        expect(snapshot?.body, '{"remote":true}');
        expect(snapshot?.etag, 'v1');
        await remote.upload('{"local":true}');
        expect(uploaded, '{"local":true}');
      },
    );

    test('returns null when the remote backup does not exist', () async {
      final client = WebDavSyncClient(
        SyncSettings(endpoint: 'https://example.com/dav/'),
        MockClient((_) async => http.Response('', 404)),
      );
      expect(await client.download(), isNull);
    });
  });

  group('S3 sync', () {
    test('builds path-style URLs and deterministic SigV4 headers', () async {
      final settings = SyncSettings(
        provider: 's3',
        endpoint: 'https://account.r2.cloudflarestorage.com',
        bucket: 'ledger',
        region: 'auto',
        accessKey: 'access',
        secretKey: 'secret',
        remotePath: 'folder/backup file.json',
      );
      const body = '{"local":true}';
      final client = MockClient((request) async {
        expect(
          request.url.toString(),
          'https://account.r2.cloudflarestorage.com/ledger/folder/backup%20file.json',
        );
        expect(request.headers['x-amz-date'], '20261119T123456Z');
        expect(
          request.headers['Authorization'],
          startsWith(
            'AWS4-HMAC-SHA256 Credential=access/20261119/auto/s3/aws4_request, ',
          ),
        );
        expect(
          request.headers['Authorization'],
          contains('SignedHeaders=host;x-amz-content-sha256;x-amz-date'),
        );
        expect(
          RegExp(r'Signature=[0-9a-f]{64}$')
              .hasMatch(request.headers['Authorization']!),
          isTrue,
        );
        if (request.method == 'GET') {
          expect(
            request.headers['x-amz-content-sha256'],
            sha256.convert(<int>[]).toString(),
          );
          return http.Response('{"remote":true}', 200);
        }
        if (request.method == 'PUT') {
          expect(utf8.decode(request.bodyBytes), body);
          expect(
            request.headers['x-amz-content-sha256'],
            sha256.convert(utf8.encode(body)).toString(),
          );
          return http.Response('', 200);
        }
        fail('Unexpected method: ${request.method}');
      });
      final remote = S3SyncClient(
        settings,
        client,
        clock: () => DateTime.utc(2026, 11, 19, 12, 34, 56),
      );

      expect((await remote.download())?.body, '{"remote":true}');
      await remote.upload(body);
    });
  });

  group('Supabase sync', () {
    test('queries one snapshot and upserts by sync ID', () async {
      final settings = SyncSettings(
        provider: 'supabase',
        endpoint: 'https://project.supabase.co',
        apiKey: 'api-key',
        remotePath: 'my-private-ledger',
      );
      final payload = {
        'format': SyncSnapshotCodec.format,
        'version': 1,
        'updatedAt': '2026-11-19T00:00:00.000Z',
        'data': {'version': 1},
      };
      var uploaded = false;
      final client = MockClient((request) async {
        expect(request.url.path, '/rest/v1/ledger_snapshots');
        expect(request.headers['apikey'], 'api-key');
        expect(request.headers['Authorization'], 'Bearer api-key');
        if (request.method == 'GET') {
          expect(request.url.queryParameters['id'], 'eq.my-private-ledger');
          expect(request.url.queryParameters['select'], 'payload,updated_at');
          expect(request.url.queryParameters['limit'], '1');
          return http.Response(
            jsonEncode([
              {'payload': payload, 'updated_at': '2026-11-19T00:00:00Z'},
            ]),
            200,
          );
        }
        if (request.method == 'POST') {
          expect(request.url.queryParameters['on_conflict'], 'id');
          expect(
            request.headers['Prefer'],
            'resolution=merge-duplicates,return=minimal',
          );
          final row = jsonDecode(request.body) as Map<String, dynamic>;
          expect(row['id'], 'my-private-ledger');
          expect(row['payload'], payload);
          expect(row['updated_at'], isNotNull);
          uploaded = true;
          return http.Response('', 201);
        }
        fail('Unexpected method: ${request.method}');
      });
      final remote = SupabaseSyncClient(settings, client);

      final snapshot = await remote.download();
      expect(jsonDecode(snapshot!.body), payload);
      await remote.upload(jsonEncode(payload));
      expect(uploaded, isTrue);
    });

    test('returns null for an empty query result', () async {
      final client = SupabaseSyncClient(
        SyncSettings(
          provider: 'supabase',
          endpoint: 'https://project.supabase.co',
          apiKey: 'api-key',
        ),
        MockClient((_) async => http.Response('[]', 200)),
      );
      expect(await client.download(), isNull);
    });
  });

  test(
    'CloudSyncService detects conflicts and allows explicit overwrite',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore();
      await store.init();
      final lastSeen = DateTime.utc(2026, 11, 18);
      await store.markSynced(lastSeen);
      final remoteBody = SyncSnapshotCodec.encode(
        store.data.toJson(),
        deviceId: 'other-device',
        updatedAt: DateTime.utc(2026, 11, 19),
      );
      final client = _FakeRemoteClient(RemoteSnapshot(remoteBody));
      final service = CloudSyncService(store, client: client);

      await expectLater(
        service.upload(),
        throwsA(isA<SyncConflictException>()),
      );
      expect(client.uploadCount, 0);

      await service.upload(force: true);
      expect(client.uploadCount, 1);
      final uploadedAt = SyncSnapshotCodec.updatedAt(client.uploadedBody!);
      expect(uploadedAt, isNotNull);
      expect(store.syncSettings.lastRemoteTime, uploadedAt);
    },
  );

  test(
    'CloudSyncService uploads encrypted snapshot and can restore it',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore();
      await store.init();
      await store.updateSyncSettings((s) {
        s.encryptSnapshot = true;
        s.encryptionPassword = 'local-passphrase';
      });

      final client = _FakeRemoteClient(null);
      final service = CloudSyncService(store, client: client);
      await service.upload(force: true);

      expect(client.uploadedBody, isNotNull);
      expect(EncryptedSnapshotCodec.isEncrypted(client.uploadedBody!), isTrue);
      expect(client.uploadedBody, isNot(contains('"accounts"')));

      client.remote = RemoteSnapshot(client.uploadedBody!);
      await service.applyRemote(client.remote!);
      expect(store.syncSettings.lastRemoteTime, isNotNull);
    },
  );

  test(
    'SyncChangeEngine only diffs changed records and resolves timestamps',
    () {
      final baseline = _syncFixture()
        ..tags.add(TagItem(id: 'old-tag', name: '待删除'));
      final current = _syncFixture();
      current.accounts.single.name = '新账户名';
      final now = DateTime.utc(2026, 11, 22, 12);

      final diff = SyncChangeEngine.diff(
        baseline: baseline.toJson(),
        current: current.toJson(),
        now: now,
        deviceId: 'phone-a',
      );

      expect(diff, hasLength(2));
      expect(
        diff.map((op) => op.key),
        containsAll(<String>['accounts:account', 'tags:old-tag']),
      );
      expect(diff.singleWhere((op) => op.entity == 'accounts').op, 'put');
      expect(diff.singleWhere((op) => op.entity == 'accounts').updatedAt, now);
      expect(diff.singleWhere((op) => op.entity == 'tags').op, 'delete');

      final data = _syncFixture();
      final clocks = <String, String>{
        'accounts:account': '2026-11-22T12:00:00.000Z',
      };
      SyncOp accountPut(String name, int hour, int seq) => SyncOp(
        entity: 'accounts',
        id: 'account',
        op: 'put',
        payload: (_syncFixture().accounts.single..name = name).toJson(),
        updatedAt: DateTime.utc(2026, 11, 22, hour),
        seq: seq,
      );
      final applied = SyncChangeEngine.apply(data, [
        accountPut('较新修改', 13, 2),
        accountPut('过期修改', 11, 1),
      ], clocks);
      expect(applied, 1);
      expect(data.accounts.single.name, '较新修改');

      final staleDelete = SyncOp(
        entity: 'accounts',
        id: 'account',
        op: 'delete',
        updatedAt: DateTime.utc(2026, 11, 22, 12),
        seq: 3,
      );
      expect(SyncChangeEngine.apply(data, [staleDelete], clocks), 0);
      expect(data.accounts, hasLength(1));
    },
  );

  test('LedgerCloudSyncClient batches changes and reads the cursor', () async {
    final settings = SyncSettings(
      provider: 'ledgerCloud',
      endpoint: 'https://cloud.example.com',
      apiKey: 'token',
      remotePath: 'ledger-id',
      deviceId: 'phone-a',
    );
    final batches = <int>[];
    var accepted = 0;
    final mock = MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer token');
      if (request.method == 'POST') {
        expect(request.url.path, '/api/ledgers/ledger-id/changes');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['deviceId'], 'phone-a');
        final ops = body['ops'] as List;
        batches.add(ops.length);
        accepted += ops.length;
        return http.Response(
          jsonEncode({'seq': accepted, 'accepted': ops.length}),
          200,
        );
      }
      expect(request.method, 'GET');
      expect(request.url.queryParameters['since'], '7');
      return http.Response(
        jsonEncode({
          'seq': accepted,
          'ops': [
            SyncOp(
              entity: 'accounts',
              id: 'remote-account',
              op: 'delete',
              updatedAt: DateTime.utc(2026, 11, 22),
              seq: accepted,
              deviceId: 'phone-b',
            ).toJson(),
          ],
        }),
        200,
      );
    });
    final client = LedgerCloudSyncClient(settings, mock);
    final ops = List.generate(
      1001,
      (index) => SyncOp(
        entity: 'accounts',
        id: 'account-$index',
        op: 'delete',
        updatedAt: DateTime.utc(2026, 11, 22),
      ),
    );

    expect(await client.pushChanges(ops), 1001);
    expect(batches, [500, 500, 1]);
    expect(await client.pushChanges(const []), 0);
    final page = await client.pullChanges(7);
    expect(page.seq, 1001);
    expect(page.ops.single.key, 'accounts:remote-account');
    expect(page.ops.single.deviceId, 'phone-b');
  });

  group('iCloud sync', () {
    test('downloads and uploads through the zero-configuration native channel', () async {
      const body =
          '{"format":"ledger-in-hand-sync","updatedAt":"2026-11-22T00:00:00.000Z"}';
      final client = ICloudSyncClient();
      String? uploaded;
      client.channel.setMockMethodCallHandler((call) async {
        switch (call.method) {
          case 'download':
            expect(call.arguments, isNull);
            return {'body': body, 'etag': '2026-11-22T00:00:01Z'};
          case 'upload':
            uploaded = call.arguments as String;
            return null;
          default:
            fail('Unexpected method: ${call.method}');
        }
      });
      addTearDown(() => client.channel.setMockMethodCallHandler(null));

      final remote = await client.download();
      expect(remote?.body, body);
      expect(remote?.etag, '2026-11-22T00:00:01Z');
      expect(remote?.updatedAt, DateTime.utc(2026, 11, 22));
      await client.upload(body);
      expect(uploaded, body);
      expect(ICloudSyncClient.remotePath, 'ledger-in-hand/backup.json');
    });

    test(
      'returns null when iCloud has no backup and rejects malformed data',
      () async {
        final client = ICloudSyncClient();
        client.channel.setMockMethodCallHandler((call) async => null);
        expect(await client.download(), isNull);

        client.channel.setMockMethodCallHandler((call) async => {'etag': 'v1'});
        await expectLater(
          client.download(),
          throwsA(
            isA<SyncException>().having(
              (error) => error.code,
              'code',
              'icloud_invalid_snapshot',
            ),
          ),
        );
        addTearDown(() => client.channel.setMockMethodCallHandler(null));
      },
    );

    test('normalizes native failures and unsupported platforms', () async {
      final client = ICloudSyncClient();
      client.channel.setMockMethodCallHandler(
        (call) async => throw PlatformException(code: 'icloud_unavailable'),
      );
      await expectLater(
        client.download(),
        throwsA(
          isA<SyncException>().having(
            (error) => error.code,
            'code',
            'icloud_unavailable',
          ),
        ),
      );
      client.channel.setMockMethodCallHandler(null);
      await expectLater(
        client.upload('{}'),
        throwsA(
          isA<SyncException>().having(
            (error) => error.code,
            'code',
            'icloud_unsupported',
          ),
        ),
      );
    });

    test('factory reports iCloud as a supported provider', () {
      final settings = SyncSettings(provider: 'icloud');
      expect(SyncRemoteClientFactory.create(settings), isA<ICloudSyncClient>());
      expect(settings.isSupported, isTrue);
    });
  });

  test('Changing the sync target resets its cursor and baseline', () async {
    final store = await _newIncrementalStore('phone-a');
    await store.updateSyncSettings((s) {
      s.lastChangeSeq = 9;
      s.syncBaseline = '{"ledgers":[]}';
      s.recordClocks['accounts:account'] = '2026-11-22T00:00:00.000Z';
      s.lastSyncAt = '2026-11-22T00:00:00.000Z';
    });

    await store.updateSyncSettings((s) => s.remotePath = 'another-ledger');

    expect(store.syncSettings.lastChangeSeq, 0);
    expect(store.syncSettings.syncBaseline, isNull);
    expect(store.syncSettings.recordClocks, isEmpty);
    expect(store.syncSettings.lastSyncAt, isNull);
  });

  test(
    'IncrementalSyncService syncs two devices with encrypted payloads',
    () async {
      final a = await _newIncrementalStore('phone-a');
      final b = await _newIncrementalStore('phone-b');
      for (final store in [a, b]) {
        await store.updateSyncSettings((s) {
          s.encryptSnapshot = true;
          s.encryptionPassword = 'shared-passphrase';
        });
      }
      // B 已完成初始配对，首轮只拉取，不上传本机初始数据。
      await b.updateSyncSettings(
        (s) => s.syncBaseline = jsonEncode(b.data.toJson()),
      );
      final remote = _FakeIncrementalClient();
      final syncClock = DateTime.utc(2026, 11, 23);
      final serviceA = IncrementalSyncService(
        a,
        client: remote,
        clock: () => syncClock,
      );
      final serviceB = IncrementalSyncService(
        b,
        client: remote,
        clock: () => syncClock,
      );

      final initial = await serviceA.sync();
      expect(initial.pushed, 2);
      expect(remote.ops, hasLength(2));
      await serviceB.sync();
      expect(b.data.ledgers.single.name, '共享账本');

      await a.addTxn(
        Txn(
          id: 'secret-txn',
          ledgerId: 'ledger',
          accountId: 'account',
          type: TxnType.expense,
          amount: 42.5,
          date: DateTime.utc(2026, 11, 22),
          note: '机密咖啡',
          createdAt: DateTime.utc(2026, 11, 22, 9),
          updatedAt: DateTime.utc(2026, 11, 22, 9),
        ),
      );
      await serviceA.sync();
      final encryptedTxn = remote.ops.last;
      expect(encryptedTxn.payload?['encrypted'], isTrue);
      expect(jsonEncode(remote.ops), isNot(contains('机密咖啡')));
      expect(jsonEncode(remote.ops), isNot(contains('共享账本')));

      final received = await serviceB.sync();
      expect(received.pushed, 0);
      expect(b.data.transactions.single.note, '机密咖啡');
      expect(b.data.transactions.single.amount, 42.5);
      expect(b.syncSettings.lastChangeSeq, 3);

      await b.deleteTxn('secret-txn');
      await serviceB.sync();
      await serviceA.sync();
      expect(a.data.transactions, isEmpty);

      final idle = await serviceA.sync();
      expect(idle.pushed, 0);
      expect(idle.pulled, 0);
      expect(idle.seq, 4);
    },
  );
}
