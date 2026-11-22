import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ledger_in_hand/core/pan_sync_clients.dart';
import 'package:ledger_in_hand/core/sync_service.dart';
import 'package:ledger_in_hand/core/sync_settings.dart';

const _payload = '{"format":"ledger-in-hand-sync","data":{"v":42}}';

void main() {
  group('AliyunPanSyncClient', () {
    test('上传：刷新令牌轮换 → 建目录 → 建文件 → PUT → 完成', () async {
      final settings = SyncSettings()
        ..provider = 'aliyunpan'
        ..refreshToken = 'RT1'
        ..appId = 'app1'
        ..appSecret = 'sec1'
        ..remotePath = 'ledger-in-hand/backup.json';
      var tokensChanged = 0;
      final requests = <http.Request>[];

      final client = MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (path == '/oauth/access_token') {
          expect(jsonDecode(request.body)['refresh_token'], 'RT1');
          return http.Response(
            jsonEncode({
              'access_token': 'AT1',
              'refresh_token': 'RT2',
              'expires_in': 7200,
            }),
            200,
          );
        }
        if (path == '/adrive/v1.0/user/getDriveInfo') {
          return http.Response(
            jsonEncode({'default_drive_id': 'drive1'}),
            200,
          );
        }
        if (path == '/adrive/v1.0/openFile/list') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          // 根目录列表（找 ledger-in-hand 文件夹）返回已存在的文件夹；
          // 文件夹内列表（找 backup.json）返回空。
          if (body['parent_file_id'] == 'root') {
            return http.Response(
              jsonEncode({
                'items': [
                  {'file_id': 'folder1', 'name': 'ledger-in-hand', 'type': 'folder'},
                ],
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'items': []}), 200);
        }
        if (path == '/adrive/v1.0/openFile/create') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['type'] == 'folder') {
            return http.Response(
              jsonEncode({'file_id': 'folder1'}),
              200,
            );
          }
          expect(body['drive_id'], 'drive1');
          expect(body['size'], utf8.encode(_payload).length);
          return http.Response(
            jsonEncode({
              'file_id': 'file1',
              'upload_id': 'up1',
              'part_info_list': [
                {
                  'part_number': 1,
                  'upload_url': 'http://mock.local/upload-part',
                },
              ],
            }),
            200,
          );
        }
        if (path == '/upload-part') {
          expect(request.bodyBytes, utf8.encode(_payload));
          return http.Response('', 200);
        }
        if (path == '/adrive/v1.0/openFile/complete') {
          return http.Response(
            jsonEncode({'return_file': {'file_id': 'file1'}}),
            200,
          );
        }
        fail('unexpected request: $path');
      });

      final pan = AliyunPanSyncClient(
        settings,
        client,
        onTokensChanged: () async => tokensChanged++,
      );
      await pan.upload(_payload);

      // 令牌轮换 + driveId 缓存各触发一次持久化
      expect(tokensChanged, 2);
      expect(settings.refreshToken, 'RT2');
      expect(settings.driveId, 'drive1');
      expect(
        requests.any((r) => r.url.path == '/adrive/v1.0/openFile/complete'),
        isTrue,
      );
    });

    test('下载：列表找到文件 → 取下载地址 → 拉取内容', () async {
      final settings = SyncSettings()
        ..provider = 'aliyunpan'
        ..refreshToken = 'RT1'
        ..appId = 'app1'
        ..appSecret = 'sec1'
        ..driveId = 'drive1'
        ..remotePath = 'backup.json';

      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/oauth/access_token') {
          return http.Response(jsonEncode({'access_token': 'AT1'}), 200);
        }
        if (path == '/adrive/v1.0/openFile/list') {
          return http.Response(
            jsonEncode({
              'items': [
                {'file_id': 'file1', 'name': 'backup.json', 'type': 'file'},
              ],
            }),
            200,
          );
        }
        if (path == '/adrive/v1.0/openFile/get_download_url') {
          return http.Response(
            jsonEncode({'url': 'http://mock.local/file-content'}),
            200,
          );
        }
        if (path == '/file-content') {
          return http.Response(_payload, 200);
        }
        fail('unexpected request: $path');
      });

      final remote = await AliyunPanSyncClient(settings, client).download();
      expect(remote, isNotNull);
      expect(remote!.body, _payload);
    });

    test('下载：文件不存在返回 null', () async {
      final settings = SyncSettings()
        ..provider = 'aliyunpan'
        ..refreshToken = 'RT1'
        ..appId = 'app1'
        ..appSecret = 'sec1'
        ..driveId = 'drive1'
        ..remotePath = 'backup.json';

      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/oauth/access_token') {
          return http.Response(jsonEncode({'access_token': 'AT1'}), 200);
        }
        if (path == '/adrive/v1.0/openFile/list') {
          return http.Response(jsonEncode({'items': []}), 200);
        }
        fail('unexpected request: $path');
      });

      expect(await AliyunPanSyncClient(settings, client).download(), isNull);
    });

    test('无刷新令牌时回退 apiKey 访问令牌，都没有则报错', () async {
      final settings = SyncSettings()
        ..provider = 'aliyunpan'
        ..apiKey = 'pasted-token'
        ..driveId = 'drive1'
        ..remotePath = 'backup.json';
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/adrive/v1.0/openFile/list') {
          expect(
            request.headers['Authorization'],
            'Bearer pasted-token',
          );
          return http.Response(jsonEncode({'items': []}), 200);
        }
        fail('unexpected request: $path');
      });
      expect(
        await AliyunPanSyncClient(settings, client).download(),
        isNull,
      );

      final empty = SyncSettings()..provider = 'aliyunpan';
      expect(
        () => AliyunPanSyncClient(empty, MockClient((_) async {
          throw StateError('should not be called');
        })).download(),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            contains('pan_missing_token'),
          ),
        ),
      );
    });
  });

  group('BaiduPanSyncClient', () {
    test('上传：刷新令牌 → 预上传 → 分片 → 创建（路径自动归一到 /apps/）', () async {
      final settings = SyncSettings()
        ..provider = 'baidupan'
        ..refreshToken = 'BRT1'
        ..appId = 'bk1'
        ..appSecret = 'bs1'
        ..remotePath = 'backup.json';
      var tokensChanged = 0;

      final client = MockClient((request) async {
        final query = request.url.queryParameters;
        if (request.url.host == 'openapi.baidu.com') {
          expect(query['refresh_token'], 'BRT1');
          return http.Response(
            jsonEncode({
              'access_token': 'BAT1',
              'refresh_token': 'BRT2',
              'expires_in': 2592000,
            }),
            200,
          );
        }
        if (request.url.host == 'pan.baidu.com' &&
            query['method'] == 'precreate') {
          expect(request.body, contains('path=/apps/ledger_in_hand/backup.json'));
          expect(query['access_token'], 'BAT1');
          return http.Response(
            jsonEncode({'uploadid': 'up1', 'return_type': 2}),
            200,
          );
        }
        if (request.url.host == 'd.pcs.baidu.com' &&
            query['method'] == 'upload') {
          expect(query['uploadid'], 'up1');
          expect(query['partseq'], '0');
          return http.Response(jsonEncode({'md5': 'abc'}), 200);
        }
        if (request.url.host == 'pan.baidu.com' &&
            query['method'] == 'create') {
          return http.Response(jsonEncode({'fs_id': '123'}), 200);
        }
        fail('unexpected request: $request.url');
      });

      final pan = BaiduPanSyncClient(
        settings,
        client,
        onTokensChanged: () async => tokensChanged++,
      );
      await pan.upload(_payload);

      expect(tokensChanged, 1);
      expect(settings.refreshToken, 'BRT2');
    });

    test('下载：filelist → filemetas → dlink 拉取', () async {
      final settings = SyncSettings()
        ..provider = 'baidupan'
        ..apiKey = 'BAT1'
        ..remotePath = '/apps/myapp/backup.json';

      final client = MockClient((request) async {
        final query = request.url.queryParameters;
        if (query['method'] == 'filelist') {
          expect(query['access_token'], 'BAT1');
          return http.Response(
            jsonEncode({
              'list': [
                {
                  'fs_id': 123,
                  'path': '/apps/myapp/backup.json',
                  'server_filename': 'backup.json',
                },
              ],
            }),
            200,
          );
        }
        if (query['method'] == 'filemetas') {
          expect(query['fsids'], '[123]');
          expect(query['dlink'], '1');
          return http.Response(
            jsonEncode({
              'list': [
                {'fs_id': 123, 'dlink': 'http://mock.local/dlink'},
              ],
            }),
            200,
          );
        }
        if (request.url.host == 'mock.local') {
          expect(request.url.queryParameters['access_token'], 'BAT1');
          expect(request.headers['User-Agent'], isNotEmpty);
          return http.Response(_payload, 200);
        }
        fail('unexpected request: ${request.url}');
      });

      final remote = await BaiduPanSyncClient(settings, client).download();
      expect(remote, isNotNull);
      expect(remote!.body, _payload);
    });

    test('下载：目录里没有文件返回 null', () async {
      final settings = SyncSettings()
        ..provider = 'baidupan'
        ..apiKey = 'BAT1'
        ..remotePath = '/apps/myapp/backup.json';
      final client = MockClient((request) async {
        final query = request.url.queryParameters;
        if (query['method'] == 'filelist') {
          return http.Response(jsonEncode({'list': []}), 200);
        }
        fail('unexpected request: ${request.url}');
      });
      expect(await BaiduPanSyncClient(settings, client).download(), isNull);
    });

    test('拆分远程路径：目录与文件名', () {
      expect(splitRemotePath('ledger-in-hand/backup.json'),
          ('ledger-in-hand', 'backup.json'));
      expect(splitRemotePath('/backup.json'), ('', 'backup.json'));
      expect(splitRemotePath('backup.json'), ('', 'backup.json'));
    });
  });

  test('工厂按 provider 创建网盘客户端', () {
    final client = MockClient((_) async => http.Response('{}', 200));
    expect(
      SyncRemoteClientFactory.create(
        SyncSettings()..provider = 'aliyunpan',
        httpClient: client,
      ),
      isA<AliyunPanSyncClient>(),
    );
    expect(
      SyncRemoteClientFactory.create(
        SyncSettings()..provider = 'baidupan',
        httpClient: client,
      ),
      isA<BaiduPanSyncClient>(),
    );
  });
}
