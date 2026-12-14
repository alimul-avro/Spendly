import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money_formatter.dart';
import '../../../core/theme/spendly_theme.dart';
import '../../../core/utils/date_period.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/money_text.dart';

/// Consolidated Financial Overview with 3 tabs:
/// 1. Monthly Overview
/// 2. Yearly Overview
/// 3. Reports & Analytics (Category Breakdown & Account Share)
class FinancialOverviewScreen extends ConsumerStatefulWidget {
  const FinancialOverviewScreen({super.key});

  @override
  ConsumerState<FinancialOverviewScreen> createState() =>
      _FinancialOverviewScreenState();
}

class _FinancialOverviewScreenState
    extends ConsumerState<FinancialOverviewScreen> {
  int _tab = 0; // 0 Monthly, 1 Yearly, 2 Analytics
  int _selectedYear = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    final selectedMonth = ref.watch(selectedMonthProvider);
    final engine = ref.watch(financialEngineProvider);

    if (data == null) return const Center(child: CircularProgressIndicator());
    final settings = data.settings;
    final currency = settings.reportingCurrency;

    final monthSummary = engine.computePeriodSummary(
      period: DatePeriod.forMonth(selectedMonth.year, selectedMonth.month),
      transactions: data.transactions,
      rates: data.exchangeRates,
      reportingCurrency: currency,
    );
    final yearSummary = engine.computePeriodSummary(
      period: DatePeriod.forYear(_selectedYear),
      transactions: data.transactions,
      rates: data.exchangeRates,
      reportingCurrency: currency,
    );
    final yearTrends = engine.computeMonthlyTrends(
      endYear: _selectedYear,
      endMonth: 12,
      monthCount: 12,
      transactions: data.transactions,
      rates: data.exchangeRates,
      reportingCurrency: currency,
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(value: 0, label: Text(s.monthlyOverview)),
                  ButtonSegment(value: 1, label: Text(s.yearlyOverview)),
                  ButtonSegment(value: 2, label: Text(s.reportsAnalytics)),
                ],
                selected: {_tab},
                onSelectionChanged: (v) => setState(() => _tab = v.first),
              ),
              if (_tab == 1)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => setState(() => _selectedYear--),
                    ),
                    Text(
                      MoneyFormatter.localizeDigits(
                          '$_selectedYear', settings.numeralScript),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: g.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => setState(() => _selectedYear++),
                    ),
                  ],
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => ref
                          .read(selectedMonthProvider.notifier)
                          .previousMonth(),
                    ),
                    Text(
                      '${s.monthName(selectedMonth.month)} ${MoneyFormatter.localizeDigits('${selectedMonth.year}', settings.numeralScript)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: g.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () =>
                          ref.read(selectedMonthProvider.notifier).nextMonth(),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (_tab == 0)
          _buildPeriodBreakdown(context, data, monthSummary, 'Monthly')
        else if (_tab == 1) ...[
          _buildPeriodBreakdown(context, data, yearSummary, 'Annual $_selectedYear'),
          const SizedBox(height: 12),
          GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$_selectedYear — 12-Month Net Savings Matrix',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: g.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount:
                        MediaQuery.sizeOf(context).width >= 760 ? 6 : 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.5,
                  ),
                  itemCount: yearTrends.length,
                  itemBuilder: (_, i) {
                    final pt = yearTrends[i];
                    return DataWell(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            s.monthName(pt.month),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: g.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          MoneyText(
                            amountMinor: pt.netSavingsMinor,
                            currencyCode: currency,
                            compact: true,
                            showSign: true,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: pt.netSavingsMinor >= 0
                                  ? g.incomeColor
                                  : g.expenseColor,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ] else
          _buildAnalyticsTab(context, data, monthSummary),
      ],
    );
  }

  Widget _buildPeriodBreakdown(
    BuildContext context,
    SpendlyAppData data,
    dynamic summary,
    String titlePrefix,
  ) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = data.settings;
    final currency = settings.reportingCurrency;

    final sortedExp = summary.expenseByCategoryMinor.entries.toList()
      ..sort((a, b) => (b.value as int).compareTo(a.value as int));

    return Column(
      children: [
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              _statBlock(
                  '$titlePrefix ${s.income}', summary.totalIncomeMinor, currency, g.incomeColor),
              _statBlock('$titlePrefix ${s.monthlyExpenses}',
                  -summary.netExpenseMinor, currency, g.expenseColor),
              _statBlock('$titlePrefix ${s.netSavings}',
                  summary.netSavingsMinor, currency, g.tealAccent),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.savingsRate,
                      style: TextStyle(fontSize: 12, color: g.textSecondary)),
                  Text(
                    MoneyFormatter.formatBasisPointsPercent(
                      summary.savingsRateBasisPoints as int,
                      script: settings.numeralScript,
                    ),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: g.warningColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.spendingByCategory,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: g.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              if (sortedExp.isEmpty)
                DataWell(
                  child: Text(s.noDataYet, style: TextStyle(color: g.textMuted)),
                )
              else
                for (final entry in sortedExp) ...[
                  Builder(
                    builder: (_) {
                      final cat = data.categoryById(entry.key as String);
                      final amt = entry.value as int;
                      final total = (summary.netExpenseMinor as int) > 0
                          ? (summary.netExpenseMinor as int)
                          : 1;
                      final ratio = (amt / total).clamp(0.0, 1.0);
                      final col = cat != null
                          ? SpendlyIcons.parseHex(cat.colorHex)
                          : g.tealAccent;
                      return DataWell(
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  cat?.localizedName(settings.languageCode) ??
                                      'Uncategorized',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: g.textPrimary,
                                  ),
                                ),
                                MoneyText(
                                  amountMinor: amt,
                                  currencyCode: currency,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: g.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 6,
                                backgroundColor: g.divider,
                                valueColor: AlwaysStoppedAnimation(col),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAnalyticsTab(
    BuildContext context,
    SpendlyAppData data,
    dynamic monthSummary,
  ) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = data.settings;
    final entries = (monthSummary.expenseByCategoryMinor as Map<String, int>)
        .entries
        .where((e) => e.value > 0)
        .toList();

    return GlassSurface(
      lowGpuSolidMode: settings.lowGpuSolidMode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${s.reportsAnalytics} — Category Share Donut',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: g.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            DataWell(
              child: Text(s.noDataYet, style: TextStyle(color: g.textMuted)),
            )
          else
            DataWell(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                height: 220,
                child: PieChart(
                  PieChartData(
                    sectionsSpace: 2,
                    centerSpaceRadius: 48,
                    sections: [
                      for (final e in entries)
                        PieChartSectionData(
                          value: e.value / 100.0,
                          color: data.categoryById(e.key) != null
                              ? SpendlyIcons.parseHex(
                                  data.categoryById(e.key)!.colorHex)
                              : g.tealAccent,
                          radius: 56,
                          title: data
                                  .categoryById(e.key)
                                  ?.localizedName(settings.languageCode) ??
                              '',
                          titleStyle: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statBlock(String label, int minor, String currency, Color col) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 12, color: context.glass.textSecondary)),
          MoneyText(
            amountMinor: minor,
            currencyCode: currency,
            showSign: true,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: col,
            ),
          ),
        ],
      );
}
