import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money_formatter.dart';
import '../../../core/theme/spendly_theme.dart';
import '../../../core/utils/date_period.dart';
import '../../../domain/models/models.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/money_text.dart';

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    final selectedMonth = ref.watch(selectedMonthProvider);
    final engine = ref.watch(financialEngineProvider);

    if (data == null) return const Center(child: CircularProgressIndicator());
    final settings = data.settings;
    final monthPeriod =
        DatePeriod.forMonth(selectedMonth.year, selectedMonth.month);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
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
                    '${s.navBudgets} • ${s.monthName(selectedMonth.month)} ${MoneyFormatter.localizeDigits('${selectedMonth.year}', settings.numeralScript)}',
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
              FilledButton.icon(
                onPressed: () => _showBudgetDialog(context, ref, data),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(s.addBudget),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (data.budgets.isEmpty)
          GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  s.isBn
                      ? 'মাসিক বা সাপ্তাহিক ব্যয় সীমা নির্ধারণ করতে নতুন বাজেট যোগ করুন।'
                      : 'Create monthly or weekly spending limits per category or overall. Transfers are excluded and refunds automatically reduce spent totals.',
                  style: TextStyle(color: g.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 780 ? 2 : 1;
              final w = (constraints.maxWidth - (12 * (cols - 1))) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final b in data.budgets)
                    SizedBox(
                      width: w,
                      child: Builder(
                        builder: (_) {
                          final period = b.periodType == BudgetPeriodType.weekly
                              ? DatePeriod.forWeek(DateTime.now())
                              : monthPeriod;
                          final util = engine.computeBudgetUtilization(
                            budget: b,
                            period: period,
                            transactions: data.transactions,
                            rates: data.exchangeRates,
                          );
                          final barColor = util.isOverBudget
                              ? g.expenseColor
                              : (util.isNearLimit
                                  ? g.warningColor
                                  : g.incomeColor);
                          final cat = data.categoryById(b.categoryId);
                          final title = cat != null
                              ? cat.localizedName(settings.languageCode)
                              : (s.isBn ? 'সামগ্রিক ব্যয় সীমা' : 'Overall Spending Limit');

                          return GlassSurface(
                            lowGpuSolidMode: settings.lowGpuSolidMode,
                            accentBorderColor: util.isOverBudget
                                ? g.expenseColor.withValues(alpha: 0.65)
                                : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              color: g.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            '${b.periodType.dbValue.toUpperCase()}${b.rolloverEnabled ? ' • Rollover ON' : ''}',
                                            style: TextStyle(
                                                fontSize: 11,
                                                color: g.textMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(Icons.delete_outline,
                                          size: 18, color: g.expenseColor),
                                      onPressed: () async {
                                        await ref
                                            .read(repositoryProvider)
                                            .deleteBudget(b.id);
                                        await ref
                                            .read(spendlyDataProvider.notifier)
                                            .refresh();
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                DataWell(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          MoneyText(
                                            amountMinor: util.spentMinor,
                                            currencyCode: b.currency,
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: barColor,
                                            ),
                                          ),
                                          Text(
                                            '/ ${MoneyFormatter.format(amountMinor: util.effectiveLimitMinor, currencyCode: b.currency, grouping: settings.groupingStyle, script: settings.numeralScript)}',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: g.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(99),
                                        child: LinearProgressIndicator(
                                          value: (util.utilizationBasisPoints /
                                                  10000.0)
                                              .clamp(0.0, 1.0),
                                          minHeight: 8,
                                          backgroundColor: g.divider,
                                          valueColor:
                                              AlwaysStoppedAnimation(barColor),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            util.isOverBudget
                                                ? 'Over by ${MoneyFormatter.format(amountMinor: -util.remainingMinor, currencyCode: b.currency, grouping: settings.groupingStyle, script: settings.numeralScript)}'
                                                : 'Remaining: ${MoneyFormatter.format(amountMinor: util.remainingMinor, currencyCode: b.currency, grouping: settings.groupingStyle, script: settings.numeralScript)}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: barColor,
                                            ),
                                          ),
                                          Text(
                                            MoneyFormatter
                                                .formatBasisPointsPercent(
                                              util.utilizationBasisPoints,
                                              script: settings.numeralScript,
                                            ),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: barColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (util.rolloverMinor > 0)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 4),
                                          child: Text(
                                            'Includes +${MoneyFormatter.format(amountMinor: util.rolloverMinor, currencyCode: b.currency, grouping: settings.groupingStyle, script: settings.numeralScript)} rolled over from prior period',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: g.tealAccent,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  Future<void> _showBudgetDialog(
    BuildContext context,
    WidgetRef ref,
    SpendlyAppData data,
  ) async {
    final s = ref.read(appStringsProvider);
    final limitCtrl = TextEditingController();
    String? catId;
    var period = BudgetPeriodType.monthly;
    var rollover = false;

    final expenseCats = data.categories
        .where((c) => !c.isArchived && c.kind == CategoryKind.expense)
        .toList();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(s.addBudget),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String?>(
                  initialValue: catId,
                  decoration: InputDecoration(labelText: s.category),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(s.isBn
                          ? 'সামগ্রিক ব্যয় সীমা (সকল খাত)'
                          : 'Overall Spending Limit (All Categories)'),
                    ),
                    ...expenseCats.map(
                      (c) => DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.localizedName(data.settings.languageCode)),
                      ),
                    ),
                  ],
                  onChanged: (v) => setSt(() => catId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<BudgetPeriodType>(
                  initialValue: period,
                  decoration: const InputDecoration(labelText: 'Period'),
                  items: const [
                    DropdownMenuItem(
                        value: BudgetPeriodType.monthly,
                        child: Text('Monthly')),
                    DropdownMenuItem(
                        value: BudgetPeriodType.weekly, child: Text('Weekly')),
                  ],
                  onChanged: (v) => setSt(() => period = v!),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: limitCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText:
                        'Budget Limit (${data.settings.reportingCurrency})',
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Roll over unspent surplus'),
                  subtitle: const Text(
                    'Carries remaining positive balance into next period',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  value: rollover,
                  onChanged: (v) => setSt(() => rollover = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
            FilledButton(
              onPressed: () async {
                final minor = MoneyFormatter.parseToMinorUnits(limitCtrl.text);
                if (minor == null || minor <= 0) return;
                await ref.read(repositoryProvider).createBudget(
                      categoryId: catId,
                      periodType: period,
                      limitMinor: minor,
                      currency: data.settings.reportingCurrency,
                      rolloverEnabled: rollover,
                    );
                await ref.read(spendlyDataProvider.notifier).refresh();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}
