import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/app_localizations.dart';
import '../core/local_sync/local_sync.dart';
import '../core/utils/date_period.dart';
import '../data/db/app_database.dart';
import '../data/db/spendly_sync.dart';
import '../data/repositories/spendly_repository.dart';
import '../domain/models/models.dart';
import '../domain/services/backup_service.dart';
import '../domain/services/financial_engine.dart';
import '../domain/services/import_export_service.dart';
import '../domain/services/pdf_report_service.dart';
import '../domain/services/recurring_service.dart';
import '../domain/services/transaction_query_engine.dart';

/// Immutable reactive snapshot of all local Spendly data loaded from SQLite.
class SpendlyAppData {
  final AppSettingsState settings;
  final List<Account> accounts;
  final List<Category> categories;
  final List<Subcategory> subcategories;
  final List<MoneyTransaction> transactions;
  final List<Budget> budgets;
  final List<SavingsGoal> goals;
  final List<GoalContribution> contributions;
  final List<RecurringRule> recurringRules;
  final List<ExchangeRateRecord> exchangeRates;
  final List<ImportHistoryRecord> importHistory;
  final List<BackupMetadataRecord> backups;

  const SpendlyAppData({
    required this.settings,
    required this.accounts,
    required this.categories,
    required this.subcategories,
    required this.transactions,
    required this.budgets,
    required this.goals,
    required this.contributions,
    required this.recurringRules,
    required this.exchangeRates,
    required this.importHistory,
    required this.backups,
  });

