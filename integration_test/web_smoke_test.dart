/// 全平台冒烟集成测试：在真实运行的 App（Web 浏览器 / Windows 桌面）里驱动 UI。
///
/// Web 上运行：
/// ```bash
/// flutter drive --driver=test_driver/integration_test.dart \
///   --target=integration_test/web_smoke_test.dart -d web-server --web-port 8126
/// ```
/// 然后用浏览器打开 http://127.0.0.1:8126/，测试自动执行并回报结果。
///
/// Windows 桌面验证（快速迭代用）：
/// ```bash
/// flutter test integration_test/web_smoke_test.dart -d windows
/// ```
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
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

Future<AppStore> _newStore() async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(keyStore: MemoryVaultKeyStore());
  await store.init();
  return store;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('zh_CN');
  });

  testWidgets('Web/桌面冒烟：首页渲染 → 预算 → AI 记账超支 → 切韩语 → 暗黑', (tester) async {
    final store = await _newStore();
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
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // 1. 首页渲染：导航与内容
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('最近记录'), findsOneWidget);
    binding.takeException();

    // 2. 设置月度总预算（走 store API，UI 卡片随后应显示剩余）
    final ledgerId = store.activeLedgerId;
    await store.upsertBudget(ledgerId: ledgerId, amount: 100000);
    await tester.pumpAndSettle();
    expect(find.textContaining('还可用'), findsOneWidget,
        reason: '预算卡片应显示剩余额度');

    // 3. AI 记一笔 500 元支出（真实 UI 流程）
    await tester.tap(find.text('AI 智能记账').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '今天买菜花了 500 块');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    expect(find.text('确认入账'), findsOneWidget);
    await tester.tap(find.text('确认入账'));
    await tester.pumpAndSettle();
    expect(store.data.transactions.length, greaterThan(1));

    // 4. 把预算调低到 10，回到首页应出现超支红字提示
    await store.upsertBudget(ledgerId: ledgerId, amount: 10);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.textContaining('本月已超出预算'), findsOneWidget,
        reason: '支出超过预算 10，首页应出现超支提示');

    // 5. 设置页切换韩语
    await tester.tap(find.text('我的').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('한국어').last);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('예산'), findsWidgets, reason: '韩语下底部导航/设置应显示 예산');

    // 6. 切换暗黑模式（主题动画可 settle）
    await tester.tap(find.text('다크(완전 블랙)').first);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(store.settings.themeMode, 'dark');
    expect(binding.takeException(), isNull);
  });
}
