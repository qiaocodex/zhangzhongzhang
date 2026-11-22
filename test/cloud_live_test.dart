/// LedgerInHand Cloud 客户端 ↔ 真实自托管服务端 集成测试。
///
/// 默认跳过；本地起服务后运行：
/// ```bash
/// cd cloud && node src/index.js          # 内存存储即可
/// LIH_CLOUD_URL=http://127.0.0.1:8080 flutter test test/cloud_live_test.dart
/// ```
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:ledger_in_hand/core/sync_changes.dart';
import 'package:ledger_in_hand/core/sync_service.dart';
import 'package:ledger_in_hand/core/sync_settings.dart';

// ignore_for_file: avoid_print — 本测试的跳过与运行信息需要直接打印

void main() {
  final url = Platform.environment['LIH_CLOUD_URL']?.trim();
  if (url == null || url.isEmpty) {
    print('跳过 cloud_live_test：未设置 LIH_CLOUD_URL');
    return;
  }

  late String token;
  late String ledgerId;

  setUpAll(() async {
    final reg = await http.post(
      Uri.parse('$url/api/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': 'live-${DateTime.now().microsecondsSinceEpoch}@test.dev',
        'password': 'password123',
      }),
    );
    expect(reg.statusCode, inInclusiveRange(200, 201),
        reason: '注册失败: ${reg.body}');
    token = (jsonDecode(reg.body) as Map<String, dynamic>)['token'] as String;

    final led = await http.post(
      Uri.parse('$url/api/ledgers'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'name': 'live-test'}),
    );
    expect(led.statusCode, inInclusiveRange(200, 201));
    ledgerId =
        ((jsonDecode(led.body) as Map<String, dynamic>)['ledger']
            as Map<String, dynamic>)['id'] as String;
  });

  SyncSettings settings() => SyncSettings()
    ..provider = 'ledgerCloud'
    ..endpoint = url
    ..apiKey = token
    ..remotePath = ledgerId
    ..deviceId = 'live-test-device';

  test('快照上传后可原样下载', () async {
    final client = LedgerCloudSyncClient(settings(), http.Client());
    const body =
        '{"format":"ledger-in-hand-sync","version":1,"data":{"live":true}}';
    await client.upload(body);
    final remote = await client.download();
    expect(remote, isNotNull);
    expect(remote!.body, body);
  });

  test('增量变更推送后可按游标拉取', () async {
    final client = LedgerCloudSyncClient(settings(), http.Client());
    final pushedSeq = await client.pushChanges([
      SyncOp(
        entity: 'transactions',
        id: 'txn-live-0001',
        op: 'put',
        payload: const {'amount': 12.5},
        updatedAt: DateTime.utc(2026, 11, 22),
        deviceId: 'live-test-device',
      ),
    ]);
    expect(pushedSeq, greaterThan(0));

    final page = await client.pullChanges(0);
    expect(page.ops, isNotEmpty);
    expect(page.seq, greaterThanOrEqualTo(pushedSeq));
    final found = page.ops.where(
      (op) => op.entity == 'transactions' && op.id == 'txn-live-0001',
    );
    expect(found, isNotEmpty);
    expect(found.first.payload?['amount'], 12.5);
  });
}
