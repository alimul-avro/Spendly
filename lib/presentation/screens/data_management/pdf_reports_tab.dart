import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/money/money_formatter.dart';
import '../../../core/theme/spendly_theme.dart';
import '../../../core/utils/date_period.dart';
import '../../../domain/services/pdf_report_service.dart';
import '../../../domain/services/transaction_query_engine.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/money_text.dart';

/// Data Management -> PDF Reports.
/// Exports branded, Bengali-capable Daily, Weekly, Monthly, Yearly, and Custom
/// Date Range PDF reports with configurable sorting and native Save As / SAF picker.
class PdfReportsTab extends ConsumerStatefulWidget {
  const PdfReportsTab({super.key});

  @override
  ConsumerState<PdfReportsTab> createState() => _PdfReportsTabState();
}

class _PdfReportsTabState extends ConsumerState<PdfReportsTab> {
  ReportPeriodPreset _preset = ReportPeriodPreset.monthly;
  DateTime _anchor = DateTime.now();
  DateTime _customStart = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _customEnd = DateTime.now();
  TransactionSortField _sortField = TransactionSortField.date;
  SortDirection _sortDir = SortDirection.descending;

  bool _exporting = false;
  String? _error;
  ({String fileName, String destination, int count, String periodLabel, Uri? uri})?
      _lastExport;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    if (data == null) return const SizedBox.shrink();
    final settings = data.settings;

    final query = TransactionQueryState(
      sortField: _sortField,
      sortDirection: _sortDir,
      periodPreset: _preset,
      anchorDate: _anchor,
      customStart: _customStart,
      customEnd: _customEnd,
    );

    final period = query.resolvePeriod(firstDayOfWeek: settings.firstDayOfWeek);
    final matching = ref.watch(transactionQueryEngineProvider).execute(
          transactions: data.transactions,
          query: query,
          accounts: data.accounts,
          categories: data.categories,
          languageCode: settings.languageCode,
          firstDayOfWeek: settings.firstDayOfWeek,
        );

    final periodSummary = period != null
        ? ref.watch(financialEngineProvider).computePeriodSummary(
              period: period,
              transactions: data.transactions,
              rates: data.exchangeRates,
              reportingCurrency: settings.reportingCurrency,
            )
        : null;

    final periodLabel = _formatPeriodLabel(period, settings.languageCode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.pdfReports,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: g.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Generate printable multi-page financial statements with full Bengali & English typography support.',
                style: TextStyle(fontSize: 12, color: g.textSecondary),
              ),
              const SizedBox(height: 12),

