import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money_formatter.dart';
import '../../../core/theme/spendly_theme.dart';
import '../../../core/utils/date_period.dart';
import '../../../domain/models/models.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/money_text.dart';
import '../transactions/add_transaction_sheet.dart';

class DashboardScreen extends ConsumerWidget {
  final VoidCallback onOpenAccounts;
  final VoidCallback onOpenTransactions;
  final VoidCallback onOpenBudgets;
  final VoidCallback onOpenGoals;

  const DashboardScreen({
    super.key,
    required this.onOpenAccounts,
    required this.onOpenTransactions,
    required this.onOpenBudgets,
    required this.onOpenGoals,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    final wealth = ref.watch(wealthSummaryProvider);
    final monthly = ref.watch(monthlySummaryProvider);
    final selectedMonth = ref.watch(selectedMonthProvider);
    final engine = ref.watch(financialEngineProvider);

    if (data == null || wealth == null || monthly == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final settings = data.settings;
    final currency = settings.reportingCurrency;
    final isWide = MediaQuery.sizeOf(context).width >= 960;
    final trends = engine.computeMonthlyTrends(
      endYear: selectedMonth.year,
      endMonth: selectedMonth.month,
      monthCount: 6,
      transactions: data.transactions,
      rates: data.exchangeRates,
      reportingCurrency: currency,
    );

    final activeBudgets = data.budgets.where((b) => b.isActive).toList();
    final activeGoals =
        data.goals.where((goal) => goal.status != GoalStatus.archived).toList();
    final recentTxs = data.transactions.take(6).toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // Period Selector & Quick Action Bar
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () =>
                        ref.read(selectedMonthProvider.notifier).previousMonth(),
                  ),
                  Text(
                    '${s.monthName(selectedMonth.month)} ${MoneyFormatter.localizeDigits('${selectedMonth.year}', settings.numeralScript)}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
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
              if (wealth.unconvertedCurrencies.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: g.warningColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Missing FX rate: ${wealth.unconvertedCurrencies.join(', ')} → $currency',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: g.warningColor,
                    ),
                  ),
                ),
              FilledButton.icon(
                onPressed: () => showAddTransactionModal(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(s.addTransaction),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // First-Run Onboarding Card (Zero fake financial data)
        if (data.accounts.isEmpty) ...[
          GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            accentBorderColor: g.tealAccent.withValues(alpha: 0.5),
            child: Row(
              children: [
                Icon(Icons.account_balance_wallet_outlined,
                    size: 36, color: g.tealAccent),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.motto,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: g.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.emptyDashboardHint,
                        style: TextStyle(fontSize: 13, color: g.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: onOpenAccounts,
                  child: Text(s.addAccount),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 4-Card KPI Summary Grid
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 900 ? 4 : 2;
            final itemWidth =
                (constraints.maxWidth - (12 * (cols - 1))) / cols;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: itemWidth,
                  child: _kpiCard(
                    context: context,
                    lowGpu: settings.lowGpuSolidMode,
                    title: s.totalBalance,
                    amountMinor: wealth.totalActiveBalanceMinor,
                    currency: currency,
                    valueColor: g.textPrimary,
                    subtitle: wealth.netWorthMinor !=
                            wealth.totalActiveBalanceMinor
                        ? '${s.netWorth}: ${MoneyFormatter.format(amountMinor: wealth.netWorthMinor, currencyCode: currency, grouping: settings.groupingStyle, script: settings.numeralScript, showDecimals: false)}'
                        : '${data.accounts.where((a) => !a.isArchived).length} ${s.navAccounts}',
                    accent: g.tealAccent,
                  ),
                ),
                SizedBox(
                  width: itemWidth,
                  child: _kpiCard(
                    context: context,
                    lowGpu: settings.lowGpuSolidMode,
                    title: s.monthlyIncome,
                    amountMinor: monthly.totalIncomeMinor,
                    currency: currency,
                    valueColor: g.incomeColor,
                    showSign: true,
                    subtitle: '↓ ${s.monthName(selectedMonth.month)}',
                    accent: g.incomeColor,
                  ),
                ),
                SizedBox(
                  width: itemWidth,
                  child: _kpiCard(
                    context: context,
                    lowGpu: settings.lowGpuSolidMode,
                    title: s.monthlyExpenses,
                    amountMinor: -monthly.netExpenseMinor,
                    currency: currency,
                    valueColor: g.expenseColor,
                    subtitle: monthly.totalRefundsMinor > 0
                        ? 'Refunds offset: ${MoneyFormatter.format(amountMinor: monthly.totalRefundsMinor, currencyCode: currency, grouping: settings.groupingStyle, script: settings.numeralScript, showDecimals: false)}'
                        : '↑ ${s.monthName(selectedMonth.month)}',
                    accent: g.expenseColor,
                  ),
                ),
                SizedBox(
                  width: itemWidth,
                  child: _kpiCard(
                    context: context,
                    lowGpu: settings.lowGpuSolidMode,
                    title: s.netSavings,
                    amountMinor: monthly.netSavingsMinor,
                    currency: currency,
                    valueColor: monthly.netSavingsMinor >= 0
                        ? g.tealAccent
                        : g.expenseColor,
                    showSign: true,
                    subtitle:
                        '${s.savingsRate}: ${MoneyFormatter.formatBasisPointsPercent(monthly.savingsRateBasisPoints, script: settings.numeralScript)}',
                    accent: g.warningColor,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),

        // Middle Row: 6-Month Chart + Accounts Overview
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 7,
                child: _buildTrendChartCard(context, ref, trends, currency),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 5,
                child: _buildAccountsSummaryCard(context, ref, wealth),
              ),
            ],
          )
        else ...[
          _buildTrendChartCard(context, ref, trends, currency),
          const SizedBox(height: 12),
          _buildAccountsSummaryCard(context, ref, wealth),
        ],
        const SizedBox(height: 12),

        // Bottom Row: Recent Transactions + Budgets + Savings Goals
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: _buildRecentTxCard(context, ref, data, recentTxs),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: _buildBudgetsCard(
                  context,
                  ref,
                  data,
                  activeBudgets,
                  DatePeriod.forMonth(selectedMonth.year, selectedMonth.month),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: _buildGoalsCard(context, ref, data, activeGoals),
              ),
            ],
          )
        else ...[
          _buildRecentTxCard(context, ref, data, recentTxs),
          const SizedBox(height: 12),
          _buildBudgetsCard(
            context,
            ref,
            data,
            activeBudgets,
            DatePeriod.forMonth(selectedMonth.year, selectedMonth.month),
          ),
          const SizedBox(height: 12),
          _buildGoalsCard(context, ref, data, activeGoals),
        ],
      ],
    );
  }

  Widget _kpiCard({
    required BuildContext context,
    required bool lowGpu,
    required String title,
    required int amountMinor,
    required String currency,
    required Color valueColor,
    required String subtitle,
    required Color accent,
    bool showSign = false,
  }) {
    final g = context.glass;
    return GlassSurface(
      lowGpuSolidMode: lowGpu,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: g.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          MoneyText(
            amountMinor: amountMinor,
            currencyCode: currency,
            showSign: showSign,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: valueColor,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(fontSize: 11.5, color: g.textMuted),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildTrendChartCard(
    BuildContext context,
    WidgetRef ref,
    List<dynamic> trends,
    String currency,
  ) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = ref.watch(appSettingsProvider);

    var maxMinor = 100000;
    for (final pt in trends) {
      if (pt.incomeMinor > maxMinor) maxMinor = pt.incomeMinor as int;
      if (pt.expenseMinor > maxMinor) maxMinor = pt.expenseMinor as int;
    }

    return GlassSurface(
      lowGpuSolidMode: settings.lowGpuSolidMode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.incomeVsExpense,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: g.textPrimary,
                ),
              ),
              Row(
                children: [
                  _legendDot(g.incomeColor, s.income, g.textSecondary),
                  const SizedBox(width: 10),
                  _legendDot(g.expenseColor, s.expense, g.textSecondary),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Tier-3 Opaque Data Well ensures crisp chart readability with zero blur noise
          DataWell(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
            child: SizedBox(
              height: 170,
              child: BarChart(
                BarChartData(
                  maxY: (maxMinor / 100.0) * 1.15,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: g.divider,
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 54,
                        getTitlesWidget: (val, meta) => Text(
                          MoneyFormatter.formatCompact(
                            amountMinor: (val * 100).round(),
                            currencyCode: currency,
                            grouping: settings.groupingStyle,
                            script: settings.numeralScript,
                          ),
                          style: TextStyle(fontSize: 10, color: g.textMuted),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (val, meta) {
                          final idx = val.toInt();
                          if (idx < 0 || idx >= trends.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              s.monthName(trends[idx].month as int),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: g.textSecondary,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < trends.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 4,
                        barRods: [
                          BarChartRodData(
                            toY: (trends[i].incomeMinor as int) / 100.0,
                            color: g.incomeColor,
                            width: 11,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          BarChartRodData(
                            toY: (trends[i].expenseMinor as int) / 100.0,
                            color: g.expenseColor,
                            width: 11,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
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

  Widget _buildAccountsSummaryCard(
    BuildContext context,
    WidgetRef ref,
    dynamic wealth,
  ) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = ref.watch(appSettingsProvider);
    final activeSnapshots = wealth.accountSnapshots
        .where((snap) => !snap.account.isArchived)
        .take(4)
        .toList();

    return GlassSurface(
      lowGpuSolidMode: settings.lowGpuSolidMode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  s.accountsOverview,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: g.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(onPressed: onOpenAccounts, child: Text(s.viewAll)),
            ],
          ),
          const SizedBox(height: 6),
          if (activeSnapshots.isEmpty)
            DataWell(
              child: Text(s.noDataYet, style: TextStyle(color: g.textMuted)),
            )
          else
            Column(
              children: [
                for (final snap in activeSnapshots) ...[
                  DataWell(
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: SpendlyIcons.parseHex(snap.account.colorHex)
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            SpendlyIcons.fromKey(snap.account.iconKey),
                            size: 18,
                            color: SpendlyIcons.parseHex(snap.account.colorHex),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                snap.account.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: g.textPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                s.accountTypeLabel(snap.account.type),
                                style:
                                    TextStyle(fontSize: 11, color: g.textMuted),
                              ),
                            ],
                          ),
                        ),
                        MoneyText(
                          amountMinor: snap.nativeBalanceMinor,
                          currencyCode: snap.account.currency,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: g.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildRecentTxCard(
    BuildContext context,
    WidgetRef ref,
    SpendlyAppData data,
    List<MoneyTransaction> recent,
  ) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = data.settings;

    return GlassSurface(
      lowGpuSolidMode: settings.lowGpuSolidMode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  s.recentTransactions,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: g.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(onPressed: onOpenTransactions, child: Text(s.viewAll)),
            ],
          ),
          const SizedBox(height: 6),
          if (recent.isEmpty)
            DataWell(
              child: Text(s.noDataYet, style: TextStyle(color: g.textMuted)),
            )
          else
            Column(
              children: [
                for (final tx in recent) ...[
                  DataWell(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tx.description.isEmpty
                                    ? s.txTypeLabel(tx.type)
                                    : tx.description,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: g.textPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${data.categoryById(tx.categoryId)?.localizedName(settings.languageCode) ?? s.txTypeLabel(tx.type)} • ${data.accountById(tx.accountId)?.name ?? ''}',
                                style:
                                    TextStyle(fontSize: 11, color: g.textMuted),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        MoneyText(
                          amountMinor: (tx.type == TransactionType.expense ||
                                  tx.type == TransactionType.transferOut)
                              ? -tx.amountMinor
                              : tx.amountMinor,
                          currencyCode: tx.currency,
                          showSign: true,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: tx.type == TransactionType.income ||
                                    tx.type == TransactionType.refund
                                ? g.incomeColor
                                : (tx.type.isTransfer
                                    ? g.tealAccent
                                    : g.expenseColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildBudgetsCard(
    BuildContext context,
    WidgetRef ref,
    SpendlyAppData data,
    List<Budget> activeBudgets,
    DatePeriod period,
  ) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final engine = ref.watch(financialEngineProvider);
    final settings = data.settings;

    return GlassSurface(
      lowGpuSolidMode: settings.lowGpuSolidMode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  s.budgetProgress,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: g.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(onPressed: onOpenBudgets, child: Text(s.viewAll)),
            ],
          ),
          const SizedBox(height: 6),
          if (activeBudgets.isEmpty)
            DataWell(
              child: Text(s.noDataYet, style: TextStyle(color: g.textMuted)),
            )
          else
            Column(
              children: [
                for (final b in activeBudgets.take(4)) ...[
                  Builder(
                    builder: (_) {
                      final util = engine.computeBudgetUtilization(
                        budget: b,
                        period: b.periodType == BudgetPeriodType.weekly
                            ? DatePeriod.forWeek(DateTime.now())
                            : period,
                        transactions: data.transactions,
                        rates: data.exchangeRates,
                      );
                      final barColor = util.isOverBudget
                          ? g.expenseColor
                          : (util.isNearLimit ? g.warningColor : g.incomeColor);
                      final pct =
                          (util.utilizationBasisPoints / 10000.0).clamp(0.0, 1.0);
                      final label = b.categoryId == null
                          ? (s.isBn ? 'সামগ্রিক বাজেট' : 'Overall Budget')
                          : (data
                                  .categoryById(b.categoryId)
                                  ?.localizedName(settings.languageCode) ??
                              'Budget');
                      return DataWell(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                      color: g.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  MoneyFormatter.formatBasisPointsPercent(
                                    util.utilizationBasisPoints,
                                    script: settings.numeralScript,
                                  ),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                    color: barColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 7,
                                backgroundColor: g.divider,
                                valueColor: AlwaysStoppedAnimation(barColor),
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
        ],
      ),
    );
  }

  Widget _buildGoalsCard(
    BuildContext context,
    WidgetRef ref,
    SpendlyAppData data,
    List<SavingsGoal> goals,
  ) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final engine = ref.watch(financialEngineProvider);
    final settings = data.settings;

    return GlassSurface(
      lowGpuSolidMode: settings.lowGpuSolidMode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  s.savingsGoalProgress,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: g.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(onPressed: onOpenGoals, child: Text(s.viewAll)),
            ],
          ),
          const SizedBox(height: 6),
          if (goals.isEmpty)
            DataWell(
              child: Text(s.noDataYet, style: TextStyle(color: g.textMuted)),
            )
          else
            Column(
              children: [
                for (final goal in goals.take(3)) ...[
                  Builder(
                    builder: (_) {
                      final prog = engine.computeGoalProgress(
                        goal: goal,
                        contributions: data.contributions,
                        rates: data.exchangeRates,
                      );
                      final pct =
                          (prog.progressBasisPoints / 10000.0).clamp(0.0, 1.0);
                      return DataWell(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    goal.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                      color: g.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  MoneyFormatter.formatBasisPointsPercent(
                                    prog.progressBasisPoints,
                                    script: settings.numeralScript,
                                  ),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                    color: g.incomeColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 6,
                                backgroundColor: g.divider,
                                valueColor:
                                    AlwaysStoppedAnimation(g.incomeColor),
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
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label, Color textColor) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 11.5, color: textColor)),
        ],
      );
}
