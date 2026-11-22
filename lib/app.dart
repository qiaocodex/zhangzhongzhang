import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/app_store.dart';
import 'core/l10n.dart';
import 'core/theme.dart';
import 'shell.dart';
import 'widgets/app_lock_gate.dart';

class LedgerApp extends StatelessWidget {
  const LedgerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppStore>(
      builder: (context, store, _) {
        final l10n = L10n(store.settings.locale);
        final seed = Color(store.settings.themeColor);
        final themeMode = switch (store.settings.themeMode) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        };
        final locale = switch (store.settings.locale) {
          'en' => const Locale('en', 'US'),
          'zhHant' => const Locale('zh', 'TW'),
          'ko' => const Locale('ko', 'KR'),
          _ => const Locale('zh', 'CN'),
        };
        return MaterialApp(
          title: l10n.t('app_name'),
          debugShowCheckedModeBanner: false,
          theme: AppTheme.build(Brightness.light, seed),
          darkTheme: AppTheme.build(Brightness.dark, seed),
          themeMode: themeMode,
          // 主题（模式/主题色）切换时做 400ms 颜色过渡动画，避免生硬跳变。
          themeAnimationDuration: const Duration(milliseconds: 400),
          themeAnimationCurve: Curves.easeOutCubic,
          locale: locale,
          supportedLocales: const [
            Locale('zh', 'CN'),
            Locale('zh', 'TW'),
            Locale('en', 'US'),
            Locale('ko', 'KR'),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) =>
              L10nScope(l10n: l10n, child: child ?? const SizedBox.shrink()),
          home: const AppLockGate(child: AppShell()),
        );
      },
    );
  }
}