              // Report Period Selector
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<ReportPeriodPreset>(
                  segments: const [
                    ButtonSegment(
                        value: ReportPeriodPreset.daily, label: Text('Daily')),
                    ButtonSegment(
                        value: ReportPeriodPreset.weekly, label: Text('Weekly')),
                    ButtonSegment(
                        value: ReportPeriodPreset.monthly,
                        label: Text('Monthly')),
                    ButtonSegment(
                        value: ReportPeriodPreset.yearly, label: Text('Yearly')),
                    ButtonSegment(
                        value: ReportPeriodPreset.custom,
                        label: Text('Custom Range')),
                  ],
                  selected: {_preset},
                  onSelectionChanged: (v) => setState(() {
                    _preset = v.first;
                    _error = null;
                  }),
                ),
              ),
              const SizedBox(height: 12),

              // Period Picker Controls
              _buildPeriodControls(context, periodLabel, settings.firstDayOfWeek),
              const SizedBox(height: 12),

              // Sorting Options for Report
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 210,
                    child: DropdownButtonFormField<TransactionSortField>(
                      isExpanded: true,
                      initialValue: _sortField,
                      decoration: const InputDecoration(
                        labelText: 'Sort Transactions By',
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
                            child: Text('Transaction Type')),
                        DropdownMenuItem(
                            value: TransactionSortField.account,
                            child: Text('Account')),
                        DropdownMenuItem(
                            value: TransactionSortField.category,
                            child: Text('Category')),
                        DropdownMenuItem(
                            value: TransactionSortField.description,
                            child: Text('Description')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _sortField = v);
                      },
                    ),
                  ),
                  SegmentedButton<SortDirection>(
                    segments: const [
                      ButtonSegment(
                          value: SortDirection.descending,
                          icon: Icon(Icons.arrow_downward_rounded, size: 15),
                          label: Text('Desc')),
                      ButtonSegment(
                          value: SortDirection.ascending,
                          icon: Icon(Icons.arrow_upward_rounded, size: 15),
                          label: Text('Asc')),
                    ],
                    selected: {_sortDir},
                    onSelectionChanged: (v) =>
                        setState(() => _sortDir = v.first),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Preview Summary DataWell
              DataWell(
                child: Wrap(
                  spacing: 20,
                  runSpacing: 8,
                  children: [
                    _previewStat('Period', periodLabel, g.textPrimary, g),
                    _previewStat(
                      'Matching Transactions',
                      MoneyFormatter.localizeDigits(
                          '${matching.length}', settings.numeralScript),
                      g.tealAccent,
                      g,
                    ),
                    if (periodSummary != null) ...[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.monthlyIncome,
                              style: TextStyle(fontSize: 11, color: g.textMuted)),
                          MoneyText(
                            amountMinor: periodSummary.totalIncomeMinor,
                            currencyCode: settings.reportingCurrency,
                            showSign: true,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: g.incomeColor,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.monthlyExpenses,
                              style: TextStyle(fontSize: 11, color: g.textMuted)),
                          MoneyText(
                            amountMinor: -periodSummary.netExpenseMinor,
                            currencyCode: settings.reportingCurrency,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: g.expenseColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              FilledButton.icon(
                onPressed: _exporting
                    ? null
                    : () => _exportPdf(
                          data: data,
                          query: query,
                          period: period,
                          periodLabel: periodLabel,
                          matching: matching,
                        ),
                icon: _exporting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('Export PDF Report'),
              ),
            ],
          ),
        ),

        if (_error != null) ...[
          const SizedBox(height: 10),
          DataWell(
            borderColor: g.expenseColor.withValues(alpha: 0.55),
            child: Text(_error!,
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: g.expenseColor)),
          ),
        ],

        if (_lastExport != null) ...[
          const SizedBox(height: 10),
          DataWell(
            borderColor: g.incomeColor.withValues(alpha: 0.55),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PDF Report Exported Successfully',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: g.incomeColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'File: ${_lastExport!.fileName}\n'
                  'Destination: ${_lastExport!.destination}\n'
                  'Period: ${_lastExport!.periodLabel}  •  Transactions Included: ${_lastExport!.count}',
                  style: TextStyle(fontSize: 12, color: g.textPrimary, height: 1.4),
                ),
                if (_lastExport!.uri != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await launchUrl(_lastExport!.uri!);
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Open PDF'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPeriodControls(
    BuildContext context,
    String periodLabel,
    int firstDayOfWeek,
  ) {
    final g = context.glass;
    if (_preset == ReportPeriodPreset.custom) {
      return Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _customStart,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _customStart = d);
            },
            icon: const Icon(Icons.date_range_rounded, size: 16),
            label: Text('Start: ${_iso(_customStart)}'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _customEnd,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _customEnd = d);
            },
            icon: const Icon(Icons.date_range_rounded, size: 16),
            label: Text('End: ${_iso(_customEnd)}'),
          ),
        ],
      );
    }

    return DataWell(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => setState(() => _anchor = _stepAnchor(-1)),
          ),
          InkWell(
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _anchor,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _anchor = d);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                periodLabel,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: g.textPrimary,
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => setState(() => _anchor = _stepAnchor(1)),
          ),
        ],
      ),
    );
  }

  DateTime _stepAnchor(int delta) => switch (_preset) {
        ReportPeriodPreset.daily => _anchor.add(Duration(days: delta)),
        ReportPeriodPreset.weekly => _anchor.add(Duration(days: delta * 7)),
        ReportPeriodPreset.monthly =>
          DateTime(_anchor.year, _anchor.month + delta, 1),
        ReportPeriodPreset.yearly => DateTime(_anchor.year + delta, 1, 1),
        _ => _anchor,
      };

  Future<void> _exportPdf({
    required SpendlyAppData data,
    required TransactionQueryState query,
    required DatePeriod? period,
    required String periodLabel,
    required List<dynamic> matching,
  }) async {
    if (_preset == ReportPeriodPreset.custom && _customEnd.isBefore(_customStart)) {
      setState(() => _error = 'End date cannot be earlier than start date.');
      return;
    }

    setState(() {
      _exporting = true;
      _error = null;
    });

    try {
      final isBn = data.settings.languageCode == 'bn';
      final title = switch (_preset) {
        ReportPeriodPreset.daily =>
          isBn ? 'Spendly দৈনিক আর্থিক রিপোর্ট' : 'Spendly Daily Financial Report',
        ReportPeriodPreset.weekly =>
          isBn ? 'Spendly সাপ্তাহিক আর্থিক রিপোর্ট' : 'Spendly Weekly Financial Report',
        ReportPeriodPreset.monthly =>
          isBn ? 'Spendly মাসিক আর্থিক রিপোর্ট' : 'Spendly Monthly Financial Report',
        ReportPeriodPreset.yearly =>
          isBn ? 'Spendly বার্ষিক আর্থিক রিপোর্ট' : 'Spendly Yearly Financial Report',
        _ => isBn ? 'Spendly আর্থিক রিপোর্ট' : 'Spendly Financial Report',
      };

      final suggested = PdfReportService.buildSuggestedFileName(
        preset: _preset,
        period: period,
      );

      final pdfResult = await ref.read(pdfReportServiceProvider).generateReport(
            PdfReportRequest(
              title: title,
              periodLabel: periodLabel,
              period: period,
              transactions: matching.cast(),
              accounts: data.accounts,
              categories: data.categories,
              exchangeRates: data.exchangeRates,
              settings: data.settings,
              sortSummary: query.sortLabel(isBn: isBn),
              suggestedFileName: suggested,
              allTransactionsForBalances: data.transactions,
            ),
          );

      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Save Spendly PDF Report',
        fileName: pdfResult.suggestedFileName,
        bytes: pdfResult.bytes,
        mimeType: 'application/pdf',
      );
      if (savedUri == null) {
        setState(() => _exporting = false);
        return; // User cancelled safely
      }

      setState(() {
        _exporting = false;
        _lastExport = (
          fileName: pdfResult.suggestedFileName,
          destination: savedUri.toString(),
          count: pdfResult.transactionCount,
          periodLabel: periodLabel,
          uri: savedUri,
        );
      });
    } catch (e) {
      setState(() {
        _exporting = false;
        _error = 'PDF export failed: $e';
      });
    }
  }

  Widget _previewStat(
    String label,
    String value,
    Color valColor,
    SpendlyGlassTokens g,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: g.textMuted)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
              color: valColor,
            ),
          ),
        ],
      );

  String _formatPeriodLabel(DatePeriod? p, String lang) {
    if (p == null) return 'All Time';
    if (_preset == ReportPeriodPreset.daily) return _iso(p.start);
    if (_preset == ReportPeriodPreset.monthly) {
      return '${p.start.year}-${p.start.month.toString().padLeft(2, '0')}';
    }
    if (_preset == ReportPeriodPreset.yearly) return '${p.start.year}';
    return '${_iso(p.start)} to ${_iso(p.endInclusive)}';
  }

  String _iso(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
