import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_text_shaper/pdf_text_shaper.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/money/money_formatter.dart';
import '../../core/utils/date_period.dart';
import '../models/models.dart';
import 'financial_engine.dart';
import 'transaction_query_engine.dart';

class PdfReportRequest {
  final String title;
  final String periodLabel;
  final DatePeriod? period;
  final List<MoneyTransaction> transactions;
  final List<Account> accounts;
  final List<Category> categories;
  final List<ExchangeRateRecord> exchangeRates;
  final AppSettingsState settings;
  final String? sortSummary;
  final List<String> activeFilterLabels;
  final String suggestedFileName;
  final List<MoneyTransaction>? allTransactionsForBalances;

  const PdfReportRequest({
    required this.title,
    required this.periodLabel,
    this.period,
    required this.transactions,
    required this.accounts,
    required this.categories,
    required this.exchangeRates,
    required this.settings,
    this.sortSummary,
    this.activeFilterLabels = const [],
    required this.suggestedFileName,
    this.allTransactionsForBalances,
  });
}

class PdfReportResult {
  final Uint8List bytes;
  final String suggestedFileName;
  final int transactionCount;
  final int totalIncomeMinor;
  final int netExpenseMinor;
  final int netSavingsMinor;
  final String reportingCurrency;

  const PdfReportResult({
    required this.bytes,
    required this.suggestedFileName,
    required this.transactionCount,
    required this.totalIncomeMinor,
    required this.netExpenseMinor,
    required this.netSavingsMinor,
    required this.reportingCurrency,
  });
}

/// Advanced Offline PDF Financial Report Generator for Spendly.
///
/// Complex-Script Bengali & Bilingual Rendering Architecture:
/// - Uses native **HarfBuzz** OpenType GSUB/GPOS shaping (`pdf_text_shaper` +
///   `harfbuzz_ffi`) on both Windows 11 and Android 15+.
/// - Loads offline-bundled SIL OFL 1.1 fonts (`HindSiliguri-Regular.ttf`,
///   `HindSiliguri-Bold.ttf`, and `PlusJakartaSans-Variable.ttf` fallback).
/// - Renders true Bengali conjunct consonants (`যুক্তাক্ষর`), contextual `reph`,
///   pre-base & split vowel signs (`ি`, `ে`, `ৈ`, `ো`, `ৌ`), kar/mark positioning,
///   Bengali & English numerals, `৳` Taka currency symbol, and mixed Bengali +
///   English runs with vector glyph outlines + embedded invisible Unicode text
///   layer (`preserveUnicodeText: true`) for 100% portability and text search.
class PdfReportService {
  final FinancialEngine engine;
  final TransactionQueryEngine queryEngine;

  ShapedFont? _hindRegular;
  ShapedFont? _hindBold;
  ShapedFont? _jakartaFallback;
  String? _logoSvg;

  PdfReportService({
    this.engine = const FinancialEngine(),
    this.queryEngine = const TransactionQueryEngine(),
  });

  /// Releases native HarfBuzz font handles when this service is disposed.
  void dispose() {
    _hindRegular?.dispose();
    _hindRegular = null;
    _hindBold?.dispose();
    _hindBold = null;
    _jakartaFallback?.dispose();
    _jakartaFallback = null;
  }

  /// Builds dynamic PDF filenames matching Spendly's naming specification.
  static String buildSuggestedFileName({
    required ReportPeriodPreset preset,
    DatePeriod? period,
    TransactionQueryState? sortedViewQuery,
  }) {
    if (sortedViewQuery != null &&
        sortedViewQuery.periodPreset == ReportPeriodPreset.all) {
      return 'Spendly_Transactions_${sortedViewQuery.sortFileSlug()}.pdf';
    }
    switch (preset) {
      case ReportPeriodPreset.daily:
        final d = period?.start ?? DateTime.now();
        return 'Spendly_Daily_Report_${_iso(d)}.pdf';
      case ReportPeriodPreset.weekly:
        final p = period ?? DatePeriod.forWeek(DateTime.now());
        return 'Spendly_Weekly_Report_${_iso(p.start)}_to_${_iso(p.endInclusive)}.pdf';
      case ReportPeriodPreset.monthly:
        final d = period?.start ?? DateTime.now();
        return 'Spendly_Monthly_Report_${d.year}-${d.month.toString().padLeft(2, '0')}.pdf';
      case ReportPeriodPreset.yearly:
        final d = period?.start ?? DateTime.now();
        return 'Spendly_Yearly_Report_${d.year}.pdf';
      case ReportPeriodPreset.custom:
        final p = period ?? DatePeriod.forDay(DateTime.now());
        return 'Spendly_Custom_Report_${_iso(p.start)}_to_${_iso(p.endInclusive)}.pdf';
      case ReportPeriodPreset.all:
        final slug = sortedViewQuery?.sortFileSlug() ?? 'All';
        return 'Spendly_Transactions_$slug.pdf';
    }
  }

