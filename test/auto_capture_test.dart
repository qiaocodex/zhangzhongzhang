import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/auto_capture_service.dart';
import 'package:ledger_in_hand/core/l10n.dart';
import 'package:ledger_in_hand/core/security_vault.dart';
import 'package:ledger_in_hand/screens/auto_capture_screen.dart';

Future<AppStore> _newStore() async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(keyStore: MemoryVaultKeyStore());
  await store.init();
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const sampleText = '支付成功\n付款金额：50.00元\n商户全称：示例便利店';

  setUpAll(() async {
    await initializeDateFormatting('zh_CN');
  });

  testWidgets('截图自动记账页展示原生待确认队列', (tester) async {
    final store = await _newStore();
    final service = AutoCaptureService(store);
    final channel = service.channel;
    channel.setMockMethodCallHandler((call) async {
      switch (call.method) {
        case 'isSupported':
          return true;
        case 'isEnabled':
          return true;
        case 'pending':
          return [
            {
              'id': 'capture_test_1',
              'text': sampleText,
              'path': null,
              'bytes': null,
              'source': 'alipay',
              'createdAt': DateTime.now().millisecondsSinceEpoch,
            },
          ];
        default:
          return null;
      }
    });
    addTearDown(() => channel.setMockMethodCallHandler(null));
    await service.initialize();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppStore>.value(value: store),
          ChangeNotifierProvider<AutoCaptureService>.value(value: service),
        ],
        child: MaterialApp(
          home: L10nScope(
            l10n: const L10n('zh'),
            child: const AutoCaptureScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('待确认队列'), findsOneWidget);
    expect(find.text('修正并入账'), findsOneWidget);
    expect(find.textContaining('50.00'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('修正并入账'));
    await tester.pumpAndSettle();
    expect(find.text('记一笔'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('开启自动确认后会消费有效截图并写入交易', () async {
    final store = await _newStore();
    final service = AutoCaptureService(store);
    final channel = service.channel;
    final consumed = <String>{};
    channel.setMockMethodCallHandler((call) async {
      switch (call.method) {
        case 'isSupported':
          return true;
        case 'isEnabled':
          return true;
        case 'pending':
          return [
            {
              'id': 'capture_auto_1',
              'text': sampleText,
              'path': null,
              'bytes': null,
              'source': 'wechat',
              'createdAt': DateTime.now().millisecondsSinceEpoch,
            },
          ];
        case 'consume':
          final args = call.arguments as Map?;
          consumed.add(args?['id']?.toString() ?? '');
          return null;
        default:
          return null;
      }
    });
    addTearDown(() => channel.setMockMethodCallHandler(null));

    final before = store.data.transactions.length;
    await service.initialize();
    expect(service.pendingCount, 1);
    expect(store.data.transactions.length, before);

    await service.setAutoConfirm(true);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(store.data.transactions.length, before + 1);
    expect(consumed, contains('capture_auto_1'));
    expect(service.pendingCount, 0);
  });

  test('无效截图不会自动入账但会保留在队列中', () async {
    final store = await _newStore();
    final service = AutoCaptureService(store);
    final channel = service.channel;
    channel.setMockMethodCallHandler((call) async {
      switch (call.method) {
        case 'isSupported':
          return true;
        case 'isEnabled':
          return true;
        case 'pending':
          return [
            {
              'id': 'capture_invalid_1',
              'text': '支付成功\n商户全称：示例便利店',
              'path': null,
              'bytes': null,
              'source': 'unionpay',
              'createdAt': DateTime.now().millisecondsSinceEpoch,
            },
          ];
        default:
          return null;
      }
    });
    addTearDown(() => channel.setMockMethodCallHandler(null));

    final before = store.data.transactions.length;
    await service.initialize();
    await service.setAutoConfirm(true);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(store.data.transactions.length, before);
    expect(service.pendingCount, 1);
  });
}
