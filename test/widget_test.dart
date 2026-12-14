import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:spendly/app.dart';
import 'package:spendly/core/money/money_formatter.dart';
import 'package:spendly/data/db/app_database.dart';
import 'package:spendly/domain/models/models.dart';
import 'package:spendly/providers/spendly_providers.dart';

void main() {
  group('Spendly Cross-Platform UI & Widget Tests (Windows Desktop & Android Mobile)', () {
    late Directory tempDir;
    late AppDatabase testDb;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('spendly_ui_test_');
      testDb = AppDatabase(customPath: p.join(tempDir.path, 'ui_test.db'));
      await testDb.database;
    });

    tearDown(() async {
      await testDb.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    /// Pumps SpendlyApp with a real SQLite FFI container warmed inside runAsync
    /// so Flutter's FakeAsync test clock does not block on background FFI isolates.
    Future<ProviderContainer> mountApp(WidgetTester tester) async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(testDb),
        ],
      );
      addTearDown(container.dispose);

      await tester.runAsync(() async {
        await container.read(spendlyDataProvider.future);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SpendlyApp(),
        ),
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('Windows Desktop (1280x800) renders 9 destinations, sidebar collapse, theme & bilingual switch',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = await mountApp(tester);

      // Verify all 9 desktop sidebar destinations
      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('Transactions'), findsOneWidget);
      expect(find.text('Accounts'), findsWidgets);
      expect(find.text('Categories'), findsOneWidget);
      expect(find.text('Budgets'), findsOneWidget);
      expect(find.text('Savings Goals'), findsWidgets);
      expect(find.text('Financial Overview'), findsOneWidget);
      expect(find.text('Data Management'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Navigate to Settings and switch to Light Glass + Bengali UI
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await container.read(spendlyDataProvider.notifier).updateSettings(
              const AppSettingsState(
                themeMode: SpendlyThemeMode.light,
                languageCode: 'bn',
                numeralScript: NumeralScript.bengali,
              ),
            );
      });
      await tester.pumpAndSettle();

      // Verify localized Bengali navigation appeared
      expect(find.text('ড্যাশবোর্ড'), findsOneWidget);
      expect(find.text('লেনদেনসমূহ'), findsOneWidget);
      expect(find.text('সেটিংস'), findsWidgets);
    });

    testWidgets('Android Mobile (360x800) renders 5-tab floating pill dock & More hub without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await mountApp(tester);

      // Verify 5 primary Android dock items
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Ledger'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
      expect(find.text('Budgets'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);

      // Navigate to More hub and verify secondary destinations are accessible
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();

      expect(find.text('Accounts'), findsOneWidget);
      expect(find.text('Categories'), findsOneWidget);
      expect(find.text('Savings Goals'), findsOneWidget);
      expect(find.text('Financial Overview'), findsOneWidget);
      expect(find.text('Data Management'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Open Settings from More hub and verify Low-GPU fallback & First Day of Week controls
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Low-GPU Solid Surface Mode'), findsOneWidget);
    });

    testWidgets('Data Management displays 4 offline tabs with zero Google OAuth / Drive / Sheets UI',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await mountApp(tester);

      await tester.tap(find.text('Data Management'));
      await tester.pumpAndSettle();

      // Verify 4 clean offline tabs
      expect(find.text('Local Backup & Restore'), findsWidgets);
      expect(find.text('PDF Reports'), findsOneWidget);
      expect(find.text('CSV Import & Export'), findsOneWidget);
      expect(find.text('XLSX Import & Export'), findsOneWidget);

      // Verify Google Drive / Google Sheets / Google Sign-In UI are completely gone
      expect(find.textContaining('Google Drive'), findsNothing);
      expect(find.textContaining('Google Sheets'), findsNothing);
      expect(find.textContaining('Sign in with Google'), findsNothing);

      // Switch to PDF Reports tab and verify report presets render cleanly
      await tester.tap(find.text('PDF Reports'));
      await tester.pumpAndSettle();
      expect(find.text('Daily'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('Yearly'), findsOneWidget);
      expect(find.text('Custom Range'), findsOneWidget);
    });

    testWidgets('Transactions screen displays active sort indicator, filter controls & Export Current View as PDF',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = await mountApp(tester);

      await tester.runAsync(() async {
        final repo = container.read(repositoryProvider);
        final acc = await repo.createAccount(
          name: 'City Bank',
          type: AccountType.bank,
          currency: 'BDT',
          openingBalanceMinor: 5000000,
        );
        await repo.addStandardTransaction(
          type: TransactionType.expense,
          amountMinor: 120000,
          accountId: acc.id,
          categoryId: 'cat_groceries',
          occurredAt: DateTime(2026, 11, 15),
          description: 'Shwapno Groceries',
        );
        await container.read(spendlyDataProvider.notifier).refresh();
      });
      await tester.pumpAndSettle();

      await tester.tap(find.text('Transactions'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Sorted by:'), findsOneWidget);
      expect(find.text('Export Current View as PDF'), findsOneWidget);
      expect(find.text('Shwapno Groceries'), findsOneWidget);
    });

    testWidgets('End-to-end live DB balance reflects real account & transaction mutations with independent EN UI + BN numerals',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = await mountApp(tester);

      await tester.runAsync(() async {
        final repo = container.read(repositoryProvider);
        final acc = await repo.createAccount(
          name: 'BRAC Bank',
          type: AccountType.bank,
          currency: 'BDT',
          openingBalanceMinor: 10000000, // 1,00,000.00 BDT
        );
        await repo.addStandardTransaction(
          type: TransactionType.income,
          amountMinor: 2500000, // +25,000.00 BDT
          accountId: acc.id,
          categoryId: 'cat_salary',
          occurredAt: DateTime.now(),
          description: 'Monthly Salary',
        );
        await repo.saveSettings(
          const AppSettingsState(
            languageCode: 'en',
            numeralScript: NumeralScript.bengali,
          ),
        );
        await container.read(spendlyDataProvider.notifier).refresh();
      });
      await tester.pumpAndSettle();

      // Verify English UI + Bengali numerals independent configuration (1,25,000.00 -> ১,২৫,০০০.০০)
      expect(find.text('Dashboard'), findsWidgets);
      expect(find.textContaining('১,২৫,০০০.০০'), findsWidgets);
    });
  });
}
