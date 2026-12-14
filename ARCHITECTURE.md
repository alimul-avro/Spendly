# Spendly Architecture

Spendly is built with **Flutter 3.50 (Dart 3.14)** using a strictly layered, 100% offline-first, modular architecture shared identically between **Windows 11** and **Android 15+**.

## Layer Separation
1. **Core Layer (`lib/core/`)**:
   - `money/`: Exact integer minor-unit currency definitions (`CurrencyInfo`, `MoneyMath`) and locale-aware Lakh/Crore & EN/BN digit formatting/parsing (`MoneyFormatter`).
   - `theme/`: Locked Apple Liquid Glass design tokens (`SpendlyGlassTokens`, `SpendlyTheme`).
   - `l10n/`: Typed English & Bengali resource dictionary (`AppStrings`).
   - `security/`: `BackupCryptoService` (AES-256-GCM + PBKDF2-HMAC-SHA256 + SHA-256).
   - `utils/`: Pure `DatePeriod` daily, weekly (configurable `firstDayOfWeek`), monthly, yearly, and custom date range calculators.
2. **Domain Layer (`lib/domain/`)**:
   - `models/`: Immutable data models for all 12 SQLite entities plus `AppSettingsState`.
   - `services/`:
     - `FinancialEngine`: Pure, side-effect-free calculations (Balances, Net Worth, Savings Rate, Budgets, Rollovers, Savings Goals, Trends).
     - `TransactionQueryEngine`: Pure presentation-side multi-filtering & 7-field Asc/Desc sorting shared identically between `TransactionsScreen` and `PdfReportService`.
     - `PdfReportService`: Offline branded A4 multi-page PDF generator with embedded `HindSiliguri` / `PlusJakartaSans` fonts, `BengaliPdfShaper`, SVG logo, repeated table headers, and dynamic filenames.
     - `SpendlyBackupPackage`: Cross-platform `.spendlybackup` v1 binary container encoder/decoder with SHA-256 checksums, revision tracking, and size/schema guards.
     - `BackupService`: Consistent SQLite snapshot capture, single-file auto-incrementing backup replacement, optional AES-256-GCM encryption, isolated temp-DB validation (`PRAGMA integrity_check`, `PRAGMA foreign_key_check`, 12-table check), local safety backup, and atomic rollback-protected restore.
     - `RecurringService`: Idempotent due recurring rule generator.
     - `ImportExportService`: RFC-4180 CSV & XLSX parser/mapper/deduplicator + local CSV/XLSX exporter.
3. **Data Layer (`lib/data/`)**:
   - `db/`: `AppDatabase` (`sqflite_common_ffi` on Windows/Tests, native `sqflite` on Android), non-destructive versioned `SpendlyMigrations`, and structural-only `SpendlySeedData`.
   - `repositories/`: `SpendlyRepository` encapsulating all SQL queries and multi-step ACID transactions.
4. **State & DI Layer (`lib/providers/`)**:
   - Riverpod providers injecting `AppDatabase`, `FinancialEngine`, `TransactionQueryEngine`, `PdfReportService`, `BackupService`, `SpendlyRepository`, and derived reactive views (`wealthSummaryProvider`, `monthlySummaryProvider`).
   - `SpendlyDataNotifier.refresh()` automatically updates & replaces the user's single linked `.spendlybackup` file when auto-update is enabled.
5. **Presentation Layer (`lib/presentation/`)**:
   - Adaptive `SpendlyAppShell`: 9-destination collapsible glass sidebar on Windows (`width >= 840`) and 5-tab floating glass pill dock + `More` hub on Android (`width < 840`).
   - 4-tab offline **Data Management** hub: `Local Backup & Restore`, `PDF Reports`, `CSV Import & Export`, `XLSX Import & Export`.
   - Zero SQL queries, zero financial calculation formulas, and zero external cloud/OAuth dependencies inside widgets.
