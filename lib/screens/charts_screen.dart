import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/file_io.dart';
import '../core/l10n.dart';
import '../core/ui_utils.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

class ChartsScreen extends StatefulWidget {
  const ChartsScreen({super.key});

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  final GlobalKey _reportBoundaryKey = GlobalKey();
  DateTime _month = DateTime.now();
  bool _exporting = false;

  Future<void> _exportReport() async {
    if (_exporting) return;
    final l10n = L10n.of(context);
    setState(() => _exporting = true);
    try {
      final boundary =
          _reportBoundaryKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('Chart report is not ready');
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('Chart image encoding failed');
      if (!mounted) return;
      final month = '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
      final saved = await saveBinaryFile(
        fileName: 'ledger_in_hand_report_$month.png',
        bytes: data.buffer.asUint8List(),
        extension: 'png',
      );
      if (saved && mounted) {
        showSnack(context, l10n.t('settings_export_ok'));
      }
    } catch (e) {
      if (mounted) {
        showSnack(context, l10n.t('chart_export_failed', {'e': '$e'}));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final currency = store.currency;
    final totals = store.monthTotals(_month);
    final prev = store.monthTotals(addMonths(_month, -1));
    final expenseMap = store.expenseByTopCategory(_month);
    final expenseEntries = expenseMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final series = store.monthlySeries(monthsBack: 5, anchor: _month);
    final daily = store.dailyExpenses(_month);
    final budget = store.totalBudget(store.activeLedgerId);
    final budgetAmount = budget?.amount ?? 0;

    final topSlices = <ChartSlice>[];
    final topLabels = <String>[];
    final topValues = <String>[];
    var otherTotal = 0.0;
    for (var i = 0; i < expenseEntries.length; i++) {
      final entry = expenseEntries[i];
      final category = store.categoryById(entry.key);
      final name = category == null
          ? l10n.t('label_unknown')
          : l10n.categoryName(category);
      final color = category == null
          ? theme.colorScheme.outline
          : colorOf(category.colorValue);
      if (i < 5) {
        topSlices.add(
          ChartSlice(label: name, value: entry.value, color: color),
        );
        topLabels.add(name);
        topValues.add(
          '${(entry.value / (totals.expense == 0 ? 1 : totals.expense) * 100).toStringAsFixed(0)}%',
        );
      } else {
        otherTotal += entry.value;
      }
    }
    if (otherTotal > 0) {
      topSlices.add(
        ChartSlice(
          label: l10n.t('cat_other'),
          value: otherTotal,
          color: theme.colorScheme.outline,
        ),
      );
      topLabels.add(l10n.t('cat_other'));
      topValues.add(
        '${(otherTotal / (totals.expense == 0 ? 1 : totals.expense) * 100).toStringAsFixed(0)}%',
      );
    }

    final year = DateTime.now().year;
    final yearTotals = store.rangeTotals(
      DateTime(year, 1, 1),
      DateTime(year, 12, 31),
    );
    final yearTop = <String, double>{};
    var activeMonths = 0;
    for (var m = 1; m <= DateTime.now().month; m++) {
      final map = store.expenseByTopCategory(DateTime(year, m));
      final monthTxns = store.queryTxns(month: DateTime(year, m));
      if (monthTxns.isNotEmpty) activeMonths++;
      map.forEach((k, v) => yearTop[k] = (yearTop[k] ?? 0) + v);
    }
    final yearTopEntry = yearTop.entries.isEmpty
        ? null
        : (yearTop.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
              .first;
    final yearTopCategory = yearTopEntry == null
        ? null
        : store.categoryById(yearTopEntry.key);

    final change = prev.expense == 0
        ? null
        : (totals.expense - prev.expense) / prev.expense;

    final structureCard = SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.t('chart_expense_structure'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Text(
                l10n.money(totals.expense, currency),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (totals.expense <= 0)
            EmptyState(
              icon: Icons.donut_large_outlined,
              title: l10n.t('chart_no_data'),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 430;
                final donut = DonutChart(
                  slices: topSlices,
                  size: 168,
                  centerLabel: l10n.t('label_expense'),
                  centerValue: l10n.money(
                    totals.expense,
                    currency,
                    compact: true,
                  ),
                );
                final legend = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < topSlices.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: topSlices[i].color,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                topLabels[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            Text(
                              l10n.money(
                                topSlices[i].value,
                                currency,
                                compact: true,
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 6),
                            SizedBox(
                              width: 32,
                              child: Text(
                                topValues[i],
                                textAlign: TextAlign.right,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 10.5,
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
                if (compact) {
                  return Column(
                    children: [
                      Center(child: donut),
                      const SizedBox(height: 16),
                      legend,
                    ],
                  );
                }
                return Row(
                  children: [
                    donut,
                    const SizedBox(width: 24),
                    Expanded(child: legend),
                  ],
                );
              },
            ),
        ],
      ),
    );

    final rankingCard = SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.t('chart_ranking'), style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          if (expenseEntries.isEmpty)
            EmptyState(
              icon: Icons.leaderboard_outlined,
              title: l10n.t('chart_no_data'),
            )
          else
            for (final entry in expenseEntries.take(6)) ...[
              Builder(
                builder: (context) {
                  final category = store.categoryById(entry.key);
                  final amount = entry.value;
                  final percent = totals.expense == 0
                      ? 0.0
                      : amount / totals.expense;
                  final color = category == null
                      ? theme.colorScheme.primary
                      : colorOf(category.colorValue);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        CategoryAvatar(category: category, size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      category == null
                                          ? l10n.t('label_unknown')
                                          : l10n.categoryName(category),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    l10n.money(amount, currency, compact: true),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  SizedBox(
                                    width: 30,
                                    child: Text(
                                      '${(percent * 100).toStringAsFixed(0)}%',
                                      textAlign: TextAlign.right,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 10,
                                            color: theme.colorScheme.onSurface
                                                .withValues(alpha: 0.45),
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              ProgressLine(
                                value: percent,
                                color: color,
                                height: 5,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('nav_charts')),
        actions: [
          IconButton(
            tooltip: l10n.t('chart_export'),
            onPressed: _exporting ? null : _exportReport,
            icon: const Icon(Icons.save_alt_rounded),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
            child: RepaintBoundary(
              key: _reportBoundaryKey,
              child: ColoredBox(
                color: theme.scaffoldBackgroundColor,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        MonthSwitcher(
                          month: _month,
                          onChanged: (m) => setState(() => _month = m),
                        ),
                        const Spacer(),
                        if (change != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (change > 0
                                          ? const Color(0xFFF04438)
                                          : const Color(0xFF12B76A))
                                      .withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  change > 0
                                      ? Icons.trending_up_rounded
                                      : Icons.trending_down_rounded,
                                  size: 13,
                                  color: change > 0
                                      ? const Color(0xFFF04438)
                                      : const Color(0xFF12B76A),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${l10n.t('chart_compare_prev')} '
                                  '${(change.abs() * 100).toStringAsFixed(0)}%',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: change > 0
                                        ? const Color(0xFFF04438)
                                        : const Color(0xFF12B76A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SurfaceCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: _overviewTile(
                              l10n.t('label_income'),
                              l10n.money(
                                totals.income,
                                currency,
                                compact: true,
                              ),
                              const Color(0xFF12B76A),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 34,
                            color: theme.colorScheme.outlineVariant,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _overviewTile(
                              l10n.t('label_expense'),
                              l10n.money(
                                totals.expense,
                                currency,
                                compact: true,
                              ),
                              theme.colorScheme.onSurface,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 34,
                            color: theme.colorScheme.outlineVariant,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _overviewTile(
                              l10n.t('label_balance'),
                              l10n.money(
                                totals.income - totals.expense,
                                currency,
                                compact: true,
                              ),
                              theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        if (constraints.maxWidth > 780) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 3, child: structureCard),
                              const SizedBox(width: 14),
                              Expanded(flex: 2, child: rankingCard),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            structureCard,
                            const SizedBox(height: 14),
                            rankingCard,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l10n.t('chart_trend'),
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              Text(
                                l10n.t('chart_last_6_months'),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _legendDot(
                                const Color(0xFF12B76A),
                                l10n.t('label_income'),
                              ),
                              const SizedBox(width: 14),
                              _legendDot(
                                theme.colorScheme.primary,
                                l10n.t('label_expense'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          GroupedBarChart(
                            bars: [
                              for (final s in series)
                                MonthlyBar(
                                  label: l10n.monthShort(s.month),
                                  income: s.income,
                                  expense: s.expense,
                                ),
                            ],
                            format: (v) =>
                                l10n.money(v, currency, compact: true),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l10n.t('chart_daily_pace'),
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              if (budgetAmount > 0)
                                Row(
                                  children: [
                                    Container(
                                      width: 12,
                                      height: 2,
                                      color: const Color(0xFFF59E0B),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      l10n.money(
                                        budgetAmount,
                                        currency,
                                        compact: true,
                                      ),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 10.5,
                                            color: const Color(0xFFF59E0B),
                                          ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          DailyPaceChart(
                            dailyExpenses: daily,
                            budget: budgetAmount > 0 ? budgetAmount : null,
                            format: (v) =>
                                l10n.money(v, currency, compact: true),
                          ),
                          const SizedBox(height: 6),
                          if (totals.expense > 0)
                            Text(
                              sameMonth(_month, DateTime.now())
                                  ? l10n.t('chart_pace_hint', {
                                      'v': l10n.money(
                                        totals.expense /
                                            DateTime.now().day *
                                            daysInMonth(_month),
                                        currency,
                                        compact: true,
                                      ),
                                    })
                                  : l10n.t('chart_pace_hint', {
                                      'v': l10n.money(
                                        totals.expense,
                                        currency,
                                        compact: true,
                                      ),
                                    }),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '$year ${l10n.t('chart_year_report')}',
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              Icon(
                                Icons.auto_graph_rounded,
                                size: 18,
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: _yearStat(
                                  l10n.t('chart_total_income'),
                                  l10n.money(
                                    yearTotals.income,
                                    currency,
                                    compact: true,
                                  ),
                                  const Color(0xFF12B76A),
                                ),
                              ),
                              Expanded(
                                child: _yearStat(
                                  l10n.t('chart_total_expense'),
                                  l10n.money(
                                    yearTotals.expense,
                                    currency,
                                    compact: true,
                                  ),
                                  theme.colorScheme.onSurface,
                                ),
                              ),
                              Expanded(
                                child: _yearStat(
                                  l10n.t('chart_avg_month'),
                                  l10n.money(
                                    activeMonths == 0
                                        ? 0
                                        : yearTotals.expense / activeMonths,
                                    currency,
                                    compact: true,
                                  ),
                                  theme.colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                          if (yearTopCategory != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.06,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  CategoryAvatar(
                                    category: yearTopCategory,
                                    size: 34,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          l10n.t('chart_top_category'),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                fontSize: 10.5,
                                                color: theme
                                                    .colorScheme
                                                    .onSurface
                                                    .withValues(alpha: 0.5),
                                              ),
                                        ),
                                        Text(
                                          l10n.categoryName(yearTopCategory),
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    l10n.money(
                                      yearTopEntry!.value,
                                      currency,
                                      compact: true,
                                    ),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _overviewTile(String label, String value, Color color) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 10.5,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _yearStat(String label, String value, Color color) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 10.5,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(fontSize: 10.5),
        ),
      ],
    );
  }
}
