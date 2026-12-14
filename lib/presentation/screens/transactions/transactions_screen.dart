import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/money/money_formatter.dart';
import '../../../core/theme/spendly_theme.dart';
import '../../../domain/models/models.dart';
import '../../../domain/services/pdf_report_service.dart';
import '../../../domain/services/transaction_query_engine.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/money_text.dart';
import 'add_transaction_sheet.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  int _tabIndex = 0; // 0 = List, 1 = Calendar, 2 = Recurring Rules
  TransactionQueryState _query = TransactionQueryState.initial();
  bool _showFilters = false;
  final _searchCtrl = TextEditingController();
  final _minAmtCtrl = TextEditingController();
  final _maxAmtCtrl = TextEditingController();

  DateTime _calendarMonth =
      DateTime(DateTime.now().year, DateTime.now().month, 1);
  int? _selectedCalendarDay;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _minAmtCtrl.dispose();
    _maxAmtCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final settings = data.settings;

    return Column(
      children: [
        // Top View Switcher (List | Calendar | Recurring) + Add CTA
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
                  ButtonSegment(
                      value: 0,
                      icon: const Icon(Icons.list_alt_rounded, size: 16),
                      label: Text(s.listView)),
                  ButtonSegment(
                      value: 1,
                      icon: const Icon(Icons.calendar_month_rounded, size: 16),
                      label: Text(s.calendarView)),
                  ButtonSegment(
                      value: 2,
                      icon: const Icon(Icons.repeat_rounded, size: 16),
                      label: Text(s.recurringRules)),
                ],
                selected: {_tabIndex},
                onSelectionChanged: (v) => setState(() => _tabIndex = v.first),
              ),
              FilledButton.icon(
                onPressed: () {
                  if (_tabIndex == 2) {
                    _showAddRecurringDialog(context, data);
                  } else {
                    showAddTransactionModal(context);
                  }
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(_tabIndex == 2 ? s.addRecurring : s.addTransaction),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: switch (_tabIndex) {
            0 => _buildListView(context, data),
            1 => _buildCalendarView(context, data),
            _ => _buildRecurringView(context, data),
          },
        ),
      ],
    );
  }

  Widget _buildListView(BuildContext context, SpendlyAppData data) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = data.settings;
    final isBn = settings.languageCode == 'bn';

    // Pure presentation-side sorting & filtering (never modifies DB order)
    final filtered = ref.watch(transactionQueryEngineProvider).execute(
          transactions: data.transactions,
          query: _query,
          accounts: data.accounts,
          categories: data.categories,
          languageCode: settings.languageCode,
          firstDayOfWeek: settings.firstDayOfWeek,
        );

    final activeFilterLabels = _buildActiveFilterLabels(data, isBn);
    final filteredSubs = _query.categoryId == null
        ? const <Subcategory>[]
        : data.subcategories
            .where((sub) => sub.categoryId == _query.categoryId)
            .toList();

    return Column(
      children: [
        // Search, Sort, Filter Toggle & "Export Current View as PDF" Bar
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        hintText: s.search,
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                      ),
                      onChanged: (v) =>
                          setState(() => _query = _query.copyWith(searchQuery: v)),
                    ),
                  ),
                  SizedBox(
                    width: 175,
                    child: DropdownButtonFormField<TransactionSortField>(
                      isExpanded: true,
                      initialValue: _query.sortField,
                      decoration: const InputDecoration(
                        labelText: 'Sort By',
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: TransactionSortField.date,
                            child: Text('Date')),
                        DropdownMenuItem(
                            value: TransactionSortField.amount,
                            child: Text('Amount')),
                        DropdownMenuItem(
                            value: TransactionSortField.type,
                            child: Text('Type')),
                        DropdownMenuItem(
                            value: TransactionSortField.account,
                            child: Text('Account')),
                        DropdownMenuItem(
                            value: TransactionSortField.category,
                            child: Text('Category')),
                        DropdownMenuItem(
                            value: TransactionSortField.description,
                            child: Text('Description')),
                        DropdownMenuItem(
                            value: TransactionSortField.createdAt,
                            child: Text('Creation Date')),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _query = _query.copyWith(sortField: v));
                        }
                      },
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: _query.sortDirection == SortDirection.descending
                        ? 'Descending (Tap for Ascending)'
                        : 'Ascending (Tap for Descending)',
                    icon: Icon(
                      _query.sortDirection == SortDirection.descending
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                      size: 18,
                    ),
                    onPressed: () => setState(
                      () => _query = _query.copyWith(
                        sortDirection:
                            _query.sortDirection == SortDirection.descending
                                ? SortDirection.ascending
                                : SortDirection.descending,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _showFilters = !_showFilters),
                    icon: Icon(
                      _showFilters
                          ? Icons.filter_alt_off_outlined
                          : Icons.filter_alt_outlined,
                      size: 17,
                    ),
                    label: Text(
                      activeFilterLabels.isEmpty
                          ? 'Filters'
                          : 'Filters (${activeFilterLabels.length})',
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _exportCurrentViewPdf(
                      context,
                      data,
                      filtered,
                      activeFilterLabels,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                    label: Text(s.exportCurrentViewPdf),
                  ),
                ],
              ),

              // Active Sort & Filter Summary Strip
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: g.tealAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '${s.sortedBy}: ${_query.sortLabel(isBn: isBn)}  •  ${filtered.length} shown',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: g.tealAccent,
                      ),
                    ),
                  ),
                  for (final label in activeFilterLabels)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(label, style: const TextStyle(fontSize: 11)),
                    ),
                  if (_query.hasActiveFilters ||
                      _query.sortField != TransactionSortField.date ||
                      _query.sortDirection != SortDirection.descending)
                    TextButton(
                      onPressed: _clearAllFilters,
                      child: Text(s.clearAllFilters),
                    ),
                ],
              ),

              // Expandable Advanced Filter Panel
              if (_showFilters) ...[
                const SizedBox(height: 10),
                DataWell(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Period Filter Preset
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final preset in ReportPeriodPreset.values)
                            ChoiceChip(
                              label: Text(preset.name.toUpperCase(),
                                  style: const TextStyle(fontSize: 11)),
                              selected: _query.periodPreset == preset,
                              onSelected: (_) => setState(
                                () => _query =
                                    _query.copyWith(periodPreset: preset),
                              ),
                            ),
                          if (_query.periodPreset == ReportPeriodPreset.custom) ...[
                            OutlinedButton(
                              onPressed: () async {
                                final d = await showDatePicker(
                                  context: context,
                                  initialDate: _query.customStart ?? DateTime.now(),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2100),
                                );
                                if (d != null) {
                                  setState(() =>
                                      _query = _query.copyWith(customStart: d));
                                }
                              },
                              child: Text(
                                  'Start: ${_iso(_query.customStart ?? _query.anchorDate)}'),
                            ),
                            OutlinedButton(
                              onPressed: () async {
                                final d = await showDatePicker(
                                  context: context,
                                  initialDate: _query.customEnd ?? DateTime.now(),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2100),
                                );
                                if (d != null) {
                                  setState(() =>
                                      _query = _query.copyWith(customEnd: d));
                                }
                              },
                              child: Text(
                                  'End: ${_iso(_query.customEnd ?? _query.anchorDate)}'),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Transaction Type Multi-Select Chips
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _typeFilterChip(TransactionType.income, s.income),
                          _typeFilterChip(TransactionType.expense, s.expense),
                          _typeFilterChip(TransactionType.transferOut, s.transfer),
                          _typeFilterChip(TransactionType.refund, s.refund),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Account, Category, Subcategory, Min/Max Amount
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          SizedBox(
                            width: 180,
                            child: DropdownButtonFormField<String?>(
                              isExpanded: true,
                              initialValue: _query.accountId,
                              decoration: InputDecoration(
                                  labelText: s.account, isDense: true),
                              items: [
                                DropdownMenuItem<String?>(
                                    value: null, child: Text(s.all)),
                                ...data.accounts.map(
                                  (a) => DropdownMenuItem<String?>(
                                    value: a.id,
                                    child: Text(a.name,
                                        overflow: TextOverflow.ellipsis),
                                  ),
                                ),
                              ],
                              onChanged: (v) => setState(() => _query = v == null
                                  ? _query.copyWith(clearAccount: true)
                                  : _query.copyWith(accountId: v)),
                            ),
                          ),
                          SizedBox(
                            width: 180,
                            child: DropdownButtonFormField<String?>(
                              isExpanded: true,
                              initialValue: _query.categoryId,
                              decoration: InputDecoration(
                                  labelText: s.category, isDense: true),
                              items: [
                                DropdownMenuItem<String?>(
                                    value: null, child: Text(s.all)),
                                ...data.categories.map(
                                  (c) => DropdownMenuItem<String?>(
                                    value: c.id,
                                    child: Text(
                                      c.localizedName(settings.languageCode),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (v) => setState(() => _query = v == null
                                  ? _query.copyWith(
                                      clearCategory: true,
                                      clearSubcategory: true)
                                  : _query.copyWith(
                                      categoryId: v, clearSubcategory: true)),
                            ),
                          ),
                          if (filteredSubs.isNotEmpty)
                            SizedBox(
                              width: 180,
                              child: DropdownButtonFormField<String?>(
                                isExpanded: true,
                                initialValue: _query.subcategoryId,
                                decoration: InputDecoration(
                                    labelText: s.subcategory, isDense: true),
                                items: [
                                  DropdownMenuItem<String?>(
                                      value: null, child: Text(s.all)),
                                  ...filteredSubs.map(
                                    (sub) => DropdownMenuItem<String?>(
                                      value: sub.id,
                                      child: Text(
                                        sub.localizedName(settings.languageCode),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: (v) => setState(() => _query =
                                    v == null
                                        ? _query.copyWith(clearSubcategory: true)
                                        : _query.copyWith(subcategoryId: v)),
                              ),
                            ),
                          SizedBox(
                            width: 130,
                            child: TextField(
                              controller: _minAmtCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                labelText: 'Min Amount',
                                isDense: true,
                              ),
                              onChanged: (v) {
                                final minor =
                                    MoneyFormatter.parseToMinorUnits(v);
                                setState(() => _query = minor == null
                                    ? _query.copyWith(clearMinAmount: true)
                                    : _query.copyWith(minAmountMinor: minor));
                              },
                            ),
                          ),
                          SizedBox(
                            width: 130,
                            child: TextField(
                              controller: _maxAmtCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                labelText: 'Max Amount',
                                isDense: true,
                              ),
                              onChanged: (v) {
                                final minor =
                                    MoneyFormatter.parseToMinorUnits(v);
                                setState(() => _query = minor == null
                                    ? _query.copyWith(clearMaxAmount: true)
                                    : _query.copyWith(maxAmountMinor: minor));
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Transaction List
        Expanded(
          child: GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      s.noDataYet,
                      style: TextStyle(color: g.textMuted),
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) => _txRow(context, data, filtered[i]),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _typeFilterChip(TransactionType type, String label) {
    final selected = _query.selectedTypes.contains(type);
    return FilterChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: selected,
      onSelected: (v) {
        final next = Set<TransactionType>.from(_query.selectedTypes);
        if (v) {
          next.add(type);
        } else {
          next.remove(type);
        }
        setState(() => _query = _query.copyWith(selectedTypes: next));
      },
    );
  }

  void _clearAllFilters() {
    _searchCtrl.clear();
    _minAmtCtrl.clear();
    _maxAmtCtrl.clear();
    setState(() => _query = TransactionQueryState.initial());
  }

  List<String> _buildActiveFilterLabels(SpendlyAppData data, bool isBn) {
    final labels = <String>[];
    if (_query.periodPreset != ReportPeriodPreset.all) {
      final p = _query.resolvePeriod(firstDayOfWeek: data.settings.firstDayOfWeek);
      if (p != null) {
        labels.add('${_query.periodPreset.name.toUpperCase()}: ${_iso(p.start)}..${_iso(p.endInclusive)}');
      }
    }
    if (_query.selectedTypes.isNotEmpty) {
      labels.add('Types: ${_query.selectedTypes.map((e) => e.dbValue).join(', ')}');
    }
    if (_query.accountId != null) {
      labels.add('Account: ${data.accountById(_query.accountId!)?.name ?? ''}');
    }
    if (_query.categoryId != null) {
      labels.add(
          'Category: ${data.categoryById(_query.categoryId!)?.localizedName(data.settings.languageCode) ?? ''}');
    }
    if (_query.minAmountMinor != null || _query.maxAmountMinor != null) {
      labels.add('Amount Range');
    }
    if (_query.searchQuery.trim().isNotEmpty) {
      labels.add('Search: "${_query.searchQuery.trim()}"');
    }
    return labels;
  }

  /// Exports the EXACT currently filtered & sorted transaction view (all matching
  /// records, never truncated to a single visible page!) with preview summary.
  Future<void> _exportCurrentViewPdf(
    BuildContext context,
    SpendlyAppData data,
    List<MoneyTransaction> exactFilteredAndSorted,
    List<String> activeFilters,
  ) async {
    final isBn = data.settings.languageCode == 'bn';
    final period =
        _query.resolvePeriod(firstDayOfWeek: data.settings.firstDayOfWeek);
    final periodLabel = period == null
        ? (isBn ? 'সকল সময় (ফিল্টারকৃত)' : 'All Dates (Filtered View)')
        : '${_iso(period.start)} to ${_iso(period.endInclusive)}';
    final sortLabel = _query.sortLabel(isBn: isBn);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Export Current View as PDF'),
        content: Text(
          'Transactions to export: ${exactFilteredAndSorted.length} (all matching records)\n'
          'Date range: $periodLabel\n'
          'Sorted by: $sortLabel\n'
          'Active filters: ${activeFilters.isEmpty ? 'None' : activeFilters.join(', ')}\n'
          'Reporting currency: ${data.settings.reportingCurrency}',
          style: const TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
            label: const Text('Choose Location & Export'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final suggested = PdfReportService.buildSuggestedFileName(
      preset: _query.periodPreset,
      period: period,
      sortedViewQuery: _query,
    );

    final report = await ref.read(pdfReportServiceProvider).generateReport(
          PdfReportRequest(
            title: isBn
                ? 'লেনদেন রিপোর্ট — $sortLabel'
                : 'Transaction Report — $sortLabel',
            periodLabel: periodLabel,
            period: period,
            transactions: exactFilteredAndSorted,
            accounts: data.accounts,
            categories: data.categories,
            exchangeRates: data.exchangeRates,
            settings: data.settings,
            sortSummary: sortLabel,
            activeFilterLabels: activeFilters,
            suggestedFileName: suggested,
            allTransactionsForBalances:
                activeFilters.isEmpty ? data.transactions : null,
          ),
        );

    final savedUri = await FilePicker.saveFile(
      dialogTitle: 'Save Filtered Transaction PDF',
      fileName: report.suggestedFileName,
      bytes: report.bytes,
      mimeType: 'application/pdf',
    );
    if (savedUri == null || !context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Exported ${report.transactionCount} transactions to ${report.suggestedFileName}',
        ),
        action: SnackBarAction(
          label: 'Open',
          onPressed: () => launchUrl(savedUri),
        ),
      ),
    );
  }

  Widget _txRow(BuildContext context, SpendlyAppData data, MoneyTransaction tx) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = data.settings;
    final cat = data.categoryById(tx.categoryId);
    final acc = data.accountById(tx.accountId);
    final isNeg = tx.type == TransactionType.expense ||
        tx.type == TransactionType.transferOut;
    final color = (tx.type == TransactionType.income ||
            tx.type == TransactionType.refund)
        ? g.incomeColor
        : (tx.type.isTransfer ? g.tealAccent : g.expenseColor);

    final dateStr = _iso(tx.occurredAt);

    return DataWell(
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              cat != null
                  ? SpendlyIcons.fromKey(cat.iconKey)
                  : (tx.type.isTransfer
                      ? Icons.swap_horiz_rounded
                      : Icons.receipt_long_rounded),
              size: 18,
              color: color,
            ),
          ),
          const SizedBox(width: 12),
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
                    fontSize: 13.5,
                    color: g.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${MoneyFormatter.localizeDigits(dateStr, settings.numeralScript)} • ${cat?.localizedName(settings.languageCode) ?? s.txTypeLabel(tx.type)} • ${acc?.name ?? ''}',
                  style: TextStyle(fontSize: 11.5, color: g.textMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              MoneyText(
                amountMinor: isNeg ? -tx.amountMinor : tx.amountMinor,
                currencyCode: tx.currency,
                showSign: true,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: color,
                ),
              ),
              if (tx.feeMinor > 0)
                Text(
                  'Fee: ${MoneyFormatter.format(amountMinor: tx.feeMinor, currencyCode: tx.currency, script: settings.numeralScript)}',
                  style: TextStyle(fontSize: 10.5, color: g.textMuted),
                ),
            ],
          ),
          PopupMenuButton<String>(
            icon:
                Icon(Icons.more_vert_rounded, size: 18, color: g.textSecondary),
            onSelected: (action) async {
              if (action == 'edit') {
                await showAddTransactionModal(context, existing: tx);
              } else if (action == 'dup') {
                await ref.read(repositoryProvider).duplicateTransaction(tx);
                await ref.read(spendlyDataProvider.notifier).refresh();
              } else if (action == 'del') {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (dCtx) => AlertDialog(
                    title: Text(s.delete),
                    content: Text(
                      tx.type.isTransfer
                          ? 'Delete this transfer? Both linked outgoing and incoming legs will be removed atomically.'
                          : 'Delete "${tx.description}"?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dCtx, false),
                        child: Text(s.cancel),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dCtx, true),
                        child: Text(s.delete),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await ref.read(repositoryProvider).deleteTransaction(tx.id);
                  await ref.read(spendlyDataProvider.notifier).refresh();
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Text(s.editTransaction)),
              PopupMenuItem(value: 'dup', child: Text(s.duplicate)),
              PopupMenuItem(value: 'del', child: Text(s.delete)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarView(BuildContext context, SpendlyAppData data) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = data.settings;

    final daysInMonth =
        DateTime(_calendarMonth.year, _calendarMonth.month + 1, 0).day;
    final dailyNet = <int, int>{};
    for (final tx in data.transactions) {
      if (tx.occurredAt.year == _calendarMonth.year &&
          tx.occurredAt.month == _calendarMonth.month &&
          !tx.type.isTransfer) {
        final d = tx.occurredAt.day;
        final delta = (tx.type == TransactionType.income ||
                tx.type == TransactionType.refund)
            ? tx.amountMinor
            : -tx.amountMinor;
        dailyNet[d] = (dailyNet[d] ?? 0) + delta;
      }
    }

    final selectedTxs = _selectedCalendarDay == null
        ? <MoneyTransaction>[]
        : data.transactions
            .where((t) =>
                t.occurredAt.year == _calendarMonth.year &&
                t.occurredAt.month == _calendarMonth.month &&
                t.occurredAt.day == _selectedCalendarDay)
            .toList();

    return ListView(
      children: [
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () => setState(() {
                      _calendarMonth = DateTime(
                          _calendarMonth.year, _calendarMonth.month - 1, 1);
                      _selectedCalendarDay = null;
                    }),
                  ),
                  Text(
                    '${s.monthName(_calendarMonth.month)} ${MoneyFormatter.localizeDigits('${_calendarMonth.year}', settings.numeralScript)}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: g.textPrimary,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () => setState(() {
                      _calendarMonth = DateTime(
                          _calendarMonth.year, _calendarMonth.month + 1, 1);
                      _selectedCalendarDay = null;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  childAspectRatio: 1.05,
                ),
                itemCount: daysInMonth,
                itemBuilder: (_, idx) {
                  final day = idx + 1;
                  final net = dailyNet[day] ?? 0;
                  final isSel = _selectedCalendarDay == day;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _selectedCalendarDay = day),
                    child: DataWell(
                      padding: const EdgeInsets.all(4),
                      borderColor: isSel ? g.tealAccent : null,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            MoneyFormatter.localizeDigits(
                                '$day', settings.numeralScript),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: g.textPrimary,
                            ),
                          ),
                          if (net != 0)
                            Text(
                              MoneyFormatter.formatCompact(
                                amountMinor: net,
                                currencyCode: settings.reportingCurrency,
                                grouping: settings.groupingStyle,
                                script: settings.numeralScript,
                              ),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: net > 0 ? g.incomeColor : g.expenseColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        if (_selectedCalendarDay != null) ...[
          const SizedBox(height: 12),
          GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${s.monthName(_calendarMonth.month)} $_selectedCalendarDay — ${selectedTxs.length} items',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: g.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                if (selectedTxs.isEmpty)
                  Text(s.noDataYet, style: TextStyle(color: g.textMuted))
                else
                  for (final tx in selectedTxs) ...[
                    _txRow(context, data, tx),
                    const SizedBox(height: 6),
                  ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRecurringView(BuildContext context, SpendlyAppData data) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = data.settings;
    final rules = data.recurringRules;

    return GlassSurface(
      lowGpuSolidMode: settings.lowGpuSolidMode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${s.recurringRules} (${rules.length})',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: g.textPrimary,
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final count =
                      await ref.read(recurringServiceProvider).processDueRules();
                  await ref.read(spendlyDataProvider.notifier).refresh();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text('Processed $count due transactions.')),
                    );
                  }
                },
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('Run Due Now'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: rules.isEmpty
                ? Center(
                    child:
                        Text(s.noDataYet, style: TextStyle(color: g.textMuted)),
                  )
                : ListView.separated(
                    itemCount: rules.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final r = rules[i];
                      return DataWell(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r.title,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: g.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${r.frequency.dbValue.toUpperCase()} • Next: ${_iso(r.nextRunAt)}',
                                    style: TextStyle(
                                        fontSize: 11.5, color: g.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            MoneyText(
                              amountMinor: r.type == TransactionType.expense
                                  ? -r.amountMinor
                                  : r.amountMinor,
                              currencyCode: r.currency,
                              showSign: true,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: r.type == TransactionType.income
                                    ? g.incomeColor
                                    : g.expenseColor,
                              ),
                            ),
                            Switch(
                              value: r.isActive,
                              onChanged: (v) async {
                                await ref
                                    .read(repositoryProvider)
                                    .updateRecurringRuleStatus(r.id, v);
                                await ref
                                    .read(spendlyDataProvider.notifier)
                                    .refresh();
                              },
                            ),
                            IconButton(
                              icon: Icon(Icons.delete_outline,
                                  size: 18, color: g.expenseColor),
                              onPressed: () async {
                                await ref
                                    .read(repositoryProvider)
                                    .deleteRecurringRule(r.id);
                                await ref
                                    .read(spendlyDataProvider.notifier)
                                    .refresh();
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddRecurringDialog(
    BuildContext context,
    SpendlyAppData data,
  ) async {
    final activeAccs = data.accounts.where((a) => !a.isArchived).toList();
    if (activeAccs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create an account first.')),
      );
      return;
    }
    final titleCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    var type = TransactionType.expense;
    var freq = RecurringFrequency.monthly;
    var accountId = activeAccs.first.id;
    final nextRun = DateTime.now();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Add Recurring Rule'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Title (e.g. House Rent)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Amount'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<TransactionType>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(
                        value: TransactionType.expense, child: Text('Expense')),
                    DropdownMenuItem(
                        value: TransactionType.income, child: Text('Income')),
                  ],
                  onChanged: (v) => setSt(() => type = v!),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<RecurringFrequency>(
                  initialValue: freq,
                  decoration: const InputDecoration(labelText: 'Frequency'),
                  items: RecurringFrequency.values
                      .map((f) => DropdownMenuItem(
                          value: f, child: Text(f.dbValue.toUpperCase())))
                      .toList(),
                  onChanged: (v) => setSt(() => freq = v!),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: accountId,
                  decoration: const InputDecoration(labelText: 'Account'),
                  items: activeAccs
                      .map((a) =>
                          DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) => setSt(() => accountId = v!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final minor = MoneyFormatter.parseToMinorUnits(amtCtrl.text);
                if (titleCtrl.text.trim().isEmpty || minor == null || minor <= 0) {
                  return;
                }
                final acc = activeAccs.firstWhere((a) => a.id == accountId);
                await ref.read(repositoryProvider).createRecurringRule(
                      title: titleCtrl.text.trim(),
                      type: type,
                      amountMinor: minor,
                      currency: acc.currency,
                      accountId: acc.id,
                      frequency: freq,
                      nextRunAt: nextRun,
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

  String _iso(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
