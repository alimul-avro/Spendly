import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/local_sync/local_sync_widgets.dart';
import '../../../core/money/currency.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/services/update_widgets.dart';
import '../../../core/theme/spendly_theme.dart';
import '../../../domain/models/models.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/money_text.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    if (data == null) return const Center(child: CircularProgressIndicator());

    final settings = data.settings;
    final notifier = ref.read(spendlyDataProvider.notifier);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // 1. Appearance, Liquid Glass & Performance Fallback
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.appearance,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: g.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<SpendlyThemeMode>(
                  segments: [
                    ButtonSegment(
                        value: SpendlyThemeMode.light,
                        icon: const Icon(Icons.light_mode_outlined, size: 16),
                        label: Text(s.lightGlass)),
                    ButtonSegment(
                        value: SpendlyThemeMode.dark,
                        icon: const Icon(Icons.dark_mode_outlined, size: 16),
                        label: Text(s.darkGlass)),
                    ButtonSegment(
                        value: SpendlyThemeMode.system,
                        icon: const Icon(Icons.brightness_auto_outlined, size: 16),
                        label: Text(s.systemTheme)),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (v) => notifier.updateSettings(
                    settings.copyWith(themeMode: v.first),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              DataWell(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.lowGpuFallback,
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: g.textPrimary)),
                      subtitle: Text(
                        'Disables backdrop blur and switches to solid high-contrast surfaces for modest GPUs.',
                        style: TextStyle(fontSize: 11.5, color: g.textMuted),
                      ),
                      value: settings.lowGpuSolidMode,
                      onChanged: (v) => notifier.updateSettings(
                        settings.copyWith(lowGpuSolidMode: v),
                      ),
                    ),
                    Divider(height: 1, color: g.divider),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.reducedMotion,
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: g.textPrimary)),
                      subtitle: Text(
                        'Minimizes transition motion for accessibility and battery savings.',
                        style: TextStyle(fontSize: 11.5, color: g.textMuted),
                      ),
                      value: settings.reducedMotion,
                      onChanged: (v) => notifier.updateSettings(
                        settings.copyWith(reducedMotion: v),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Bilingual Language & Independent Numeral Script Selection
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.languageAndNumerals,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: g.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(s.interfaceLanguage,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: g.textSecondary)),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'en', label: Text('English')),
                    ButtonSegment(value: 'bn', label: Text('বাংলা (Bengali)')),
                  ],
                  selected: {settings.languageCode},
                  onSelectionChanged: (v) => notifier.updateSettings(
                    settings.copyWith(languageCode: v.first),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(s.numeralStyle,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: g.textSecondary)),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<NumeralScript>(
                  segments: [
                    ButtonSegment(
                        value: NumeralScript.english,
                        label: Text(s.englishNumerals)),
                    ButtonSegment(
                        value: NumeralScript.bengali,
                        label: Text(s.bengaliNumerals)),
                  ],
                  selected: {settings.numeralScript},
                  onSelectionChanged: (v) => notifier.updateSettings(
                    settings.copyWith(numeralScript: v.first),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              DataWell(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text('Live Formatting Preview:',
                          style: TextStyle(fontSize: 12, color: g.textSecondary),
                          overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 8),
                    MoneyText(
                      amountMinor: 12545075,
                      currencyCode: settings.reportingCurrency,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: g.incomeColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Local sync
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: LocalSyncSettings(
            ref.watch(localSyncProvider),
            bengali: s.isBn,
          ),
        ),
        const SizedBox(height: 12),

        // Updates
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                UpdateTexts(bengali: s.isBn).title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: g.textPrimary,
                ),
              ),
              UpdateSettings(bengali: s.isBn),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Reporting Currency, Number Grouping & Offline Exchange Rates
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      s.currencyAndRates,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: g.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => _showAddRateDialog(context, ref),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add FX Rate'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: 240,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: settings.reportingCurrency,
                      decoration:
                          InputDecoration(labelText: s.reportingCurrency),
                      items: SupportedCurrencies.all
                          .map((c) => DropdownMenuItem(
                                value: c.code,
                                child: Text(
                                  '${c.code} (${c.symbol}) — ${c.nameEn}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          notifier.updateSettings(
                            settings.copyWith(reportingCurrency: v),
                          );
                        }
                      },
                    ),
                  ),
                  SizedBox(
                    width: 260,
                    child: DropdownButtonFormField<NumberGroupingStyle>(
                      isExpanded: true,
                      initialValue: settings.groupingStyle,
                      decoration: InputDecoration(labelText: s.numberGrouping),
                      items: [
                        DropdownMenuItem(
                            value: NumberGroupingStyle.lakhCrore,
                            child: Text(s.lakhCrore,
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: NumberGroupingStyle.international,
                            child: Text(s.internationalGrouping,
                                overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          notifier.updateSettings(
                            settings.copyWith(groupingStyle: v),
                          );
                        }
                      },
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: settings.firstDayOfWeek,
                      decoration: InputDecoration(labelText: s.firstDayOfWeek),
                      items: const [
                        DropdownMenuItem(
                            value: DateTime.saturday, child: Text('Saturday (শনি)')),
                        DropdownMenuItem(
                            value: DateTime.sunday, child: Text('Sunday (রবি)')),
                        DropdownMenuItem(
                            value: DateTime.monday, child: Text('Monday (সোম)')),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          notifier.updateSettings(
                            settings.copyWith(firstDayOfWeek: v),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Offline Exchange Rates (Historical rates preserved)',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: g.textSecondary),
              ),
              const SizedBox(height: 6),
              for (final r in data.exchangeRates.take(10)) ...[
                DataWell(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '1 ${r.fromCurrency} = ${MoneyMath.formatRateMicros(r.rateMicros)} ${r.toCurrency}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: g.textPrimary,
                        ),
                      ),
                      Text(
                        'Effective ${r.effectiveDate.year}-${r.effectiveDate.month.toString().padLeft(2, '0')}-${r.effectiveDate.day.toString().padLeft(2, '0')}',
                        style: TextStyle(fontSize: 11.5, color: g.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showAddRateDialog(BuildContext context, WidgetRef ref) async {
    var from = 'USD';
    var to = 'BDT';
    final rateCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Add Manual Exchange Rate'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: from,
                      decoration: const InputDecoration(labelText: 'From'),
                      items: SupportedCurrencies.all
                          .map((c) => DropdownMenuItem(
                              value: c.code, child: Text(c.code)))
                          .toList(),
                      onChanged: (v) => setSt(() => from = v!),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: to,
                      decoration: const InputDecoration(labelText: 'To'),
                      items: SupportedCurrencies.all
                          .map((c) => DropdownMenuItem(
                              value: c.code, child: Text(c.code)))
                          .toList(),
                      onChanged: (v) => setSt(() => to = v!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: rateCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Rate (1 $from in $to)',
                  hintText: 'e.g. 121.50',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final micros = MoneyMath.parseRateToMicros(rateCtrl.text);
                if (from == to || micros == null) return;
                await ref.read(repositoryProvider).addExchangeRate(
                      fromCurrency: from,
                      toCurrency: to,
                      rateMicros: micros,
                      note: noteCtrl.text.trim(),
                    );
                await ref.read(spendlyDataProvider.notifier).refresh();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
