import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:spendly/core/money/currency.dart';
import 'package:spendly/data/db/app_database.dart';
import 'package:spendly/data/repositories/spendly_repository.dart';
import 'package:spendly/domain/models/models.dart';
import 'package:spendly/domain/services/backup_service.dart';
import 'package:spendly/domain/services/financial_engine.dart';
import 'package:spendly/domain/services/import_export_service.dart';
import 'package:spendly/domain/services/recurring_service.dart';

void main() {
  group('SQLite Database, Repository, Recurring, CSV/XLSX & Encrypted Backup/Restore', () {
    late Directory tempDir;
    late AppDatabase appDb;
    late SpendlyRepository repo;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('spendly_test_');
      appDb = AppDatabase(customPath: p.join(tempDir.path, 'spendly_test.db'));
      repo = SpendlyRepository(appDatabase: appDb);
      await appDb.database;
    });

    tearDown(() async {
      await appDb.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('creates all 12 tables, seeds bilingual default categories, and passes integrity_check', () async {
      expect(await appDb.verifyIntegrity(), isTrue);
      final cats = await repo.getCategories();
      expect(cats.length, greaterThanOrEqualTo(16));
      expect(cats.any((c) => c.nameBn == 'বেতন ও ভাতা'), isTrue);
      // Zero fake user accounts or transactions seeded
      expect(await repo.getAccounts(), isEmpty);
      expect(await repo.getTransactions(), isEmpty);
    });

    test('protects account history against deletion and enforces atomic transfer pairs', () async {
      final bdtAcc = await repo.createAccount(
        name: 'BRAC Bank',
        type: AccountType.bank,
        currency: 'BDT',
        openingBalanceMinor: 5000000,
      );
      final usdAcc = await repo.createAccount(
        name: 'USD Card',
        type: AccountType.bank,
        currency: 'USD',
        openingBalanceMinor: 10000, // $100
      );

      // Cross-currency transfer: $50 USD -> 6,000 BDT with $2 fee
      final pair = await repo.addTransfer(
        fromAccountId: usdAcc.id,
        toAccountId: bdtAcc.id,
        sourceAmountMinor: 5000,
        destinationAmountMinor: 600000,
        exchangeRateMicros: MoneyMath.parseRateToMicros('120.00'),
        feeMinor: 200,
        occurredAt: DateTime(2026, 11, 15),
      );
      expect(pair.$1.transferGroupId, pair.$2.transferGroupId);

      // Attempting to delete account with transactions MUST throw
      expect(() => repo.deleteAccountSafely(bdtAcc.id), throwsStateError);

      // Verify balances reflect exact cross-currency amounts + fee
      final txs = await repo.getTransactions();
      const engine = FinancialEngine();
      expect(engine.computeAccountNativeBalanceMinor(account: usdAcc, transactions: txs), 4800);
      expect(engine.computeAccountNativeBalanceMinor(account: bdtAcc, transactions: txs), 5600000);

      // Deleting one leg deletes both legs atomically
      await repo.deleteTransaction(pair.$1.id);
      expect(await repo.getTransactions(), isEmpty);
    });

    test('processes due recurring rules and advances nextRunAt without duplication', () async {
      final acc = await repo.createAccount(
        name: 'Cash',
        type: AccountType.cash,
        currency: 'BDT',
        openingBalanceMinor: 1000000,
      );
      await repo.createRecurringRule(
        title: 'Monthly Rent',
        type: TransactionType.expense,
        amountMinor: 2000000,
        currency: 'BDT',
        accountId: acc.id,
        categoryId: 'cat_housing',
        frequency: RecurringFrequency.monthly,
        nextRunAt: DateTime(2026, 10, 1),
      );

      final service = RecurringService(repo);
      final created = await service.processDueRules(asOf: DateTime(2026, 11, 15));
      expect(created, 2); // Oct 1 and Nov 1

      // Running again on same date creates 0 duplicates
      final secondRun = await service.processDueRules(asOf: DateTime(2026, 11, 15));
      expect(secondRun, 0);
    });

    test('CSV & XLSX import validates rows, detects duplicates, and exports cleanly', () async {
      final acc = await repo.createAccount(
        name: 'bKash',
        type: AccountType.mfs,
        currency: 'BDT',
        openingBalanceMinor: 0,
      );
      final io = ImportExportService(repository: repo);

      const sampleCsv = '''Date,Type,Amount,Account,Category,Description,Notes
2026-11-10,income,95000.00,bKash,Salary & Payroll,Nov Salary,Direct credit
2026-11-11,expense,2450.50,bKash,Groceries & Bazar,Shwapno,Weekly bazar
2026-11-11,expense,2450.50,bKash,Groceries & Bazar,Shwapno,Duplicate in batch
bad-date,expense,100.00,bKash,Groceries & Bazar,Invalid Row,Should fail
''';

      final parsed = io.parseCsvString(content: sampleCsv, sourceName: 'test.csv');
      final mapping = io.suggestMapping(parsed.headers, fallbackAccountId: acc.id);
      final preview = await io.validateAndPreview(data: parsed, mapping: mapping);

      expect(preview.validNewCount, 2);
      expect(preview.duplicateCount, 1);
      expect(preview.errorCount, 1);

      final history = await io.commitImport(data: parsed, preview: preview);
      expect(history.importedRows, 2);
      expect(history.skippedDuplicates, 1);
      expect(history.failedRows, 1);

      // Export to XLSX and parse it back
      final xlsxBytes = await io.exportToXlsxBytes();
      final reparsed = io.parseXlsxBytes(bytes: xlsxBytes, sourceName: 'export.xlsx');
      expect(reparsed.rows.length, 2);

      // Export to PDF bytes and confirm valid %PDF header
      final pdfBytes = await io.exportToPdfBytes(
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 30),
      );
      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
    });

    test('AES-256-GCM encrypted backup validates integrity, rejects wrong passphrase, and restores safely', () async {
      final acc = await repo.createAccount(
        name: 'Main Vault',
        type: AccountType.savings,
        currency: 'BDT',
        openingBalanceMinor: 50000000,
      );
      await repo.addStandardTransaction(
        type: TransactionType.income,
        amountMinor: 1000000,
        accountId: acc.id,
        occurredAt: DateTime(2026, 11, 10),
        description: 'Pre-backup deposit',
      );

      final backupDir = p.join(tempDir.path, 'backups');
      final backupService = BackupService(appDatabase: appDb, repository: repo);
      final meta = await backupService.createBackup(
        destinationDirectoryPath: backupDir,
        passphrase: 'StrongSpendlyPass#2026',
      );
      expect(meta.isEncrypted, isTrue);
      expect(await File(meta.filePath).exists(), isTrue);

      // Wrong passphrase MUST fail validation
      final badCheck = await backupService.validateBackupFile(
        filePath: meta.filePath,
        passphrase: 'WrongPassword',
      );
      expect(badCheck.isValid, isFalse);

      // Correct passphrase passes validation
      final goodCheck = await backupService.validateBackupFile(
        filePath: meta.filePath,
        passphrase: 'StrongSpendlyPass#2026',
      );
      expect(goodCheck.isValid, isTrue);
      expect(goodCheck.schemaVersion, 1);

      // Mutate live DB after backup
      await repo.addStandardTransaction(
        type: TransactionType.expense,
        amountMinor: 999900,
        accountId: acc.id,
        occurredAt: DateTime(2026, 11, 20),
        description: 'Post-backup expense to be rolled back',
      );
      expect((await repo.getTransactions()).length, 2);

      // Restore encrypted backup -> should restore exact pre-backup state (1 tx)
      await backupService.restoreBackupFile(
        filePath: meta.filePath,
        passphrase: 'StrongSpendlyPass#2026',
      );
      final restoredTxs = await repo.getTransactions();
      expect(restoredTxs.length, 1);
      expect(restoredTxs.first.description, 'Pre-backup deposit');
    });
  });
}
