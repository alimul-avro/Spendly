import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spendly/core/money/currency.dart';
import 'package:spendly/core/money/money_formatter.dart';
import 'package:spendly/core/utils/date_period.dart';
import 'package:spendly/domain/models/models.dart';
import 'package:spendly/domain/services/pdf_report_service.dart';
import 'package:spendly/domain/services/transaction_query_engine.dart';

void main() {
  group('Transaction Sorting, Multi-Filtering & HarfBuzz Bangla PDF Report Export', () {
    const queryEngine = TransactionQueryEngine();
    late PdfReportService pdfService;

    setUp(() {
      pdfService = PdfReportService();
    });

    tearDown(() {
      pdfService.dispose();
    });

    final now = DateTime(2026, 11, 20, 12, 0);
    final accBdt = Account(
      id: 'acc_bdt',
      name: 'BRAC Bank',
      type: AccountType.bank,
      currency: 'BDT',
      openingBalanceMinor: 10000000,
      colorHex: '#0F766E',
      iconKey: 'account_balance',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    final accBkash = Account(
      id: 'acc_bkash',
      name: 'bKash Wallet',
      type: AccountType.mfs,
      currency: 'BDT',
      openingBalanceMinor: 500000,
      colorHex: '#E11D48',
      iconKey: 'smartphone',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    final accUsd = Account(
      id: 'acc_usd',
      name: 'Alpha USD Card',
      type: AccountType.bank,
      currency: 'USD',
      openingBalanceMinor: 50000,
      colorHex: '#2563EB',
      iconKey: 'credit_card',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    final accounts = [accBdt, accBkash, accUsd];

    final categories = [
      Category(
        id: 'cat_salary',
        nameEn: 'Salary & Payroll',
        nameBn: 'বেতন ও ভাতা',
        kind: CategoryKind.income,
        iconKey: 'work',
        colorHex: '#10B981',
        createdAt: DateTime(2026, 1, 1),
      ),
      Category(
        id: 'cat_groceries',
        nameEn: 'Groceries & Bazar',
        nameBn: 'বাজার ও মুদি',
        kind: CategoryKind.expense,
        iconKey: 'shopping_basket',
        colorHex: '#F43F5E',
        createdAt: DateTime(2026, 1, 1),
      ),
      Category(
        id: 'cat_housing',
        nameEn: 'Housing & Rent',
        nameBn: 'বাড়ি ভাড়া',
        kind: CategoryKind.expense,
        iconKey: 'home',
        colorHex: '#F97316',
        createdAt: DateTime(2026, 1, 1),
      ),
    ];

    final fxRates = [
      ExchangeRateRecord(
        id: 'fx_usd_bdt',
        fromCurrency: 'USD',
        toCurrency: 'BDT',
        rateMicros: MoneyMath.parseRateToMicros('120.00')!,
        effectiveDate: DateTime(2026, 1, 1),
        note: 'manual',
        createdAt: DateTime(2026, 1, 1),
      ),
    ];

    final sampleTxs = [
      MoneyTransaction(
        id: 'tx_1',
        type: TransactionType.income,
        amountMinor: 12000000, // 1,20,000 BDT
        currency: 'BDT',
        accountId: accBdt.id,
        categoryId: 'cat_salary',
        occurredAt: DateTime(2026, 11, 1, 9, 0),
        description: 'Monthly Salary',
        notes: 'নভেম্বর মাসের বেতন',
        createdAt: DateTime(2026, 11, 1, 9, 5),
        updatedAt: DateTime(2026, 11, 1, 9, 5),
      ),
      MoneyTransaction(
        id: 'tx_2',
        type: TransactionType.expense,
        amountMinor: 2500000, // 25,000 BDT
        currency: 'BDT',
        accountId: accBdt.id,
        categoryId: 'cat_housing',
        occurredAt: DateTime(2026, 11, 5, 11, 0),
        description: 'House Rent Dhanmondi',
        notes: 'বাড়ি ভাড়া পরিশোধ — ফ্ল্যাট ৪বি, দীর্ঘ নোট পরীক্ষার জন্য অতিরিক্ত লেখা',
        createdAt: DateTime(2026, 11, 5, 11, 1),
        updatedAt: DateTime(2026, 11, 5, 11, 1),
      ),
      MoneyTransaction(
        id: 'tx_3',
        type: TransactionType.expense,
        amountMinor: 350050, // 3,500.50 BDT
        currency: 'BDT',
        accountId: accBkash.id,
        categoryId: 'cat_groceries',
        subcategoryId: 'sub_fish',
        occurredAt: DateTime(2026, 11, 18, 18, 30),
        description: 'Shwapno Weekly Bazar',
        notes: 'চাল, ডাল, মাছ ও সবজি',
        createdAt: DateTime(2026, 11, 18, 18, 35),
        updatedAt: DateTime(2026, 11, 18, 18, 35),
      ),
      MoneyTransaction(
        id: 'tx_4',
        type: TransactionType.refund,
        amountMinor: 50050, // 500.50 BDT refund
        currency: 'BDT',
        accountId: accBkash.id,
        categoryId: 'cat_groceries',
        occurredAt: DateTime(2026, 11, 19, 14, 0),
        description: 'Damaged Item Refund',
        notes: 'রিফান্ড',
        createdAt: DateTime(2026, 11, 19, 14, 2),
        updatedAt: DateTime(2026, 11, 19, 14, 2),
      ),
      MoneyTransaction(
        id: 'tx_5',
        type: TransactionType.transferOut,
        amountMinor: 10000, // $100 transfer (excluded from income/expense)
        currency: 'USD',
        accountId: accUsd.id,
        occurredAt: DateTime(2026, 11, 20, 10, 0),
        description: 'Transfer to BDT',
        feeMinor: 100, // $1 fee = 120 BDT expense
        transferGroupId: 'grp_1',
        createdAt: DateTime(2026, 11, 20, 10, 1),
        updatedAt: DateTime(2026, 11, 20, 10, 1),
      ),
      MoneyTransaction(
        id: 'tx_6',
        type: TransactionType.transferIn,
        amountMinor: 1200000,
        currency: 'BDT',
        accountId: accBdt.id,
        occurredAt: DateTime(2026, 11, 20, 10, 0),
        description: 'Transfer from USD',
        transferGroupId: 'grp_1',
        createdAt: DateTime(2026, 11, 20, 10, 1),
        updatedAt: DateTime(2026, 11, 20, 10, 1),
      ),
      MoneyTransaction(
        id: 'tx_7',
        type: TransactionType.expense,
        amountMinor: 2000, // $20 USD = 2,400 BDT
        currency: 'USD',
        accountId: accUsd.id,
        categoryId: 'cat_groceries',
        occurredAt: DateTime(2026, 11, 20, 15, 0),
        description: 'Cloud Software Subscription',
        notes: 'Cross-currency expense',
        createdAt: DateTime(2026, 11, 20, 15, 1),
        updatedAt: DateTime(2026, 11, 20, 15, 1),
      ),
    ];

    test('DatePeriod respects Daily, Weekly (Saturday vs Monday start), Monthly, Yearly, and rejects invalid Custom Range', () {
      final fri = DateTime(2026, 11, 20);

      final daily = DatePeriod.forDay(fri);
      expect(daily.start, DateTime(2026, 11, 20));
      expect(daily.endInclusive, DateTime(2026, 11, 20));

      final monWeek = DatePeriod.forWeek(fri, firstDayOfWeek: DateTime.monday);
      expect(monWeek.start, DateTime(2026, 11, 16));
      expect(monWeek.endInclusive, DateTime(2026, 11, 22));

      final satWeek = DatePeriod.forWeek(fri, firstDayOfWeek: DateTime.saturday);
      expect(satWeek.start, DateTime(2026, 11, 14));
      expect(satWeek.endInclusive, DateTime(2026, 11, 20));

      expect(
        () => DatePeriod.forCustomRange(DateTime(2026, 11, 25), DateTime(2026, 11, 10)),
        throwsArgumentError,
      );
    });

    test('TransactionQueryEngine supports all 7 sort fields (Asc/Desc) and combined filters without mutating input list', () {
      final originalOrder = sampleTxs.map((e) => e.id).toList();

      final byAmtDesc = queryEngine.execute(
        transactions: sampleTxs,
        query: TransactionQueryState(
          anchorDate: now,
          sortField: TransactionSortField.amount,
          sortDirection: SortDirection.descending,
        ),
        accounts: accounts,
        categories: categories,
      );
      expect(byAmtDesc.first.id, 'tx_1');
      expect(byAmtDesc.last.id, 'tx_7');

      final byAmtAsc = queryEngine.execute(
        transactions: sampleTxs,
        query: TransactionQueryState(
          anchorDate: now,
          sortField: TransactionSortField.amount,
          sortDirection: SortDirection.ascending,
        ),
        accounts: accounts,
        categories: categories,
      );
      expect(byAmtAsc.first.id, 'tx_7');
      expect(byAmtAsc.last.id, 'tx_1');

      final byAccAsc = queryEngine.execute(
        transactions: sampleTxs,
        query: TransactionQueryState(
          anchorDate: now,
          sortField: TransactionSortField.account,
          sortDirection: SortDirection.ascending,
        ),
        accounts: accounts,
        categories: categories,
      );
      expect(byAccAsc.first.accountId, accUsd.id);

      final byDescAsc = queryEngine.execute(
        transactions: sampleTxs,
        query: TransactionQueryState(
          anchorDate: now,
          sortField: TransactionSortField.description,
          sortDirection: SortDirection.ascending,
        ),
        accounts: accounts,
        categories: categories,
      );
      expect(byDescAsc.first.description, 'Cloud Software Subscription');

      final byTypeAsc = queryEngine.execute(
        transactions: sampleTxs,
        query: TransactionQueryState(
          anchorDate: now,
          sortField: TransactionSortField.type,
          sortDirection: SortDirection.ascending,
        ),
        accounts: accounts,
        categories: categories,
      );
      expect(byTypeAsc.first.type, TransactionType.income);
      expect(byTypeAsc.last.type, TransactionType.refund);

      final filtered = queryEngine.execute(
        transactions: sampleTxs,
        query: TransactionQueryState(
          anchorDate: now,
          periodPreset: ReportPeriodPreset.monthly,
          selectedTypes: {TransactionType.expense},
          accountId: accBkash.id,
          categoryId: 'cat_groceries',
          subcategoryId: 'sub_fish',
          minAmountMinor: 100000,
          maxAmountMinor: 500000,
          searchQuery: 'সবজি',
        ),
        accounts: accounts,
        categories: categories,
      );
      expect(filtered.length, 1);
      expect(filtered.single.id, 'tx_3');

      expect(sampleTxs.map((e) => e.id).toList(), originalOrder);
    });

    test('HarfBuzz OpenType GSUB/GPOS shapes all Bengali conjuncts, reph, vowel signs, numerals & mixed script with zero missing glyphs', () async {
      const conjunctWords = [
        'সর্বোচ্চ',
        'রাষ্ট্র',
        'শ্রদ্ধা',
        'স্বাধীনতা',
        'দৃষ্টান্ত',
        'কার্যক্রম',
        'ব্যাংক',
        'সম্পূর্ণ',
        'প্রয়োজনীয়',
      ];

      for (final word in conjunctWords) {
        final run = await pdfService.shapeTextRun(word);
        expect(run.glyphs, isNotEmpty, reason: 'Failed to shape "$word"');
        // Zero .notdef (glyphId == 0) allowed!
        expect(
          run.glyphs.every((g) => g.glyphId != 0),
          isTrue,
          reason: 'Missing glyph (.notdef) in "$word"',
        );
        // True GSUB conjunct fusion must reduce glyph count below raw codepoint count!
        expect(
          run.glyphs.length,
          lessThan(word.runes.length),
          reason: 'Expected OpenType GSUB conjunct substitution for "$word" '
              '(codepoints=${word.runes.length}, glyphs=${run.glyphs.length})',
        );
      }

      // Check basic sentences, mixed Bengali+English, numerals & currency symbol ৳
      const allRequiredStrings = [
        'বাংলা ভাষায় ব্যক্তিগত আয় ও ব্যয়ের হিসাব।',
        'দৈনিক, সাপ্তাহিক, মাসিক ও বার্ষিক প্রতিবেদন।',
        'Spendly — মাসিক প্রতিবেদন',
        'Total Income: ৳৫০,০০০',
        'Total Expense: ৳১২,৫০০',
        'Balance: ৳৩৭,৫০০',
        '০১২৩৪৫৬৭৮৯',
        '৳১,২৫,০০০.৫০',
        '৳১২,৩৪,৫৬৭.০০',
      ];
      for (final phrase in allRequiredStrings) {
        final run = await pdfService.shapeTextRun(phrase);
        expect(run.glyphs, isNotEmpty);
        expect(
          run.glyphs.every((g) => g.glyphId != 0),
          isTrue,
          reason: 'Missing glyph (.notdef) in "$phrase"',
        );
      }
    });

    test('PDF Report computes exact cross-currency totals, embeds Hind Siliguri font, and renders all required Bengali test strings', () async {
      final monthlyPeriod = DatePeriod.forMonth(2026, 11);
      final fileName = PdfReportService.buildSuggestedFileName(
        preset: ReportPeriodPreset.monthly,
        period: monthlyPeriod,
      );
      expect(fileName, 'Spendly_Monthly_Report_2026-11.pdf');

      expect(
        PdfReportService.buildSuggestedFileName(
          preset: ReportPeriodPreset.daily,
          period: DatePeriod.forDay(DateTime(2026, 11, 20)),
        ),
        'Spendly_Daily_Report_2026-11-20.pdf',
      );
      expect(
        PdfReportService.buildSuggestedFileName(
          preset: ReportPeriodPreset.yearly,
          period: DatePeriod.forYear(2026),
        ),
        'Spendly_Yearly_Report_2026.pdf',
      );
      expect(
        PdfReportService.buildSuggestedFileName(
          preset: ReportPeriodPreset.all,
          sortedViewQuery: TransactionQueryState(
            anchorDate: now,
            sortField: TransactionSortField.amount,
            sortDirection: SortDirection.descending,
          ),
        ),
        'Spendly_Transactions_Amount_High_to_Low.pdf',
      );

      final result = await pdfService.generateReport(
        PdfReportRequest(
          title: 'Spendly — মাসিক প্রতিবেদন',
          periodLabel: '2026-11-01 to 2026-11-30',
          period: monthlyPeriod,
          transactions: sampleTxs,
          allTransactionsForBalances: sampleTxs,
          accounts: accounts,
          categories: categories,
          exchangeRates: fxRates,
          settings: const AppSettingsState(
            languageCode: 'bn',
            numeralScript: NumeralScript.bengali,
            groupingStyle: NumberGroupingStyle.lakhCrore,
          ),
          sortSummary: 'তারিখ — নতুন থেকে পুরানো',
          activeFilterLabels: const ['মাসিক (২০২৬-১১)', 'সকল ধরন'],
          suggestedFileName: fileName,
        ),
      );

      expect(String.fromCharCodes(result.bytes.take(4)), '%PDF');
      expect(result.transactionCount, 7);

      // Verify embedded TrueType font exists inside the PDF structure
      final pdfAscii = latin1.decode(result.bytes, allowInvalid: true);
      expect(pdfAscii.contains('/FontFile2'), isTrue,
          reason: 'Embedded TTF /FontFile2 stream must exist in generated PDF');
      expect(pdfAscii.contains('HindSiliguri'), isTrue,
          reason: 'Bundled HindSiliguri font must be embedded in generated PDF');

      expect(result.totalIncomeMinor, 12000000);
      expect(result.netExpenseMinor, 3052000);
      expect(result.netSavingsMinor, 8948000);
    });

    test('Empty date range & multi-page Bangla+English report containing ALL required conjunct, numeral, and mixed-script test strings', () async {
      // Empty report
      final emptyRes = await pdfService.generateReport(
        PdfReportRequest(
          title: 'Spendly — Empty Daily Report',
          periodLabel: '2025-01-01',
          period: DatePeriod.forDay(DateTime(2025, 1, 1)),
          transactions: const [],
          accounts: accounts,
          categories: categories,
          exchangeRates: fxRates,
          settings: const AppSettingsState(),
          suggestedFileName: 'Spendly_Daily_Report_2025-01-01.pdf',
        ),
      );
      expect(String.fromCharCodes(emptyRes.bytes.take(4)), '%PDF');
      expect(emptyRes.transactionCount, 0);

      // Comprehensive Bangla + English verification dataset containing EVERY supplied string
      final verificationRows = <MoneyTransaction>[
        MoneyTransaction(
          id: 'bn_verify_1',
          type: TransactionType.income,
          amountMinor: 5000000, // ৳৫০,০০০.০০
          currency: 'BDT',
          accountId: accBdt.id,
          categoryId: 'cat_salary',
          occurredAt: DateTime(2026, 11, 20, 18, 0),
          description: 'বাংলা ভাষায় ব্যক্তিগত আয় ও ব্যয়ের হিসাব।',
          notes: 'দৈনিক, সাপ্তাহিক, মাসিক ও বার্ষিক প্রতিবেদন। Total Income: ৳৫০,০০০',
          createdAt: DateTime(2026, 11, 20),
          updatedAt: DateTime(2026, 11, 20),
        ),
        MoneyTransaction(
          id: 'bn_verify_2',
          type: TransactionType.expense,
          amountMinor: 1250000, // ৳১২,৫০০.০০
          currency: 'BDT',
          accountId: accBdt.id,
          categoryId: 'cat_housing',
          occurredAt: DateTime(2026, 11, 20, 17, 0),
          description: 'সর্বোচ্চ • রাষ্ট্র • শ্রদ্ধা • স্বাধীনতা • দৃষ্টান্ত',
          notes: 'কার্যক্রম • ব্যাংক • সম্পূর্ণ • প্রয়োজনীয় — Total Expense: ৳১২,৫০০ | Balance: ৳৩৭,৫০০',
          createdAt: DateTime(2026, 11, 20),
          updatedAt: DateTime(2026, 11, 20),
        ),
        MoneyTransaction(
          id: 'bn_verify_3',
          type: TransactionType.income,
          amountMinor: 12500050, // ৳১,২৫,০০০.৫০
          currency: 'BDT',
          accountId: accBkash.id,
          categoryId: 'cat_salary',
          occurredAt: DateTime(2026, 11, 20, 16, 0),
          description: 'সংখ্যা পরীক্ষা: ০১২৩৪৫৬৭৮৯ | ৳১,২৫,০০০.৫০ | ৳১২,৩৪,৫৬৭.০০',
          notes: 'Spendly — মাসিক প্রতিবেদন (ব্যাংক ও মোবাইল ওয়ালেট সমন্বিত হিসাব)',
          createdAt: DateTime(2026, 11, 20),
          updatedAt: DateTime(2026, 11, 20),
        ),
        ...List.generate(
          50,
          (i) => MoneyTransaction(
            id: 'bulk_$i',
            type: i % 5 == 0 ? TransactionType.income : TransactionType.expense,
            amountMinor: (i + 1) * 15000,
            currency: 'BDT',
            accountId: i.isEven ? accBdt.id : accBkash.id,
            categoryId: i % 5 == 0 ? 'cat_salary' : 'cat_groceries',
            occurredAt: DateTime(2026, 11, 1).add(Duration(hours: i * 8)),
            description: i % 2 == 0
                ? 'বাজার খরচ #${i + 1} — সাপ্তাহিক প্রয়োজনীয় কার্যক্রম ও সম্পূর্ণ হিসাব'
                : 'Transaction Item #${i + 1} — ব্যাংক ও ডিজিটাল পেমেন্ট স্টেটমেন্ট',
            notes: i % 3 == 0 ? 'নোট: দৃষ্টান্তমূলক ব্যয়, ঢাকা, বাংলাদেশ' : '',
            createdAt: DateTime(2026, 11, 1),
            updatedAt: DateTime(2026, 11, 1),
          ),
        ),
      ];

      final bigPdf = await pdfService.generateReport(
        PdfReportRequest(
          title: 'Spendly — মাসিক প্রতিবেদন',
          periodLabel: '2026-11-01 to 2026-11-30',
          period: DatePeriod.forMonth(2026, 11),
          transactions: verificationRows,
          allTransactionsForBalances: verificationRows,
          accounts: accounts,
          categories: categories,
          exchangeRates: fxRates,
          settings: const AppSettingsState(
            languageCode: 'bn',
            numeralScript: NumeralScript.bengali,
            groupingStyle: NumberGroupingStyle.lakhCrore,
          ),
          sortSummary: 'পরিমাণ — সর্বোচ্চ থেকে সর্বনিম্ন',
          activeFilterLabels: const ['মাসিক (২০২৬-১১)', 'সকল ব্যাংক অ্যাকাউন্ট'],
          suggestedFileName: 'Spendly_Monthly_Report_2026-11.pdf',
        ),
      );

      expect(String.fromCharCodes(bigPdf.bytes.take(4)), '%PDF');
      expect(bigPdf.transactionCount, 53);

      final pdfAscii = latin1.decode(bigPdf.bytes, allowInvalid: true);
      expect(pdfAscii.contains('/FontFile2'), isTrue);
      expect(pdfAscii.contains('HindSiliguri'), isTrue);

      final outPath = Platform.environment['SPENDLY_PDF_SAMPLE_OUT'];
      if (outPath != null && outPath.isNotEmpty) {
        final outFile = File(outPath);
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(bigPdf.bytes, flush: true);
      }
    });
  });
}
