import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/l10n.dart';
import 'package:ledger_in_hand/core/models.dart';
import 'package:ledger_in_hand/core/security_vault.dart';
import 'package:ledger_in_hand/screens/ledgers_screen.dart';

Future<AppStore> _newStore() async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(keyStore: MemoryVaultKeyStore());
  await store.init();
  return store;
}

Ledger _ledger(String id, String name) => Ledger(
  id: id,
  name: name,
  currency: 'CNY',
  iconKey: 'wallet',
  colorValue: 0xFF0E9F87,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('空白账本保持原有自定义创建行为', () async {
    final store = await _newStore();
    final accountCount = store.data.accounts.length;
    final categoryCount = store.data.categories.length;

    await store.addLedger(_ledger('ledger_blank_test', '自定义账本'));

    expect(store.ledgerById('ledger_blank_test'), isNotNull);
    expect(store.accountsOf('ledger_blank_test'), isEmpty);
    expect(store.data.accounts, hasLength(accountCount));
    expect(store.data.categories, hasLength(categoryCount));
  });

  test('生活模板创建三个账户和日常二级分类', () async {
    final store = await _newStore();

    await store.addLedger(
      _ledger('ledger_life_template_test', '日常生活'),
      template: LedgerTemplate.life,
    );

    final accounts = store.accountsOf('ledger_life_template_test');
    expect(accounts.map((a) => a.type), [
      AccountType.cash,
      AccountType.debit,
      AccountType.credit,
    ]);
    expect(accounts.every((a) => a.initialBalance == 0), isTrue);
    expect(store.categoryById('cat_grocery')?.parentId, 'cat_food');
    expect(store.categoryById('cat_utilities')?.parentId, 'cat_housing');
    expect(store.categoryById('cat_salary')?.type, TxnType.income);
  });

  test('工作模板使用本地化账户并创建工作与报销分类', () async {
    final store = await _newStore();

    await store.addLedger(
      _ledger('ledger_work_template_test', 'Work'),
      template: LedgerTemplate.work,
      l10n: const L10n('en'),
    );

    final accounts = store.accountsOf('ledger_work_template_test');
    expect(accounts, hasLength(2));
    expect(accounts.first.name, 'Work debit card');
    expect(accounts.map((a) => a.type), [AccountType.debit, AccountType.cash]);
    expect(store.categoryById('cat_business_travel')?.parentId, 'cat_work');
    expect(store.categoryById('cat_office_supplies')?.parentId, 'cat_work');
    expect(store.categoryById('cat_reimbursement')?.type, TxnType.income);
  });

  test('投资模板创建对应账户、收益分类和费用分类', () async {
    final store = await _newStore();

    await store.addLedger(
      _ledger('ledger_investment_template_test', '投资'),
      template: LedgerTemplate.investment,
    );

    final accounts = store.accountsOf('ledger_investment_template_test');
    expect(accounts.map((a) => a.type), [
      AccountType.investment,
      AccountType.crypto,
    ]);
    expect(
      store.categoryById('cat_commission')?.parentId,
      'cat_portfolio_fees',
    );
    expect(store.categoryById('cat_dividends')?.parentId, 'cat_investment');
    expect(store.categoryById('cat_capital_gains')?.type, TxnType.income);
  });

  test('重复使用模板不会重复添加共享分类', () async {
    final store = await _newStore();

    await store.addLedger(
      _ledger('ledger_work_template_first', '工作一'),
      template: LedgerTemplate.work,
    );
    final categoryCount = store.data.categories.length;
    await store.addLedger(
      _ledger('ledger_work_template_second', '工作二'),
      template: LedgerTemplate.work,
    );

    expect(store.data.categories, hasLength(categoryCount));
    expect(store.accountsOf('ledger_work_template_first'), hasLength(2));
    expect(store.accountsOf('ledger_work_template_second'), hasLength(2));
  });

  testWidgets('新建账本平台对话框可选择并应用投资模板', (tester) async {
    final store = await _newStore();
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStore>.value(
        value: store,
        child: MaterialApp(
          home: L10nScope(l10n: const L10n('zh'), child: const LedgersScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('账本模板'), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<LedgerTemplate>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('投资账本').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('预设投资与虚拟货币账户'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '证券资产');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    final created = store.data.ledgers.last;
    expect(created.name, '证券资产');
    expect(store.accountsOf(created.id).map((a) => a.type), [
      AccountType.investment,
      AccountType.crypto,
    ]);
    expect(find.text('证券资产'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
