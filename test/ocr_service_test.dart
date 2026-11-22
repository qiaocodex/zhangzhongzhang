import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/l10n.dart';
import 'package:ledger_in_hand/core/models.dart';
import 'package:ledger_in_hand/core/ocr_service.dart';

Future<AppStore> _newStore() async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore();
  await store.init();
  return store;
}

void main() {
  const l10n = L10n('zh');

  test('支付宝文本提取实付金额、商家和日期', () async {
    final store = await _newStore();
    final draft = ReceiptParser.parse(
      '支付宝\n支付成功\n订单金额 ￥130.00\n优惠金额 ￥1.50\n实付金额 ￥128.50\n'
      '商户全称：杭州盒马网络科技有限公司\n支付时间 2026-11-18 12:30:00',
      store,
      l10n,
    );

    expect(draft.amount, 128.50);
    expect(draft.merchant, '杭州盒马网络科技有限公司');
    expect(draft.date, DateTime(2026, 11, 18));
    expect(draft.type, TxnType.expense);
  });

  test('微信文本识别商家和交通分类', () async {
    final store = await _newStore();
    final draft = ReceiptParser.parse(
      '微信支付\n付款金额 ¥32.80\n收款方：滴滴出行\n支付时间 2026/11/17 08:20',
      store,
      l10n,
    );

    expect(draft.amount, 32.80);
    expect(draft.merchant, '滴滴出行');
    expect(draft.categoryId, 'cat_taxi');
    expect(draft.date, DateTime(2026, 11, 17));
  });

  test('退款文本识别为收入', () async {
    final store = await _newStore();
    final draft = ReceiptParser.parse(
      '退款成功\n退款金额 ￥19.90 元\n商户：京东商城\n2026-11-16',
      store,
      l10n,
    );

    expect(draft.amount, 19.90);
    expect(draft.type, TxnType.income);
    expect(draft.categoryId, 'cat_refund');
  });

  test('双引擎融合优先采用云端字段并保留本地原文', () async {
    final store = await _newStore();
    final local = ReceiptParser.parse(
      '商户：星巴克\n实付金额 ￥56.00\n2026-11-15',
      store,
      l10n,
      usedLocal: true,
    );
    final cloud = OcrDraft(
      amount: 56.70,
      merchant: '星巴克（湖滨店）',
      date: DateTime(2026, 11, 14),
      type: TxnType.expense,
      categoryId: 'cat_coffee',
      rawText: '云端 OCR 原文',
      usedCloud: true,
    );

    final fused = OcrService.fuse(local: local, cloud: cloud);
    expect(fused.amount, 56.70);
    expect(fused.merchant, '星巴克（湖滨店）');
    expect(fused.date, DateTime(2026, 11, 14));
    expect(fused.categoryId, 'cat_coffee');
    expect(fused.rawText, contains('实付金额'));
    expect(fused.cloudText, '云端 OCR 原文');
    expect(fused.usedLocal && fused.usedCloud, isTrue);
  });

  test('GLM 视觉请求包含图片并解析 JSON 草稿', () async {
    final store = await _newStore();
    store.settings.aiApiKey = 'test-key';
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': '```json\n{"text":"星巴克 ￥56.70","amount":56.7,"merchant":"星巴克","date":"2026-11-14","type":"expense","categoryId":"cat_coffee"}\n```',
                },
              },
            ],
          }),
        ),
        200,
      );
    });

    final draft = await OcrService.recognizeCloud(
      image: OcrImage(
        name: 'receipt.jpg',
        bytes: Uint8List.fromList(const [1, 2, 3]),
      ),
      store: store,
      l10n: l10n,
      client: client,
    );

    expect(captured.headers['Authorization'], 'Bearer test-key');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['model'], OcrService.cloudVisionModel);
    final content = body['messages'][0]['content'] as List;
    expect(
      content[0]['image_url']['url'],
      startsWith('data:image/jpeg;base64,'),
    );
    expect(draft.amount, 56.70);
    expect(draft.merchant, '星巴克');
    expect(draft.categoryId, 'cat_coffee');
    expect(draft.usedCloud, isTrue);
  });

  test('GLM 错误状态不会生成伪造草稿', () async {
    final store = await _newStore();
    store.settings.aiApiKey = 'test-key';
    final client = MockClient((request) async => http.Response('failed', 500));

    expect(
      () => OcrService.recognizeCloud(
        image: OcrImage(name: 'a.png', bytes: Uint8List(0)),
        store: store,
        l10n: l10n,
        client: client,
      ),
      throwsA(isA<OcrException>()),
    );
  });
}