  Account? accountById(String id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  Category? categoryById(String? id) {
    if (id == null) return null;
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

final financialEngineProvider = Provider<FinancialEngine>((ref) {
  return const FinancialEngine();
});

final transactionQueryEngineProvider = Provider<TransactionQueryEngine>((ref) {
  return const TransactionQueryEngine();
});

final repositoryProvider = Provider<SpendlyRepository>((ref) {
  return SpendlyRepository(
    appDatabase: ref.watch(appDatabaseProvider),
    engine: ref.watch(financialEngineProvider),
  );
});

final recurringServiceProvider = Provider<RecurringService>((ref) {
  return RecurringService(ref.watch(repositoryProvider));
});

final importExportServiceProvider = Provider<ImportExportService>((ref) {
  return ImportExportService(
    repository: ref.watch(repositoryProvider),
    engine: ref.watch(financialEngineProvider),
  );
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    appDatabase: ref.watch(appDatabaseProvider),
    repository: ref.watch(repositoryProvider),
  );
});

final pdfReportServiceProvider = Provider<PdfReportService>((ref) {
  final service = PdfReportService(
    engine: ref.watch(financialEngineProvider),
    queryEngine: ref.watch(transactionQueryEngineProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Encrypted sync with the person's other devices. Off until they turn it on.
final localSyncProvider = Provider<LocalSync>((ref) {
  Timer? soon;
  final sync = spendlySync(
    ref.watch(appDatabaseProvider),
    onApplied: () {
      soon ??= Timer(const Duration(milliseconds: 250), () {
        soon = null;
        // The linked backup follows the person's own work, not every change that arrives.
        unawaited(
          ref
              .read(spendlyDataProvider.notifier)
              .refresh(syncLinkedSingleBackup: false),
        );
      });
    },
  );
  ref.onDispose(() {
    soon?.cancel();
    sync.dispose();
  });
  unawaited(sync.start());
  return sync;
});

/// Selected reporting month for Dashboard, Budgets, and Monthly Overview.
class SelectedMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  void setMonth(DateTime monthStart) {
    state = DateTime(monthStart.year, monthStart.month, 1);
  }

  void previousMonth() {
    state = DateTime(state.year, state.month - 1, 1);
  }

  void nextMonth() {
    state = DateTime(state.year, state.month + 1, 1);
  }
}

final selectedMonthProvider =
    NotifierProvider<SelectedMonthNotifier, DateTime>(SelectedMonthNotifier.new);

/// Main reactive controller loading and mutating Spendly's local SQLite state.
class SpendlyDataNotifier extends AsyncNotifier<SpendlyAppData> {
  @override
  Future<SpendlyAppData> build() async {
    final recurring = ref.read(recurringServiceProvider);
    await recurring.processDueRules();
    return _loadAll();
  }

  Future<SpendlyAppData> _loadAll() async {
    final repo = ref.read(repositoryProvider);
    final settings = await repo.getSettings();
    final accounts = await repo.getAccounts(includeArchived: true);
    final categories = await repo.getCategories(includeArchived: true);
    final subcategories = await repo.getSubcategories();
    final transactions = await repo.getTransactions();
    final budgets = await repo.getBudgets();
    final goals = await repo.getSavingsGoals();
    final contributions = await repo.getGoalContributions();
    final recurringRules = await repo.getRecurringRules();
    final exchangeRates = await repo.getExchangeRates();
    final importHistory = await repo.getImportHistory();
    final backups = await repo.getBackupMetadata();

    return SpendlyAppData(
      settings: settings,
      accounts: accounts,
      categories: categories,
      subcategories: subcategories,
      transactions: transactions,
      budgets: budgets,
      goals: goals,
      contributions: contributions,
      recurringRules: recurringRules,
      exchangeRates: exchangeRates,
      importHistory: importHistory,
      backups: backups,
    );
  }

  /// Refreshes all local SQLite state. When [syncLinkedSingleBackup] is true
  /// and the user has enabled an unencrypted auto-updating single `.spendlybackup`
  /// file, automatically compiles & replaces that single file with a fresh
  /// date-time stamp and incremented revision number.
  Future<void> refresh({bool syncLinkedSingleBackup = true}) async {
    if (syncLinkedSingleBackup) {
      try {
        final currentSettings = await ref.read(repositoryProvider).getSettings();
        if (currentSettings.linkedBackupAutoUpdate &&
            currentSettings.linkedBackupPath != null &&
            currentSettings.linkedBackupPath!.isNotEmpty) {
          await ref.read(backupServiceProvider).updateLinkedSingleFileBackup();
        }
      } catch (_) {
        // Never block or lose local SQLite mutations if external backup path is unmounted.
      }
    }
    state = AsyncData(await _loadAll());
  }

  Future<void> updateSettings(AppSettingsState newSettings) async {
    await ref.read(repositoryProvider).saveSettings(newSettings);
    await refresh(syncLinkedSingleBackup: false);
  }
}

final spendlyDataProvider =
    AsyncNotifierProvider<SpendlyDataNotifier, SpendlyAppData>(
  SpendlyDataNotifier.new,
);

/// Convenience provider for current AppSettingsState with safe default while loading.
final appSettingsProvider = Provider<AppSettingsState>((ref) {
  return ref.watch(spendlyDataProvider).value?.settings ??
      const AppSettingsState();
});

/// Convenience provider for localized UI strings.
final appStringsProvider = Provider<AppStrings>((ref) {
  final lang = ref.watch(appSettingsProvider).languageCode;
  return AppStrings(lang);
});

/// Derived Wealth Summary (Total Active Balance vs Net Worth).
final wealthSummaryProvider = Provider<WealthSummary?>((ref) {
  final data = ref.watch(spendlyDataProvider).value;
  if (data == null) return null;
  final engine = ref.watch(financialEngineProvider);
  return engine.computeWealthSummary(
    accounts: data.accounts,
    transactions: data.transactions,
    rates: data.exchangeRates,
    reportingCurrency: data.settings.reportingCurrency,
  );
});

/// Derived Monthly Summary for [selectedMonthProvider].
final monthlySummaryProvider = Provider<PeriodFinancialSummary?>((ref) {
  final data = ref.watch(spendlyDataProvider).value;
  if (data == null) return null;
  final month = ref.watch(selectedMonthProvider);
  final engine = ref.watch(financialEngineProvider);
  return engine.computePeriodSummary(
    period: DatePeriod.forMonth(month.year, month.month),
    transactions: data.transactions,
    rates: data.exchangeRates,
    reportingCurrency: data.settings.reportingCurrency,
  );
});
