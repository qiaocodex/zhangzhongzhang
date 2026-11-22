import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/app.dart';
import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/biometric_service.dart';
import 'package:ledger_in_hand/core/l10n.dart';
import 'package:ledger_in_hand/core/security_vault.dart';
import 'package:ledger_in_hand/screens/accounts_screen.dart';
import 'package:ledger_in_hand/screens/ai_screen.dart';
import 'package:ledger_in_hand/screens/categories_screen.dart';
import 'package:ledger_in_hand/screens/ledgers_screen.dart';
import 'package:ledger_in_hand/screens/ocr_screen.dart';
import 'package:ledger_in_hand/screens/recurring_screen.dart';
import 'package:ledger_in_hand/screens/settings_screen.dart';
import 'package:ledger_in_hand/screens/sync_screen.dart';
import 'package:ledger_in_hand/screens/tags_screen.dart';

Future<AppStore> _newStore() async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(keyStore: MemoryVaultKeyStore());
  await store.init();
  return store;
}

class _FakeBiometricService extends BiometricService {
  @override
  Future<bool> isSupported() async => true;

  @override
  Future<bool> hasBiometrics() async => true;

  @override
  Future<bool> unlock(String reason) async => true;
}

Widget _withProviders(AppStore store, Widget child) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AppStore>.value(value: store),
    Provider<BiometricService>.value(value: _FakeBiometricService()),
  ],
  child: child,
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('zh_CN');
  });

  testWidgets('桌面端首页与导航正常渲染', (tester) async {
    final store = await _newStore();
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_withProviders(store, const LedgerApp()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('最近记录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('移动端首页使用底部导航并可切换到明细', (tester) async {
    final store = await _newStore();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_withProviders(store, const LedgerApp()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('明细').first);
    await tester.pumpAndSettle();

    expect(find.text('收入'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AI 记账可解析并确认入账', (tester) async {
    final store = await _newStore();
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _withProviders(
        store,
        MaterialApp(
          home: L10nScope(l10n: const L10n('zh'), child: const AiScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final before = store.data.transactions.length;
    await tester.enterText(find.byType(TextField), '今天买菜花了 50 块');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();

    expect(find.text('确认入账'), findsOneWidget);
    await tester.tap(find.text('确认入账'));
    await tester.pumpAndSettle();

    expect(find.text('已记入账本'), findsWidgets);
    expect(store.data.transactions.length, before + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('管理页面在移动端可正常渲染', (tester) async {
    final store = await _newStore();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final screens = <Widget>[
      const SettingsScreen(),
      const CategoriesScreen(),
      const TagsScreen(),
      const RecurringScreen(),
      const AccountsScreen(),
      const LedgersScreen(),
      const OcrScreen(),
      const SyncScreen(),
    ];

    for (final screen in screens) {
      await tester.pumpWidget(
        _withProviders(
          store,
          MaterialApp(
            home: L10nScope(l10n: const L10n('zh'), child: screen),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
