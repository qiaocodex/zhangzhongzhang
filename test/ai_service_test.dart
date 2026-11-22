import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/core/ai_service.dart';
import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/l10n.dart';
import 'package:ledger_in_hand/core/security_vault.dart';

Future<AppStore> _newCloudStore() async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(keyStore: MemoryVaultKeyStore());
  await store.init();
  store.settings.cloudAiEnabled = true;
  store.settings.aiApiKey = 'test-key';
  return store;
}

http.Response _cloudResponse() {
  final content = jsonEncode({
    'intent': 'record',
    'type': 'expense',
    'amount': 32,
    'categoryId': 'cat_taxi',
    'date': '2026-11-21',
    'note': '打车',
    'reply': '已识别一笔 32 元交通支出。',
  });
  return http.Response.bytes(
    utf8.encode(
      jsonEncode({
        'choices': [
          {
            'message': {'content': content},
          },
        ],
      }),
    ),
    200,
  );
}

void main() {
  const l10n = L10n('zh');

  test('GLM 请求在当前消息前携带最近对话上下文', () async {
    final store = await _newCloudStore();
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return _cloudResponse();
    });

    final result = await AiService.interpret(
      text: '再记一笔同样的',
      store: store,
      l10n: l10n,
      history: const [
        AiConversationTurn(isUser: true, text: '昨天打车花了32元'),
        AiConversationTurn(isUser: false, text: '已识别为交通支出。'),
      ],
      client: client,
    );

    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    final messages = body['messages'] as List;
    expect(body['model'], 'glm-4.5-flash');
    expect(messages, hasLength(4));
    expect(messages[0]['role'], 'system');
    expect(messages[0]['content'], contains('不要重复记录历史收支'));
    expect(messages[1], {'role': 'user', 'content': '昨天打车花了32元'});
    expect(messages[2], {'role': 'assistant', 'content': '已识别为交通支出。'});
    expect(messages[3], {'role': 'user', 'content': '再记一笔同样的'});
    expect(result.usedCloud, isTrue);
    expect(result.amount, 32);
    expect(result.categoryId, 'cat_taxi');
  });

  test('GLM 上下文忽略空消息并只保留最近十二轮', () async {
    final store = await _newCloudStore();
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return _cloudResponse();
    });

    await AiService.interpret(
      text: '最新问题',
      store: store,
      l10n: l10n,
      history: [
        const AiConversationTurn(isUser: true, text: '   '),
        for (var i = 0; i < 14; i++)
          AiConversationTurn(isUser: i.isEven, text: 'turn-$i'),
      ],
      client: client,
    );

    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    final messages = body['messages'] as List;
    expect(messages, hasLength(14));
    expect(messages[1]['content'], 'turn-2');
    expect(messages[1]['role'], 'user');
    expect(messages[12]['content'], 'turn-13');
    expect(messages[12]['role'], 'assistant');
    expect(messages.last, {'role': 'user', 'content': '最新问题'});
  });
}
