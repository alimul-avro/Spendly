import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/currency.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/theme/spendly_theme.dart';
import '../../../domain/models/models.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/money_text.dart';

class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    final wealth = ref.watch(wealthSummaryProvider);
    if (data == null || wealth == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final settings = data.settings;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // Summary Banner distinguishing Total Active Balance vs Net Worth
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 12,
            children: [
              Wrap(
                spacing: 24,
                runSpacing: 8,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.totalBalance,
                          style: TextStyle(fontSize: 12, color: g.textSecondary)),
                      MoneyText(
                        amountMinor: wealth.totalActiveBalanceMinor,
                        currencyCode: wealth.reportingCurrency,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: g.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.netWorth,
                          style: TextStyle(fontSize: 12, color: g.textSecondary)),
                      MoneyText(
                        amountMinor: wealth.netWorthMinor,
                        currencyCode: wealth.reportingCurrency,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: g.tealAccent,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              FilledButton.icon(
                onPressed: () => _showAccountDialog(context, ref),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(s.addAccount),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (wealth.accountSnapshots.isEmpty)
          GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(s.emptyDashboardHint,
                    style: TextStyle(color: g.textSecondary)),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 900
                  ? 3
                  : (constraints.maxWidth >= 560 ? 2 : 1);
              final cardW = (constraints.maxWidth - (12 * (cols - 1))) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final snap in wealth.accountSnapshots)
                    SizedBox(
                      width: cardW,
                      child: GlassSurface(
                        lowGpuSolidMode: settings.lowGpuSolidMode,
                        accentBorderColor:
                            SpendlyIcons.parseHex(snap.account.colorHex)
                                .withValues(alpha: snap.account.isArchived ? 0.25 : 0.6),
                        child: Opacity(
                          opacity: snap.account.isArchived ? 0.72 : 1.0,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: SpendlyIcons.parseHex(
                                              snap.account.colorHex)
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      SpendlyIcons.fromKey(snap.account.iconKey),
                                      size: 18,
                                      color: SpendlyIcons.parseHex(
                                          snap.account.colorHex),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          snap.account.name,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14,
                                            color: g.textPrimary,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          '${s.accountTypeLabel(snap.account.type)} • ${snap.account.currency}${snap.account.isArchived ? ' (Archived)' : ''}',
                                          style: TextStyle(
                                              fontSize: 11.5, color: g.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    onSelected: (act) async {
                                      final repo = ref.read(repositoryProvider);
                                      if (act == 'edit') {
                                        await _showAccountDialog(context, ref,
                                            existing: snap.account);
                                      } else if (act == 'archive') {
                                        await repo.setAccountArchived(
                                            snap.account.id,
                                            !snap.account.isArchived);
                                        await ref
                                            .read(spendlyDataProvider.notifier)
                                            .refresh();
                                      } else if (act == 'delete') {
                                        try {
                                          await repo.deleteAccountSafely(
                                              snap.account.id);
                                          await ref
                                              .read(spendlyDataProvider.notifier)
                                              .refresh();
                                        } catch (e) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              SnackBar(
                                                  content: Text(e.toString())),
                                            );
                                          }
                                        }
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      const PopupMenuItem(
                                          value: 'edit', child: Text('Edit')),
                                      PopupMenuItem(
                                        value: 'archive',
                                        child: Text(snap.account.isArchived
                                            ? s.unarchive
                                            : s.archive),
                                      ),
                                      PopupMenuItem(
                                          value: 'delete',
                                          child: Text(s.delete)),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              DataWell(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    MoneyText(
                                      amountMinor: snap.nativeBalanceMinor,
                                      currencyCode: snap.account.currency,
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: snap.nativeBalanceMinor >= 0
                                            ? g.incomeColor
                                            : g.expenseColor,
                                      ),
                                    ),
                                    if (snap.account.currency !=
                                        wealth.reportingCurrency)
                                      Text(
                                        snap.missingExchangeRate
                                            ? 'Add ${snap.account.currency}→${wealth.reportingCurrency} rate in Settings'
                                            : '≈ ${MoneyFormatter.format(amountMinor: snap.reportingBalanceMinor!, currencyCode: wealth.reportingCurrency, grouping: settings.groupingStyle, script: settings.numeralScript)}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: snap.missingExchangeRate
                                              ? g.warningColor
                                              : g.textMuted,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  Future<void> _showAccountDialog(
    BuildContext context,
    WidgetRef ref, {
    Account? existing,
  }) async {
    final s = ref.read(appStringsProvider);
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final openCtrl = TextEditingController(
      text: existing != null
          ? '${existing.openingBalanceMinor ~/ 100}.${(existing.openingBalanceMinor.abs() % 100).toString().padLeft(2, '0')}'
          : '0.00',
    );
    var type = existing?.type ?? AccountType.bank;
    var currency = existing?.currency ?? 'BDT';
    var colorHex = existing?.colorHex ?? '#10B981';

    final colors = ['#10B981', '#0F766E', '#F59E0B', '#EC4899', '#3B82F6', '#8B5CF6'];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(existing == null ? s.addAccount : 'Edit Account'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Account Name (e.g. BRAC Bank, bKash, Cash)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<AccountType>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Account Type'),
                  items: AccountType.values
                      .map((t) => DropdownMenuItem(
                            value: t,
                            child: Text(s.accountTypeLabel(t)),
                          ))
                      .toList(),
                  onChanged: (v) => setSt(() => type = v!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: currency,
                  decoration: InputDecoration(labelText: s.currency),
                  items: SupportedCurrencies.all
                      .map((c) => DropdownMenuItem(
                            value: c.code,
                            child: Text('${c.code} (${c.symbol}) — ${c.nameEn}'),
                          ))
                      .toList(),
                  onChanged: (v) => setSt(() => currency = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: openCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true, signed: true),
                  decoration: InputDecoration(
                    labelText: '${s.openingBalance} ($currency)',
                    helperText: 'Opening balances are never counted as income.',
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final hex in colors)
                      GestureDetector(
                        onTap: () => setSt(() => colorHex = hex),
                        child: CircleAvatar(
                          radius: 14,
                          backgroundColor: SpendlyIcons.parseHex(hex),
                          child: colorHex == hex
                              ? const Icon(Icons.check,
                                  size: 16, color: Colors.white)
                              : null,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final openMinor = MoneyFormatter.parseToMinorUnits(
                  openCtrl.text,
                  allowNegative: true,
                );
                if (name.isEmpty || openMinor == null) return;
                final iconKey = switch (type) {
                  AccountType.cash => 'payments',
                  AccountType.bank => 'account_balance',
                  AccountType.mfs => 'smartphone',
                  AccountType.savings => 'savings',
                  AccountType.custom => 'account_balance_wallet',
                };
                final repo = ref.read(repositoryProvider);
                if (existing == null) {
                  await repo.createAccount(
                    name: name,
                    type: type,
                    currency: currency,
                    openingBalanceMinor: openMinor,
                    colorHex: colorHex,
                    iconKey: iconKey,
                  );
                } else {
                  await repo.updateAccount(
                    existing.copyWith(
                      name: name,
                      type: type,
                      currency: currency,
                      openingBalanceMinor: openMinor,
                      colorHex: colorHex,
                      iconKey: iconKey,
                    ),
                  );
                }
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