  /// Shapes [text] with HarfBuzz using Spendly's bundled Hind Siliguri font and
  /// returns the shaped run (exposed for automated OpenType regression testing).
  Future<ShapedRun> shapeTextRun(
    String text, {
    bool bold = false,
    String? language,
  }) async {
    await _ensureFontsAndLogoLoaded();
    final font = bold ? _hindBold! : _hindRegular!;
    const shaper = HarfBuzzShaper();
    return shaper.shape(
      _sanitizeForFonts(text, font),
      font: font,
      language: language ?? 'bn',
    );
  }

  /// Generates a complete multi-page branded PDF financial report from [request].
  /// Strictly preserves the exact order and membership of [request.transactions].
  Future<PdfReportResult> generateReport(PdfReportRequest request) async {
    await _ensureFontsAndLogoLoaded();

    final settings = request.settings;
    final s = AppStrings(settings.languageCode);
    final currency = settings.reportingCurrency;
    final accMap = {for (final a in request.accounts) a.id: a.name};
    final catMap = {
      for (final c in request.categories)
        c.id: c.localizedName(settings.languageCode),
    };

    // Exact integer minor-unit calculations via FinancialEngine
    var totalIncome = 0;
    var grossExpense = 0;
    var totalRefunds = 0;
    final expenseByCat = <String, int>{};
    final unconverted = <String>{};

    for (final tx in request.transactions) {
      if (tx.type.isTransfer) {
        if (tx.type == TransactionType.transferOut && tx.feeMinor > 0) {
          final feeConv = engine.convertAmount(
            amountMinor: tx.feeMinor,
            fromCurrency: tx.currency,
            targetCurrency: currency,
            asOf: tx.occurredAt,
            rates: request.exchangeRates,
          );
          if (feeConv.missingRate) {
            unconverted.add(tx.currency.toUpperCase());
          } else {
            grossExpense += feeConv.convertedMinor!;
          }
        }
        continue;
      }

      final conv = engine.convertTransactionToReporting(
        tx: tx,
        reportingCurrency: currency,
        rates: request.exchangeRates,
      );
      if (conv.missingRate) {
        unconverted.add(tx.currency.toUpperCase());
        continue;
      }
      final amt = conv.convertedMinor!;
      final catKey = tx.categoryId ?? 'uncategorized';

      if (tx.type == TransactionType.income) {
        totalIncome += amt;
      } else if (tx.type == TransactionType.expense) {
        grossExpense += amt;
        expenseByCat[catKey] = (expenseByCat[catKey] ?? 0) + amt;
      } else if (tx.type == TransactionType.refund) {
        totalRefunds += amt;
        final cur = expenseByCat[catKey] ?? 0;
        expenseByCat[catKey] = (cur - amt) < 0 ? 0 : (cur - amt);
      }
    }

    final netExpense =
        (grossExpense - totalRefunds) < 0 ? 0 : (grossExpense - totalRefunds);
    final netSavings = totalIncome - netExpense;

    // Opening & closing balance context when a full period report is requested
    int? openingBalanceMinor;
    int? closingBalanceMinor;
    if (request.period != null && request.allTransactionsForBalances != null) {
      final beforeStartTxs = request.allTransactionsForBalances!
          .where((t) => t.occurredAt.isBefore(request.period!.start))
          .toList();
      final upToEndTxs = request.allTransactionsForBalances!
          .where((t) => t.occurredAt.isBefore(request.period!.endExclusive))
          .toList();
      openingBalanceMinor = engine
          .computeWealthSummary(
            accounts: request.accounts,
            transactions: beforeStartTxs,
            rates: request.exchangeRates,
            reportingCurrency: currency,
            asOf: request.period!.start,
          )
          .totalActiveBalanceMinor;
      closingBalanceMinor = engine
          .computeWealthSummary(
            accounts: request.accounts,
            transactions: upToEndTxs,
            rates: request.exchangeRates,
            reportingCurrency: currency,
            asOf: request.period!.endInclusive,
          )
          .totalActiveBalanceMinor;
    }

    String fmtMoney(int minor, String curr, {bool showSign = false}) =>
        MoneyFormatter.format(
          amountMinor: minor,
          currencyCode: curr,
          grouping: settings.groupingStyle,
          script: settings.numeralScript,
          showSign: showSign,
        );

    final generatedAt = DateTime.now();
    final generatedStamp = MoneyFormatter.localizeDigits(
      '${_iso(generatedAt)} ${generatedAt.hour.toString().padLeft(2, '0')}:${generatedAt.minute.toString().padLeft(2, '0')}',
      settings.numeralScript,
    );

    final baseTheme = pw.ThemeData.withFont(
      base: _hindRegular!.pdfFont,
      bold: _hindBold!.pdfFont,
      fontFallback: [
        if (_jakartaFallback != null) _jakartaFallback!.pdfFont,
      ],
    );

    final doc = pw.Document(
      title: request.title,
      author: 'Spendly',
      creator: 'Spendly Offline Personal Finance',
      theme: baseTheme,
    );

    final emerald = PdfColor.fromInt(0xFF047857);
    final teal = PdfColor.fromInt(0xFF0F766E);
    final rose = PdfColor.fromInt(0xFFBE123C);
    final slateDark = PdfColor.fromInt(0xFF0F172A);
    final slateMuted = PdfColor.fromInt(0xFF475569);
    final borderCol = PdfColor.fromInt(0xFFCBD5E1);
    final lightFill = PdfColor.fromInt(0xFFF1F5F9);

    final sortedCats = expenseByCat.entries
        .where((e) => e.value > 0)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 36),
        header: (ctx) => pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 12),
          padding: const pw.EdgeInsets.only(bottom: 8),
          decoration: pw.BoxDecoration(
            border:
                pw.Border(bottom: pw.BorderSide(color: borderCol, width: 0.8)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Expanded(
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    if (_logoSvg != null)
                      pw.SvgImage(svg: _logoSvg!, width: 26, height: 26),
                    if (_logoSvg != null) pw.SizedBox(width: 8),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          _shapedText(
                            request.title,
                            fontSize: 13.5,
                            bold: true,
                            color: slateDark,
                          ),
                          pw.SizedBox(height: 1),
                          _shapedText(
                            '${request.periodLabel}  |  ${s.reportingCurrency}: $currency',
                            fontSize: 8.5,
                            color: slateMuted,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 10),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  _shapedText(
                    'Spendly',
                    fontSize: 11,
                    bold: true,
                    color: teal,
                  ),
                  _shapedText(
                    generatedStamp,
                    fontSize: 8,
                    color: slateMuted,
                  ),
                ],
              ),
            ],
          ),
        ),
        footer: (ctx) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 10),
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: borderCol, width: 0.6)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _shapedText(
                'Spendly — Offline Personal Finance Report ($currency)',
                fontSize: 8,
                color: slateMuted,
              ),
              _shapedText(
                MoneyFormatter.localizeDigits(
                  s.isBn
                      ? 'পৃষ্ঠা ${ctx.pageNumber} / ${ctx.pagesCount}'
                      : 'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                  settings.numeralScript,
                ),
                fontSize: 8,
                bold: true,
                color: slateDark,
              ),
            ],
          ),
        ),
        build: (ctx) => [
          // Active Sort & Filter Banner
          if (request.sortSummary != null ||
              request.activeFilterLabels.isNotEmpty) ...[
            pw.Container(
              width: double.infinity,
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: pw.BoxDecoration(
                color: lightFill,
                borderRadius: pw.BorderRadius.circular(5),
                border: pw.Border.all(color: borderCol, width: 0.6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (request.sortSummary != null)
                    _shapedText(
                      '${s.isBn ? 'সাজানো' : 'Sorted by'}: ${request.sortSummary!}',
                      fontSize: 8.5,
                      bold: true,
                      color: slateDark,
                    ),
                  if (request.activeFilterLabels.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    _shapedText(
                      '${s.isBn ? 'ফিল্টার' : 'Filters'}: ${request.activeFilterLabels.join('  •  ')}',
                      fontSize: 8,
                      color: slateMuted,
                    ),
                  ],
                ],
              ),
            ),
            pw.SizedBox(height: 10),
          ],

          // Financial Summary Box
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: lightFill,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: borderCol, width: 0.8),
            ),
            child: pw.Column(
              children: [
                pw.Row(
                  children: [
                    _summaryCell(
                      s.monthlyIncome,
                      fmtMoney(totalIncome, currency, showSign: true),
                      emerald,
                      slateMuted,
                    ),
                    _summaryCell(
                      s.monthlyExpenses,
                      fmtMoney(-netExpense, currency),
                      rose,
                      slateMuted,
                    ),
                    _summaryCell(
                      s.netSavings,
                      fmtMoney(netSavings, currency, showSign: true),
                      teal,
                      slateMuted,
                    ),
                    _summaryCell(
                      s.navTransactions,
                      MoneyFormatter.localizeDigits(
                        '${request.transactions.length}',
                        settings.numeralScript,
                      ),
                      slateDark,
                      slateMuted,
                    ),
                  ],
                ),
                if (openingBalanceMinor != null &&
                    closingBalanceMinor != null) ...[
                  pw.SizedBox(height: 8),
                  pw.Divider(color: borderCol, height: 1),
                  pw.SizedBox(height: 6),
                  pw.Row(
                    children: [
                      _summaryCell(
                        s.openingBalance,
                        fmtMoney(openingBalanceMinor, currency),
                        slateDark,
                        slateMuted,
                      ),
                      _summaryCell(
                        s.isBn ? 'সমাপনী ব্যালেন্স' : 'Closing Balance',
                        fmtMoney(closingBalanceMinor, currency),
                        teal,
                        slateMuted,
                      ),
                      if (totalRefunds > 0)
                        _summaryCell(
                          s.refund,
                          fmtMoney(totalRefunds, currency),
                          emerald,
                          slateMuted,
                        ),
                    ],
                  ),
                ],
                if (unconverted.isNotEmpty) ...[
                  pw.SizedBox(height: 6),
                  _shapedText(
                    'Note: Missing FX rates for ${unconverted.join(', ')} -> $currency; excluded from $currency totals.',
                    fontSize: 7.5,
                    color: rose,
                  ),
                ],
              ],
            ),
          ),

          // Category Breakdown Section
          if (sortedCats.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            _shapedText(
              s.spendingByCategory,
              fontSize: 10.5,
              bold: true,
              color: slateDark,
            ),
            pw.SizedBox(height: 5),
            pw.Table(
              border: pw.TableBorder.all(color: borderCol, width: 0.5),
              columnWidths: const {
                0: pw.FlexColumnWidth(3),
                1: pw.FlexColumnWidth(1.5),
              },
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: pw.BoxDecoration(color: lightFill),
                  children: [
                    _cell(s.category, bold: true, color: slateDark),
                    _cell(
                      s.amount,
                      bold: true,
                      color: slateDark,
                      align: ShapedTextAlign.end,
                    ),
                  ],
                ),
                for (final entry in sortedCats.take(12))
                  pw.TableRow(
                    children: [
                      _cell(catMap[entry.key] ?? 'Uncategorized',
                          color: slateDark),
                      _cell(
                        fmtMoney(entry.value, currency),
                        color: rose,
                        align: ShapedTextAlign.end,
                      ),
                    ],
                  ),
              ],
            ),
          ],

          pw.SizedBox(height: 14),
          _shapedText(
            '${s.navTransactions} (${MoneyFormatter.localizeDigits('${request.transactions.length}', settings.numeralScript)})',
            fontSize: 10.5,
            bold: true,
            color: slateDark,
          ),
          pw.SizedBox(height: 6),

          if (request.transactions.isEmpty)
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: borderCol, width: 0.6),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: _shapedText(
                s.noDataYet,
                fontSize: 9,
                color: slateMuted,
              ),
            )
          else
            // Multi-page Transaction Table with automatic repeated teal header row
            pw.Table(
              border: pw.TableBorder.all(color: borderCol, width: 0.4),
              columnWidths: const {
                0: pw.FlexColumnWidth(1.35),
                1: pw.FlexColumnWidth(2.6),
                2: pw.FlexColumnWidth(1.6),
                3: pw.FlexColumnWidth(1.4),
                4: pw.FlexColumnWidth(1.05),
                5: pw.FlexColumnWidth(1.65),
              },
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: pw.BoxDecoration(color: teal),
                  children: [
                    _headerCell(s.date),
                    _headerCell(s.description),
                    _headerCell(s.category),
                    _headerCell(s.account),
                    _headerCell(s.isBn ? 'ধরন' : 'Type'),
                    _headerCell(s.amount, align: ShapedTextAlign.end),
                  ],
                ),
                for (var idx = 0; idx < request.transactions.length; idx++)
                  _buildTransactionRow(
                    tx: request.transactions[idx],
                    isOdd: idx.isOdd,
                    lightFill: lightFill,
                    slateDark: slateDark,
                    s: s,
                    settings: settings,
                    catMap: catMap,
                    accMap: accMap,
                    fmtMoney: fmtMoney,
                  ),
              ],
            ),
        ],
      ),
    );

    final bytes = await doc.save();
    return PdfReportResult(
      bytes: bytes,
      suggestedFileName: request.suggestedFileName,
      transactionCount: request.transactions.length,
      totalIncomeMinor: totalIncome,
      netExpenseMinor: netExpense,
      netSavingsMinor: netSavings,
      reportingCurrency: currency,
    );
  }

  pw.TableRow _buildTransactionRow({
    required MoneyTransaction tx,
    required bool isOdd,
    required PdfColor lightFill,
    required PdfColor slateDark,
    required AppStrings s,
    required AppSettingsState settings,
    required Map<String, String> catMap,
    required Map<String, String> accMap,
    required String Function(int minor, String curr, {bool showSign}) fmtMoney,
  }) {
    final isNeg = tx.type == TransactionType.expense ||
        tx.type == TransactionType.transferOut;
    final descText = tx.notes.isNotEmpty
        ? '${tx.description}\n(${tx.notes})'
        : (tx.description.isEmpty ? s.txTypeLabel(tx.type) : tx.description);

    return pw.TableRow(
      decoration: isOdd ? pw.BoxDecoration(color: lightFill) : null,
      verticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: [
        _cell(
          MoneyFormatter.localizeDigits(
            _iso(tx.occurredAt),
            settings.numeralScript,
          ),
          color: slateDark,
          fontSize: 8,
        ),
        _cell(descText, color: slateDark, fontSize: 8),
        _cell(
          tx.categoryId != null
              ? (catMap[tx.categoryId!] ?? '-')
              : (tx.type.isTransfer ? s.transfer : '-'),
          color: slateDark,
          fontSize: 8,
        ),
        _cell(accMap[tx.accountId] ?? '-', color: slateDark, fontSize: 8),
        _cell(s.txTypeLabel(tx.type), color: slateDark, fontSize: 8),
        _cell(
          fmtMoney(
            isNeg ? -tx.amountMinor : tx.amountMinor,
            tx.currency,
            showSign: true,
          ),
          color: slateDark,
          fontSize: 8,
          align: ShapedTextAlign.end,
        ),
      ],
    );
  }

  pw.Widget _summaryCell(
    String label,
    String value,
    PdfColor valueColor,
    PdfColor labelColor,
  ) =>
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            _shapedText(
              label,
              fontSize: 8,
              color: labelColor,
              align: ShapedTextAlign.center,
            ),
            pw.SizedBox(height: 2),
            _shapedText(
              value,
              fontSize: 10.5,
              bold: true,
              color: valueColor,
              align: ShapedTextAlign.center,
            ),
          ],
        ),
      );

  pw.Widget _headerCell(
    String text, {
    ShapedTextAlign align = ShapedTextAlign.start,
  }) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        child: _shapedText(
          text,
          fontSize: 8.5,
          bold: true,
          color: PdfColors.white,
          align: align,
        ),
      );

  pw.Widget _cell(
    String text, {
    bool bold = false,
    double fontSize = 8.5,
    required PdfColor color,
    ShapedTextAlign align = ShapedTextAlign.start,
  }) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: _shapedText(
          text,
          fontSize: fontSize,
          bold: bold,
          color: color,
          align: align,
        ),
      );

  /// Renders [text] via HarfBuzz OpenType GSUB/GPOS shaping (`ShapedText`)
  /// using bundled `HindSiliguri` + `PlusJakartaSans` fallback and embedded
  /// invisible Unicode layer for full searchability and zero dependency on host fonts.
  pw.Widget _shapedText(
    String text, {
    double fontSize = 9,
    bool bold = false,
    PdfColor color = PdfColors.black,
    ShapedTextAlign align = ShapedTextAlign.start,
    double lineHeight = 1.18,
  }) {
    final primary = bold ? _hindBold! : _hindRegular!;
    final fallbacks = <ShapedFont>[
      ?_jakartaFallback,
      if (bold) _hindRegular!,
    ];
    final safe = _sanitizeForFonts(text, primary);
    return ShapedText(
      safe,
      language: _containsBengali(safe) ? 'bn' : 'en',
      style: ShapedTextStyle(
        font: primary,
        fallbackFonts: fallbacks,
        fontSize: fontSize,
        color: color,
        align: align,
        lineHeight: lineHeight,
        preserveUnicodeText: true,
      ),
    );
  }

  /// Ensures user-typed text containing rare/unsupported symbols (e.g. emojis)
  /// never causes HarfBuzz font lookup to throw during PDF generation.
  String _sanitizeForFonts(String input, ShapedFont primary) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      if (rune == 0x0A ||
          rune == 0x0D ||
          rune == 0x09 ||
          rune == 0x20 ||
          rune == 0x00A0 ||
          rune == 0x200C || // ZWNJ (critical for Bengali shaping!)
          rune == 0x200D) {
        // ZWJ (critical for Bengali conjunct shaping!)
        buffer.writeCharCode(rune);
        continue;
      }
      if (primary.supportsRune(rune) ||
          (_hindRegular != null && _hindRegular!.supportsRune(rune)) ||
          (_jakartaFallback != null && _jakartaFallback!.supportsRune(rune))) {
        buffer.writeCharCode(rune);
      } else {
        buffer.write('?');
      }
    }
    return buffer.toString();
  }

  static bool _containsBengali(String s) =>
      s.runes.any((r) => r >= 0x0980 && r <= 0x09FF);

  Future<void> _ensureFontsAndLogoLoaded() async {
    if (_hindRegular != null && _hindBold != null) return;
    final regBytes = await _loadBytes('assets/fonts/HindSiliguri-Regular.ttf');
    final boldBytes = await _loadBytes('assets/fonts/HindSiliguri-Bold.ttf');
    _hindRegular =
        ShapedFont.fromBytes(regBytes, name: 'HindSiliguri-Regular');
    _hindBold = ShapedFont.fromBytes(boldBytes, name: 'HindSiliguri-Bold');

    try {
      final jakartaBytes =
          await _loadBytes('assets/fonts/PlusJakartaSans-Variable.ttf');
      _jakartaFallback =
          ShapedFont.fromBytes(jakartaBytes, name: 'PlusJakartaSans');
    } catch (_) {
      _jakartaFallback = null;
    }

    try {
      _logoSvg = await _loadString('assets/logos/spendly_logo_light_primary.svg');
    } catch (_) {
      _logoSvg = null;
    }
  }

  Future<Uint8List> _loadBytes(String assetPath) async {
    try {
      final data = await rootBundle.load(assetPath);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (_) {
      return File(assetPath).readAsBytes();
    }
  }

  Future<String> _loadString(String assetPath) async {
    try {
      return await rootBundle.loadString(assetPath);
    } catch (_) {
      return File(assetPath).readAsString();
    }
  }

  static String _iso(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
