import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

abstract final class BackupStore {
  static const _maxBackups = 14;
  static const _prefix = 'ledger_in_hand_auto_';

  static Future<void> writeDailyBackupIfAbsent(String content) async {
    if (kIsWeb) return;
    try {
      final appDir = await getApplicationSupportDirectory();
      final backupDir = Directory(
        '${appDir.path}${Platform.pathSeparator}backups',
      );
      final today = _dateStamp(DateTime.now());
      final file = File(
        '${backupDir.path}${Platform.pathSeparator}$_prefix$today.json',
      );
      if (file.existsSync()) return;
      backupDir.createSync(recursive: true);
      await file.writeAsString(content);
      _pruneOldBackups(backupDir);
    } catch (_) {
      // 自动备份失败不能阻塞应用启动或数据持久化。
    }
  }

  static String _dateStamp(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}'
      '${date.month.toString().padLeft(2, '0')}'
      '${date.day.toString().padLeft(2, '0')}';

  static void _pruneOldBackups(Directory backupDir) {
    final files =
        backupDir
            .listSync()
            .whereType<File>()
            .where((file) => file.uri.pathSegments.last.startsWith(_prefix))
            .toList()
          ..sort((a, b) => b.path.compareTo(a.path));
    for (final old in files.skip(_maxBackups)) {
      try {
        old.deleteSync();
      } catch (_) {
        // 忽略单个旧备份清理失败。
      }
    }
  }
}
