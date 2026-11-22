import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/app.dart';
import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/biometric_service.dart';
import 'package:ledger_in_hand/core/security_vault.dart';

class _FakeBiometricService extends BiometricService {
  @override
  Future<bool> isSupported() async => true;

  @override
  Future<bool> hasBiometrics() async => true;

  @override
  Future<bool> unlock(String reason) async => true;
}

/// 主题切换动画（themeAnimationDuration 400ms）：切换模式/主题色后
/// 动画应能顺利 settle，不抛异常。
void main() {
  setUpAll(() async {
    await initializeDateFormatting('zh_CN');
  });

  testWidgets('切换主题模式与主题色可平滑完成动画', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(keyStore: MemoryVaultKeyStore());
    await store.init();
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppStore>.value(value: store),
          Provider<BiometricService>.value(value: _FakeBiometricService()),
        ],
        child: const LedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await store.setThemeMode('dark');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 500),
      EnginePhase.sendSemanticsUpdate,
    );
    expect(store.settings.themeMode, 'dark');

    await store.setThemeColor(0xFF7C5CFF);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 500),
      EnginePhase.sendSemanticsUpdate,
    );
    expect(store.settings.themeColor, 0xFF7C5CFF);
  });
}
