import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ledger_in_hand/core/app_store.dart';
import 'package:ledger_in_hand/core/l10n.dart';
import 'package:ledger_in_hand/core/models.dart';
import 'package:ledger_in_hand/core/security_vault.dart';
import 'package:ledger_in_hand/screens/charts_screen.dart';

class _FakeFilePicker extends FilePicker {
  String? savedName;
  Uint8List? savedBytes;
  List<String>? savedExtensions;

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    savedName = fileName;
    savedBytes = bytes;
    savedExtensions = allowedExtensions;
    return fileName;
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('zh_CN');
  });

  testWidgets('图表报告可导出为有效 PNG 文件', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(keyStore: MemoryVaultKeyStore());
    await store.init();
    final account = store.accountsOf(store.activeLedgerId).first;
    await store.addTxn(
      Txn(
        id: 'chart_export_expense',
        ledgerId: store.activeLedgerId,
        accountId: account.id,
        type: TxnType.expense,
        amount: 128.5,
        categoryId: 'cat_food',
        date: DateTime.now(),
        note: '图表导出测试',
      ),
    );
    await store.addTxn(
      Txn(
        id: 'chart_export_income',
        ledgerId: store.activeLedgerId,
        accountId: account.id,
        type: TxnType.income,
        amount: 5000,
        categoryId: 'cat_salary',
        date: DateTime.now(),
      ),
    );

    final picker = _FakeFilePicker();
    FilePicker.platform = picker;
    addTearDown(() => FilePicker.platform = FilePickerIO());
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStore>.value(
        value: store,
        child: MaterialApp(
          home: L10nScope(l10n: const L10n('zh'), child: const ChartsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await tester.tap(find.byIcon(Icons.save_alt_rounded));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();

    final exportButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.save_alt_rounded),
    );
    expect(exportButton.onPressed, isNotNull);
    expect(find.textContaining('图表导出失败'), findsNothing);
    expect(
      picker.savedName,
      matches(r'^ledger_in_hand_report_\d{4}-\d{2}\.png$'),
    );
    expect(picker.savedExtensions, ['png']);
    expect(picker.savedBytes, isNotNull);
    expect(picker.savedBytes!.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);

    final bytes = picker.savedBytes!;
    final width =
        (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19];
    final height =
        (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23];
    expect(width, greaterThan(0));
    expect(height, greaterThan(1800));
    expect(tester.takeException(), isNull);
  });
}
