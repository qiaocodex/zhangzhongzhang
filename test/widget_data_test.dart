import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/l10n.dart';
import 'package:ledger_in_hand/core/models.dart';
import 'package:ledger_in_hand/core/security_vault.dart';
import 'package:ledger_in_hand/core/widget_bridge.dart';
import 'package:ledger_in_hand/core/widget_data.dart';
import 'package:ledger_in_hand/screens/widgets_screen.dart';

Future<AppStore> _newStore() async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(keyStore: MemoryVaultKeyStore());
  await store.init();
  // 清空演示数据，保证统计口径确定。
  store.data.transactions.clear();
  store.data.budgets.clear();
  return store;
}

Future<void> _addExpense(AppStore store, double amount, DateTime date) {
  return store.addTxn(
    Txn(
      id: 'txn_${date.microsecondsSinceEpoch}_$amount',
      ledgerId: store.activeLedgerId,
      accountId: store.accountsOf(store.activeLedgerId).first.id,
      type: TxnType.expense,
      amount: amount,
      categoryId: 'cat_food',
      date: date,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('zh_CN');
  });

  group('小组件规格', () {
    test('14 种规格且行列容量符合约定', () {
      expect(kWidgetSizes, hasLength(14));
      expect(kWidgetSizes.map((s) => s.id).toSet(), hasLength(14));
      expect(const WidgetSizeSpec(4, 1).rowCapacity, 0);
      expect(const WidgetSizeSpec(2, 2).rowCapacity, 1);
      expect(const WidgetSizeSpec(4, 3).rowCapacity, 3);
      expect(const WidgetSizeSpec(4, 4).rowCapacity, 4);
      expect(const WidgetSizeSpec(2, 2).showProgress, isTrue);
      expect(const WidgetSizeSpec(5, 1).showProgress, isFalse);
    });
  });

  group('小组件快照', () {
    test('包含 8 类内容、主题色与语言信息', () async {
      final store = await _newStore();
      final now = DateTime(2026, 11, 22, 12);
      final snapshot = WidgetDataBuilder.buildSnapshot(store, now: now);

      expect(snapshot['widgets'], isA<Map<String, dynamic>>());
      final widgets = snapshot['widgets'] as Map<String, dynamic>;
      expect(
        widgets.keys.toSet(),
        WidgetKind.values.map((k) => k.name).toSet(),
      );
      expect(snapshot['sizes'], hasLength(14));
      expect(snapshot['themeColor'], store.settings.themeColor);
      expect(snapshot['locale'], 'zh');
      expect(snapshot['themeMode'], store.settings.themeMode);
      expect(snapshot['currency'], store.currency);

      // 快照可被 JSON 序列化，供原生端消费。
      final raw = WidgetDataBuilder.encodeSnapshot(store, now: now);
      expect(raw, contains('"quickAdd"'));
      expect(raw, contains('"streak"'));
    });

    test('英文语言下标题本地化', () async {
      final store = await _newStore();
      store.settings.locale = 'en';
      final contents = WidgetDataBuilder.buildContents(
        store,
        now: DateTime(2026, 11, 22),
      );
      expect(contents[WidgetKind.cashflow]!.title, 'Cash flow');
      expect(contents[WidgetKind.streak]!.title, 'Streak');
      expect(contents[WidgetKind.quickAdd]!.quickAdd, isTrue);
    });
  });

  group('连续记账统计', () {
    test('当前连续、最长连续与本月记账天数', () async {
      final store = await _newStore();
      final now = DateTime(2026, 11, 22, 10);
      // 11/20、11/21、11/22 连续三天；9 月另有 5 天连续。
      for (final day in [20, 21, 22]) {
        await _addExpense(store, 10, DateTime(2026, 11, day, 9));
      }
      for (var day = 1; day <= 5; day++) {
        await _addExpense(store, 5, DateTime(2026, 9, day, 9));
      }

      final txns = store.queryTxns(ledgerId: store.activeLedgerId);
      expect(WidgetDataBuilder.currentStreak(txns, now), 3);
      expect(WidgetDataBuilder.longestStreak(txns), 5);
      expect(WidgetDataBuilder.recordDaysInMonth(txns, DateTime(2026, 11)), 3);

      final streak = WidgetDataBuilder.buildContents(
        store,
        now: now,
      )[WidgetKind.streak]!;
      expect(streak.value, '3 天');
      expect(streak.lines, hasLength(3));
    });

    test('今天无记录时以昨天为连续终点', () async {
      final store = await _newStore();
      final now = DateTime(2026, 11, 22, 10);
      await _addExpense(store, 8, DateTime(2026, 11, 21, 9));
      await _addExpense(store, 8, DateTime(2026, 11, 20, 9));
      final txns = store.queryTxns(ledgerId: store.activeLedgerId);
      expect(WidgetDataBuilder.currentStreak(txns, now), 2);
    });
  });

  group('预算与消费节奏', () {
    test('预算超支时进度截断为 100% 并显示超支金额', () async {
      final store = await _newStore();
      final now = DateTime(2026, 11, 22, 10);
      await store.upsertBudget(ledgerId: store.activeLedgerId, amount: 100);
      await _addExpense(store, 150, now);

      final budget = WidgetDataBuilder.buildContents(
        store,
        now: now,
      )[WidgetKind.budget]!;
      expect(budget.progress, 1.0);
      expect(budget.progressText, startsWith('100%'));
      expect(
        budget.lines.any((l) => l.label == '已超预算' && l.value.contains('50')),
        isTrue,
      );
    });

    test('未设置预算时给出占位提示', () async {
      final store = await _newStore();
      final budget = WidgetDataBuilder.buildContents(
        store,
        now: DateTime(2026, 11, 22),
      )[WidgetKind.budget]!;
      expect(budget.value, '—');
      expect(budget.caption, '本月未设置预算');
    });

    test('消费节奏按日均推算月末支出', () async {
      final store = await _newStore();
      final now = DateTime(2026, 11, 22, 10);
      await _addExpense(store, 150, now);

      final l10n = const L10n('zh');
      final pace = WidgetDataBuilder.buildContents(
        store,
        now: now,
        l10n: l10n,
      )[WidgetKind.pace]!;
      final avg = 150 / 22;
      expect(pace.value, l10n.money(avg, 'CNY', compact: true));
      expect(pace.progress, closeTo(22 / 30, 1e-9));
      final projected = pace.lines.firstWhere((l) => l.label == '预计月末支出');
      expect(projected.value, l10n.money(avg * 30, 'CNY', compact: true));
    });
  });

  group('原生小组件桥', () {
    const channel = MethodChannel('ledger_in_hand/widgets');

    tearDown(() {
      WidgetBridge.stopListening();
      channel.setMockMethodCallHandler(null);
      debugDefaultTargetPlatformOverride = null;
    });

    test('Android 与 iOS 支持原生小组件', () {
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(WidgetBridge.supported, isTrue);
      }
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(WidgetBridge.supported, isFalse);
    });

    test('iOS 同步发送包含 8 类内容的 JSON 快照', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final store = await _newStore();
      MethodCall? updateCall;
      channel.setMockMethodCallHandler((call) async {
        if (call.method == 'update') updateCall = call;
        return true;
      });

      await WidgetBridge.sync(store);

      expect(updateCall, isNotNull);
      final arguments = updateCall!.arguments as Map<dynamic, dynamic>;
      final snapshot =
          jsonDecode(arguments['snapshot'] as String) as Map<String, dynamic>;
      expect(snapshot['widgets'], hasLength(8));
      expect(snapshot['sizes'], hasLength(14));
      expect(snapshot['locale'], store.settings.locale);
    });

    test('冷启动动作会被消费且只返回一次', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      String? pending = 'quick_add';
      channel.setMockMethodCallHandler((call) async {
        expect(call.method, 'consumeLaunchAction');
        final action = pending;
        pending = null;
        return action;
      });

      expect(await WidgetBridge.takeLaunchAction(), 'quick_add');
      expect(await WidgetBridge.takeLaunchAction(), isNull);
    });

    test('运行中动作处理成功后向原生确认', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      String? received;
      WidgetBridge.listenLaunchActions((action) => received = action);
      final response = Completer<ByteData?>();
      const codec = StandardMethodCodec();

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            channel.name,
            codec.encodeMethodCall(
              const MethodCall('launchAction', 'quick_add'),
            ),
            response.complete,
          );

      final data = await response.future;
      expect(data, isNotNull);
      final result = codec.decodeEnvelope(data!);
      expect(received, 'quick_add');
      expect(result, isTrue);
    });
  });

  testWidgets('全家福预览页渲染 8 类内容与 14 种规格', (tester) async {
    final store = await _newStore();
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStore>.value(
        value: store,
        child: MaterialApp(
          home: L10nScope(l10n: const L10n('zh'), child: const WidgetsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('8 类内容'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('5 × 4'), 400);
    expect(find.text('5 × 4'), findsOneWidget);
    expect(find.text('4 × 1'), findsOneWidget);
    expect(find.text('14 种规格'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
