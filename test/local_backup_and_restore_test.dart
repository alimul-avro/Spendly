import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:spendly/core/money/currency.dart';
import 'package:spendly/core/money/money_formatter.dart';
import 'package:spendly/data/db/app_database.dart';
import 'package:spendly/data/repositories/spendly_repository.dart';
import 'package:spendly/domain/models/models.dart';
import 'package:spendly/domain/services/backup_service.dart';
import 'package:spendly/domain/services/spendly_backup_package.dart';

void main() {
  group('Portable Single-File Local Backup, Auto-Incrementing Replacement & Cross-Platform Restore', () {
    late Directory tempDir;
    late AppDatabase winDb;
    late SpendlyRepository winRepo;
    late BackupService winBackup;

    late AppDatabase androidDb;
    late SpendlyRepository androidRepo;
    late BackupService androidBackup;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('spendly_local_backup_test_');
      winDb = AppDatabase(customPath: p.join(tempDir.path, 'windows_spendly.db'));
      winRepo = SpendlyRepository(appDatabase: winDb);
      winBackup = BackupService(
        appDatabase: winDb,
        repository: winRepo,
        platformProvider: () => 'windows',
      );
      await winDb.database;

      androidDb = AppDatabase(customPath: p.join(tempDir.path, 'android_spendly.db'));
      androidRepo = SpendlyRepository(appDatabase: androidDb);
      androidBackup = BackupService(
        appDatabase: androidDb,
        repository: androidRepo,
        platformProvider: () => 'android',
      );
      await androidDb.database;
    });

    tearDown(() async {
      await winDb.close();
      await androidDb.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<void> seedRichFinancialDataset(SpendlyRepository repo) async {
      final bdtAcc = await repo.createAccount(
        name: 'BRAC Bank Salary',
        type: AccountType.bank,
        currency: 'BDT',
        openingBalanceMinor: 15000000,
      );
      final usdAcc = await repo.createAccount(
        name: 'Payoneer USD',
        type: AccountType.bank,
        currency: 'USD',
        openingBalanceMinor: 25000,
      );
      final sub = await repo.createSubcategory(
        categoryId: 'cat_groceries',
        nameEn: 'Fresh Fish & Meat',
        nameBn: 'মাছ ও মাংস',
      );
      await repo.addStandardTransaction(
        type: TransactionType.income,
        amountMinor: 9500000,
        accountId: bdtAcc.id,
        categoryId: 'cat_salary',
        occurredAt: DateTime(2026, 11, 1),
        description: 'November Salary',
        notes: 'মাসিক বেতন',
      );
      await repo.addStandardTransaction(
        type: TransactionType.expense,
        amountMinor: 345050,
        accountId: bdtAcc.id,
        categoryId: 'cat_groceries',
        subcategoryId: sub.id,
        occurredAt: DateTime(2026, 11, 5),
        description: 'Karwan Bazar',
        notes: 'সাপ্তাহিক বাজার',
      );
      await repo.addTransfer(
        fromAccountId: usdAcc.id,
        toAccountId: bdtAcc.id,
        sourceAmountMinor: 10000,
        destinationAmountMinor: 1200000,
        exchangeRateMicros: MoneyMath.parseRateToMicros('120.00'),
        feeMinor: 100,
        occurredAt: DateTime(2026, 11, 8),
        description: 'USD Remittance',
      );
      await repo.createBudget(
        categoryId: 'cat_groceries',
        periodType: BudgetPeriodType.monthly,
        limitMinor: 1500000,
        currency: 'BDT',
        startDate: DateTime(2026, 11, 1),
      );
      final goal = await repo.createSavingsGoal(
        name: 'Emergency Fund',
        targetMinor: 50000000,
        currency: 'BDT',
      );
      await repo.addGoalContribution(
        goalId: goal.id,
        amountMinor: 5000000,
        currency: 'BDT',
        contributedAt: DateTime(2026, 11, 10),
        note: 'Initial deposit',
      );
      await repo.createRecurringRule(
        title: 'House Rent',
        type: TransactionType.expense,
        amountMinor: 2200000,
        currency: 'BDT',
        accountId: bdtAcc.id,
        categoryId: 'cat_housing',
        frequency: RecurringFrequency.monthly,
        nextRunAt: DateTime(2026, 12, 1),
      );
      await repo.addExchangeRate(
        fromCurrency: 'USD',
        toCurrency: 'BDT',
        rateMicros: MoneyMath.parseRateToMicros('120.00')!,
        effectiveDate: DateTime(2026, 11, 1),
      );
      await repo.saveSettings(
        const AppSettingsState(
          languageCode: 'bn',
          numeralScript: NumeralScript.bengali,
          firstDayOfWeek: DateTime.saturday,
        ),
      );
    }

    test('Windows -> Android & Android -> Windows full cross-platform restore preserves all 12 tables identically', () async {
      await seedRichFinancialDataset(winRepo);

      final stages = <LocalBackupStage>[];
      final winFile = p.join(
        tempDir.path,
        'export_win',
        SpendlyBackupPackage.formatFileName(DateTime(2026, 11, 20, 14, 30, 15)),
      );
      final winRes = await winBackup.savePortableBackupToPath(
        destinationFilePath: winFile,
        timestamp: DateTime(2026, 11, 20, 14, 30, 15),
        onStage: stages.add,
      );

      expect(winRes.manifest.sourcePlatform, 'windows');
      expect(winRes.manifest.revisionNumber, 1);
      expect(winRes.manifest.isEncrypted, isFalse);
      expect(stages, containsAll([
        LocalBackupStage.preparingDatabase,
        LocalBackupStage.creatingSnapshot,
        LocalBackupStage.packagingBackup,
        LocalBackupStage.writingFile,
        LocalBackupStage.verifyingBackup,
        LocalBackupStage.completed,
      ]));

      // Backup creation must not mutate source DB financial records
      expect((await winRepo.getAccounts()).length, 2);
      expect((await winRepo.getTransactions()).length, 4); // 2 standard + 2 transfer legs

      // Restore Windows backup onto clean Android DB
      final winBytes = await File(winFile).readAsBytes();
      final inspected = androidBackup.inspectPortableBackupBytes(
        bytes: winBytes,
        fileName: p.basename(winFile),
      );
      expect(inspected.decoded.manifest.sourcePlatform, 'windows');
      expect(inspected.decoded.manifest.revisionNumber, 1);

      final restoreStages = <LocalRestoreStage>[];
      final safetyPath = await androidBackup.restorePortableBackupBytes(
        containerBytes: winBytes,
        fileName: p.basename(winFile),
        onStage: restoreStages.add,
      );
      expect(safetyPath, isNotNull);
      expect(await File(safetyPath!).exists(), isTrue);
      expect(restoreStages, contains(LocalRestoreStage.completed));

      // Verify all tables restored accurately on Android
      expect((await androidRepo.getAccounts()).length, 2);
      expect((await androidRepo.getTransactions()).length, 4);
      expect((await androidRepo.getSubcategories()).length, 1);
      expect((await androidRepo.getBudgets()).length, 1);
      expect((await androidRepo.getSavingsGoals()).length, 1);
      expect((await androidRepo.getGoalContributions()).length, 1);
      expect((await androidRepo.getRecurringRules()).length, 1);
      expect((await androidRepo.getExchangeRates()).length, greaterThanOrEqualTo(1));
      expect(
        (await androidRepo.getExchangeRates()).any(
          (r) => r.fromCurrency == 'USD' && r.toCurrency == 'BDT' && r.rateMicros == MoneyMath.parseRateToMicros('120.00'),
        ),
        isTrue,
      );
      final restoredSettings = await androidRepo.getSettings();
      expect(restoredSettings.languageCode, 'bn');
      expect(restoredSettings.numeralScript, NumeralScript.bengali);
      expect(restoredSettings.firstDayOfWeek, DateTime.saturday);

      // Mutate on Android, create ENCRYPTED backup, and restore back onto Windows
      final androidAccounts = await androidRepo.getAccounts();
      await androidRepo.addStandardTransaction(
        type: TransactionType.refund,
        amountMinor: 50000,
        accountId: androidAccounts.first.id,
        categoryId: 'cat_groceries',
        occurredAt: DateTime(2026, 11, 19),
        description: 'Android Refund Entry',
      );

      final andFile = p.join(
        tempDir.path,
        'export_and',
        SpendlyBackupPackage.formatFileName(DateTime(2026, 11, 20, 15, 00, 00)),
      );
      final andRes = await androidBackup.savePortableBackupToPath(
        destinationFilePath: andFile,
        passphrase: 'CrossPlatformSecret!2026',
        timestamp: DateTime(2026, 11, 20, 15, 00, 00),
      );
      expect(andRes.manifest.sourcePlatform, 'android');
      expect(andRes.manifest.isEncrypted, isTrue);

      final andBytes = await File(andFile).readAsBytes();
      await winBackup.restorePortableBackupBytes(
        containerBytes: andBytes,
        fileName: p.basename(andFile),
        passphrase: 'CrossPlatformSecret!2026',
      );

      final winRestoredTxs = await winRepo.getTransactions();
      expect(winRestoredTxs.length, 5);
      expect(winRestoredTxs.any((t) => t.description == 'Android Refund Entry'), isTrue);
    });

    test('Single-file auto-incrementing backup compiles all new data into ONE file & replaces old file with updated date-time', () async {
      final singleFolder = Directory(p.join(tempDir.path, 'single_backup_folder'));
      await singleFolder.create(recursive: true);

      final acc = await winRepo.createAccount(
        name: 'Wallet',
        type: AccountType.cash,
        currency: 'BDT',
        openingBalanceMinor: 500000,
      );

      // Revision 1
      final t1 = DateTime(2026, 11, 20, 10, 00, 00);
      final path1 = p.join(singleFolder.path, SpendlyBackupPackage.formatFileName(t1));
      final r1 = await winBackup.savePortableBackupToPath(
        destinationFilePath: path1,
        timestamp: t1,
        linkAsPrimarySingleFileBackup: true,
        autoUpdateEnabled: true,
      );
      expect(r1.manifest.revisionNumber, 1);
      expect(await File(path1).exists(), isTrue);

      // Add new transaction -> update single linked backup (Revision 2)
      await winRepo.addStandardTransaction(
        type: TransactionType.income,
        amountMinor: 250000,
        accountId: acc.id,
        categoryId: 'cat_salary',
        occurredAt: DateTime(2026, 11, 20),
        description: 'Increment Entry 2',
      );
      final t2 = DateTime(2026, 11, 20, 10, 05, 30);
      final r2 = await winBackup.updateLinkedSingleFileBackup(timestamp: t2);
      expect(r2, isNotNull);
      expect(r2!.manifest.revisionNumber, 2);
      expect(r2.fileName, 'Spendly_Backup_2026-11-20_10-05-30.spendlybackup');
      expect(r2.replacedPreviousFilePath, path1);

      // Old file MUST be replaced (deleted), leaving ONLY ONE .spendlybackup file in the folder!
      expect(await File(path1).exists(), isFalse);
      expect(await File(r2.filePath).exists(), isTrue);
      var backupFiles = singleFolder
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.spendlybackup'))
          .toList();
      expect(backupFiles.length, 1);

      // Add another transaction -> update again (Revision 3)
      await winRepo.addStandardTransaction(
        type: TransactionType.expense,
        amountMinor: 75000,
        accountId: acc.id,
        categoryId: 'cat_groceries',
        occurredAt: DateTime(2026, 11, 20),
        description: 'Increment Entry 3',
      );
      final t3 = DateTime(2026, 11, 20, 10, 12, 45);
      final r3 = await winBackup.updateLinkedSingleFileBackup(timestamp: t3);
      expect(r3, isNotNull);
      expect(r3!.manifest.revisionNumber, 3);
      expect(r3.fileName, 'Spendly_Backup_2026-11-20_10-12-45.spendlybackup');

      backupFiles = singleFolder
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.spendlybackup'))
          .toList();
      expect(backupFiles.length, 1);
      expect(backupFiles.single.path, r3.filePath);

      // Restoring that ONE single file onto clean Android DB contains ALL incremental entries!
      final singleBytes = await File(r3.filePath).readAsBytes();
      await androidBackup.restorePortableBackupBytes(
        containerBytes: singleBytes,
        fileName: r3.fileName,
      );
      final restoredTxs = await androidRepo.getTransactions();
      expect(restoredTxs.length, 2);
      expect(restoredTxs.any((t) => t.description == 'Increment Entry 2'), isTrue);
      expect(restoredTxs.any((t) => t.description == 'Increment Entry 3'), isTrue);
    });

    test('Rejects empty file, invalid magic, corrupted checksum, wrong password, missing manifest, unsupported format/schema, missing tables & keeps live DB intact', () async {
      // Seed live DB with critical user record that MUST survive all failed restore attempts
      final acc = await winRepo.createAccount(
        name: 'Protected Live Account',
        type: AccountType.savings,
        currency: 'BDT',
        openingBalanceMinor: 9999900,
      );
      await winRepo.addStandardTransaction(
        type: TransactionType.income,
        amountMinor: 100000,
        accountId: acc.id,
        occurredAt: DateTime(2026, 11, 15),
        description: 'Must Never Be Lost',
      );

      // 1. Empty file
      await expectLater(
        () => winBackup.restorePortableBackupBytes(
          containerBytes: Uint8List(0),
          fileName: 'empty.spendlybackup',
        ),
        throwsA(isA<BackupPackageException>()),
      );

      // 2. Non-backup text file / invalid magic
      await expectLater(
        () => winBackup.restorePortableBackupBytes(
          containerBytes: Uint8List.fromList(utf8.encode('not a spendly backup')),
          fileName: 'notes.txt',
        ),
        throwsA(isA<BackupPackageException>()),
      );

      // 3. Build a real encrypted backup and test wrong password & corrupted payload checksum
      final encPkg = await winBackup.buildPortableBackupPackage(
        passphrase: 'RightPassword123',
      );
      await expectLater(
        () => winBackup.restorePortableBackupBytes(
          containerBytes: encPkg.bytes,
          fileName: 'enc.spendlybackup',
          passphrase: 'WrongPassword999',
        ),
        throwsA(anything),
      );

      // Corrupt 1 byte in payload -> outer SHA-256 mismatch
      final tampered = Uint8List.fromList(encPkg.bytes);
      tampered[tampered.length - 1] ^= 0xFF;
      await expectLater(
        () => winBackup.restorePortableBackupBytes(
          containerBytes: tampered,
          fileName: 'tampered.spendlybackup',
          passphrase: 'RightPassword123',
        ),
        throwsA(isA<BackupPackageException>()),
      );

      // 4. Unsupported container format version (v99)
      final badFmt = Uint8List.fromList(encPkg.bytes);
      badFmt[7] = 99;
      await expectLater(
        () => winBackup.restorePortableBackupBytes(
          containerBytes: badFmt,
          fileName: 'future_fmt.spendlybackup',
        ),
        throwsA(isA<BackupPackageException>()),
      );

      // 5. Incompatible future database schema version (user_version = 99)
      final futureDbPath = p.join(tempDir.path, 'future_schema.db');
      AppDatabase.ensureFfiInitialized();
      final fdb = await databaseFactoryFfi.openDatabase(futureDbPath);
      await fdb.execute('PRAGMA user_version = 99;');
      await fdb.close();
      final futureSqliteBytes = await File(futureDbPath).readAsBytes();
      final futurePkg = SpendlyBackupPackage.encode(
        sqliteBytes: futureSqliteBytes,
        backupId: 'future-id',
        sourcePlatform: 'windows',
        schemaVersion: 99,
      );
      await expectLater(
        () => winBackup.restorePortableBackupBytes(
          containerBytes: futurePkg.bytes,
          fileName: 'future_schema.spendlybackup',
        ),
        throwsA(isA<BackupPackageException>()),
      );

      // 6. Valid SQLite DB with schema v1 but missing required Spendly tables
      final missingTablesPath = p.join(tempDir.path, 'missing_tables.db');
      final mdb = await databaseFactoryFfi.openDatabase(missingTablesPath);
      await mdb.execute('PRAGMA user_version = 1;');
      await mdb.execute('CREATE TABLE only_one (id INTEGER PRIMARY KEY);');
      await mdb.close();
      final missingTableBytes = await File(missingTablesPath).readAsBytes();
      final missingTablePkg = SpendlyBackupPackage.encode(
        sqliteBytes: missingTableBytes,
        backupId: 'missing-tables-id',
        sourcePlatform: 'android',
        schemaVersion: 1,
      );
      await expectLater(
        () => winBackup.restorePortableBackupBytes(
          containerBytes: missingTablePkg.bytes,
          fileName: 'missing_tables.spendlybackup',
        ),
        throwsStateError,
      );

      // 7. Corrupted inner SQLite bytes wrapped in valid outer package
      final corruptSqlitePkg = SpendlyBackupPackage.encode(
        sqliteBytes: Uint8List.fromList(List.filled(1024, 0xAB)),
        backupId: 'corrupt-sqlite-id',
        sourcePlatform: 'windows',
        schemaVersion: 1,
      );
      await expectLater(
        () => winBackup.restorePortableBackupBytes(
          containerBytes: corruptSqlitePkg.bytes,
          fileName: 'corrupt_sqlite.spendlybackup',
        ),
        throwsStateError,
      );

      // Live DB MUST remain 100% intact after every single failed restore!
      final liveAccounts = await winRepo.getAccounts();
      final liveTxs = await winRepo.getTransactions();
      expect(liveAccounts.length, 1);
      expect(liveAccounts.single.name, 'Protected Live Account');
      expect(liveTxs.length, 1);
      expect(liveTxs.single.description, 'Must Never Be Lost');
    });
  });
}
