import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money_formatter.dart';
import '../../../core/theme/spendly_theme.dart';
import '../../../domain/models/models.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/money_text.dart';

class SavingsGoalsScreen extends ConsumerWidget {
  const SavingsGoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    final engine = ref.watch(financialEngineProvider);

    if (data == null) return const Center(child: CircularProgressIndicator());
    final settings = data.settings;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.navSavingsGoals,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: g.textPrimary,
                      ),
                    ),
                    Text(
                      s.isBn
                          ? 'সঞ্চয় লক্ষ্যমাত্রা আলাদাভাবে ট্র্যাক হয় এবং নিট সম্পদ দ্বিগুণ গণনা করে না।'
                          : 'Goal targets track earmarked savings progress separately without double-counting account net worth or inflating income.',
                      style: TextStyle(fontSize: 11.5, color: g.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () => _showCreateGoalDialog(context, ref, data),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(s.addGoal),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (data.goals.isEmpty)
          GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(s.noDataYet, style: TextStyle(color: g.textMuted)),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 900
                  ? 3
                  : (constraints.maxWidth >= 580 ? 2 : 1);
              final w = (constraints.maxWidth - (12 * (cols - 1))) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final goal in data.goals)
                    SizedBox(
                      width: w,
                      child: Builder(
                        builder: (_) {
                          final prog = engine.computeGoalProgress(
                            goal: goal,
                            contributions: data.contributions,
                            rates: data.exchangeRates,
                          );
                          final linkedAcc = goal.linkedAccountId != null
                              ? data.accountById(goal.linkedAccountId!)
                              : null;

                          return GlassSurface(
                            lowGpuSolidMode: settings.lowGpuSolidMode,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        goal.name,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: g.textPrimary,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(Icons.delete_outline,
                                          size: 18, color: g.expenseColor),
                                      onPressed: () async {
                                        await ref
                                            .read(repositoryProvider)
                                            .deleteSavingsGoal(goal.id);
                                        await ref
                                            .read(spendlyDataProvider.notifier)
                                            .refresh();
                                      },
                                    ),
                                  ],
                                ),
                                if (linkedAcc != null)
                                  Text(
                                    'Linked account: ${linkedAcc.name}',
                                    style: TextStyle(
                                        fontSize: 11, color: g.tealAccent),
                                  ),
                                const SizedBox(height: 10),
                                DataWell(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      MoneyText(
                                        amountMinor: prog.contributedMinor,
                                        currencyCode: goal.currency,
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          color: g.incomeColor,
                                        ),
                                      ),
                                      Text(
                                        'of ${MoneyFormatter.format(amountMinor: goal.targetMinor, currencyCode: goal.currency, grouping: settings.groupingStyle, script: settings.numeralScript)}',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: g.textSecondary),
                                      ),
                                      const SizedBox(height: 8),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(99),
                                        child: LinearProgressIndicator(
                                          value: (prog.progressBasisPoints /
                                                  10000.0)
                                              .clamp(0.0, 1.0),
                                          minHeight: 8,
                                          backgroundColor: g.divider,
                                          valueColor: AlwaysStoppedAnimation(
                                              g.incomeColor),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            '${MoneyFormatter.formatBasisPointsPercent(prog.progressBasisPoints, script: settings.numeralScript)} • ${goal.status.dbValue.toUpperCase()}',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: g.textPrimary,
                                            ),
                                          ),
                                          if (goal.targetDate != null)
                                            Text(
                                              '${goal.targetDate!.year}-${goal.targetDate!.month.toString().padLeft(2, '0')}',
                                              style: TextStyle(
                                                  fontSize: 11,
                                                  color: g.textMuted),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    onPressed: () => _showContributeDialog(
                                        context, ref, data, goal),
                                    icon: const Icon(Icons.savings_outlined,
                                        size: 16),
                                    label: Text(s.addContribution),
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

  Future<void> _showCreateGoalDialog(
    BuildContext context,
    WidgetRef ref,
    SpendlyAppData data,
  ) async {
    final s = ref.read(appStringsProvider);
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    String? linkedAccId;
    final activeAccs = data.accounts.where((a) => !a.isArchived).toList();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(s.addGoal),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration:
                    const InputDecoration(labelText: 'Goal Name (e.g. Emergency Fund)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: targetCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Target Amount (${data.settings.reportingCurrency})',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: linkedAccId,
                decoration: const InputDecoration(
                    labelText: 'Optional Linked Savings Account'),
                items: [
                  const DropdownMenuItem<String?>(
                      value: null, child: Text('None (Goal Tracker Only)')),
                  ...activeAccs.map(
                    (a) => DropdownMenuItem<String?>(
                      value: a.id,
                      child: Text('${a.name} (${a.currency})'),
                    ),
                  ),
                ],
                onChanged: (v) => setSt(() => linkedAccId = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
            FilledButton(
              onPressed: () async {
                final minor = MoneyFormatter.parseToMinorUnits(targetCtrl.text);
                if (nameCtrl.text.trim().isEmpty || minor == null || minor <= 0) return;
                await ref.read(repositoryProvider).createSavingsGoal(
                      name: nameCtrl.text.trim(),
                      targetMinor: minor,
                      currency: data.settings.reportingCurrency,
                      linkedAccountId: linkedAccId,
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

  Future<void> _showContributeDialog(
    BuildContext context,
    WidgetRef ref,
    SpendlyAppData data,
    SavingsGoal goal,
  ) async {
    final s = ref.read(appStringsProvider);
    final amtCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final activeAccs = data.accounts.where((a) => !a.isArchived).toList();
    String? fromAccId = activeAccs.isNotEmpty ? activeAccs.first.id : null;
    var doTransfer = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text('${s.addContribution}: ${goal.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amtCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration:
                    InputDecoration(labelText: 'Contribution (${goal.currency})'),
              ),
              const SizedBox(height: 10),
              if (activeAccs.isNotEmpty)
                DropdownButtonFormField<String?>(
                  initialValue: fromAccId,
                  decoration: const InputDecoration(labelText: 'Source Account'),
                  items: activeAccs
                      .map((a) => DropdownMenuItem<String?>(
                            value: a.id,
                            child: Text(a.name),
                          ))
                      .toList(),
                  onChanged: (v) => setSt(() => fromAccId = v),
                ),
              if (goal.linkedAccountId != null &&
                  fromAccId != null &&
                  fromAccId != goal.linkedAccountId)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Transfer money to linked account'),
                  value: doTransfer,
                  onChanged: (v) => setSt(() => doTransfer = v),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: InputDecoration(labelText: s.notes),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
            FilledButton(
              onPressed: () async {
                final minor = MoneyFormatter.parseToMinorUnits(amtCtrl.text);
                if (minor == null || minor <= 0) return;
                await ref.read(repositoryProvider).addGoalContribution(
                      goalId: goal.id,
                      amountMinor: minor,
                      currency: goal.currency,
                      fromAccountId: fromAccId,
                      transferToLinkedAccount: doTransfer,
                      note: noteCtrl.text.trim(),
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
