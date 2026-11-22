import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/app_store.dart';
import 'core/l10n.dart';
import 'core/widget_bridge.dart';
import 'screens/ai_screen.dart';
import 'screens/budget_screen.dart';
import 'screens/charts_screen.dart';
import 'screens/home_screen.dart';
import 'screens/records_screen.dart';
import 'screens/settings_screen.dart';
import 'widgets/common.dart';
import 'widgets/transaction_editor.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  Timer? _widgetSyncDebounce;

  void _openTab(int index) => setState(() => _index = index);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrapWidgets());
  }

  @override
  void dispose() {
    _widgetSyncDebounce?.cancel();
    final store = _storeOrNull;
    store?.removeListener(_scheduleWidgetSync);
    WidgetBridge.stopListening();
    super.dispose();
  }

  AppStore? _storeOrNull;

  Future<void> _bootstrapWidgets() async {
    if (!mounted) return;
    final store = context.read<AppStore>();
    _storeOrNull = store;
    await WidgetBridge.sync(store);
    store.addListener(_scheduleWidgetSync);
    WidgetBridge.listenLaunchActions(_handleWidgetAction);
    final action = await WidgetBridge.takeLaunchAction();
    if (action != null && mounted) _handleWidgetAction(action);
  }

  void _scheduleWidgetSync() {
    _widgetSyncDebounce?.cancel();
    _widgetSyncDebounce = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      WidgetBridge.sync(context.read<AppStore>());
    });
  }

  void _handleWidgetAction(String action) {
    if (!mounted || action != 'quick_add') return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showTransactionEditor(context);
    });
  }

  void _openAi() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const AiScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 980;
    final extended = size.width >= 1220;

    final pages = [
      HomeScreen(onOpenTab: _openTab),
      const RecordsScreen(),
      const ChartsScreen(),
      const BudgetScreen(),
      const SettingsScreen(),
    ];

    if (!wide) {
      return Scaffold(
        body: IndexedStack(index: _index, children: pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _openTab,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home_rounded),
              label: l10n.t('nav_home'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.receipt_long_outlined),
              selectedIcon: const Icon(Icons.receipt_long_rounded),
              label: l10n.t('nav_records'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.pie_chart_outline_rounded),
              selectedIcon: const Icon(Icons.pie_chart_rounded),
              label: l10n.t('nav_charts'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.savings_outlined),
              selectedIcon: const Icon(Icons.savings_rounded),
              label: l10n.t('nav_budget'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline_rounded),
              selectedIcon: const Icon(Icons.person_rounded),
              label: l10n.t('nav_settings'),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border(
                right: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
            child: NavigationRail(
              extended: extended,
              minExtendedWidth: 210,
              minWidth: 86,
              labelType: extended
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              selectedIndex: _index,
              onDestinationSelected: _openTab,
              leading: Padding(
                padding: EdgeInsets.fromLTRB(
                  extended ? 20 : 0,
                  20,
                  extended ? 20 : 0,
                  16,
                ),
                child: AppLogo(size: 36, showText: extended),
              ),
              trailing: Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(bottom: extended ? 20 : 24),
                      child: extended
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: FilledButton.icon(
                                onPressed: _openAi,
                                icon: const Icon(Icons.auto_awesome, size: 17),
                                label: Text(
                                  l10n.t('home_ai_title'),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                          : IconButton.filledTonal(
                              tooltip: l10n.t('home_ai_title'),
                              onPressed: _openAi,
                              icon: const Icon(Icons.auto_awesome, size: 19),
                            ),
                    ),
                    if (store.data.ledgers.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Tooltip(
                          message: store.ledger?.name ?? '',
                          child: Icon(
                            Icons.cloud_off_rounded,
                            size: 16,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: 0.3),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              destinations: [
                NavigationRailDestination(
                  icon: const Icon(Icons.home_outlined),
                  selectedIcon: const Icon(Icons.home_rounded),
                  label: Text(l10n.t('nav_home')),
                ),
                NavigationRailDestination(
                  icon: const Icon(Icons.receipt_long_outlined),
                  selectedIcon: const Icon(Icons.receipt_long_rounded),
                  label: Text(l10n.t('nav_records')),
                ),
                NavigationRailDestination(
                  icon: const Icon(Icons.pie_chart_outline_rounded),
                  selectedIcon: const Icon(Icons.pie_chart_rounded),
                  label: Text(l10n.t('nav_charts')),
                ),
                NavigationRailDestination(
                  icon: const Icon(Icons.savings_outlined),
                  selectedIcon: const Icon(Icons.savings_rounded),
                  label: Text(l10n.t('nav_budget')),
                ),
                NavigationRailDestination(
                  icon: const Icon(Icons.person_outline_rounded),
                  selectedIcon: const Icon(Icons.person_rounded),
                  label: Text(l10n.t('nav_settings')),
                ),
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(index: _index, children: pages),
          ),
        ],
      ),
    );
  }
}
