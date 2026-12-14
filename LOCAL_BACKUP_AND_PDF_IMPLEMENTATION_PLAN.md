# Spendly — Local Backup, Cross-Platform Restore, Advanced PDF Export & Sorting Implementation Plan

**Project:** Spendly (Flutter 3.50 / Dart 3.14 — Windows 11 & Android 15+)  
**Architecture:** 100% Offline-First, Local-First SQLite (Zero Google OAuth / Zero Cloud Dependency)

---

## 1. Existing Implementation Analysis

All existing documentation (`README.md`, `ARCHITECTURE.md`, `DATABASE_SCHEMA.md`, `FINANCIAL_LOGIC.md`, `LOCALIZATION.md`, `DESIGN_SYSTEM.md`, `SECURITY_AND_PRIVACY.md`, `TESTING.md`, `BUILD_AND_RELEASE.md`, `PHASE2_PROGRESS.md`) and services (`backup_service.dart`, `backup_crypto_service.dart`, `spendly_backup_package.dart`, `import_export_service.dart`, `financial_engine.dart`, `spendly_repository.dart`, `app_database.dart`, `migrations.dart`, `data_management_screen.dart`, `transactions_screen.dart`) were inspected:

- **Reusable Core Strengths**:
  - `BackupCryptoService` already implements genuine AES-256-GCM + PBKDF2-HMAC-SHA256 (`100,000` iterations, random 16-byte salt, random 12-byte nonce, `"SPBK\x01"` AAD).
  - `SpendlyBackupPackage` already implements a single-file cross-platform `.spendlybackup` binary format with JSON manifest and dual SHA-256 checksums (`payloadSha256` + `sqliteSha256`).
  - `BackupService` already performs WAL checkpointing (`PRAGMA wal_checkpoint(TRUNCATE)`), isolated `PRAGMA integrity_check`, schema checks, and atomic rollback-safe restore.
  - `FinancialEngine` already computes exact 64-bit integer balances, net worth, refunds, transfers, budgets, and historical exchange rates.
- **Gaps to Close**:
  1. Remove all Google OAuth, Google Drive, Google Sheets, and secure-token dependencies/UI/docs/tests cleanly.
  2. Upgrade `SpendlyBackupPackage` + `BackupService` to support **single-file auto-incrementing local backup** (one compiled `.spendlybackup` file that increments `revisionNumber`, updates the date-time stamp in filename/manifest, and atomically replaces the previous backup file whenever new data is saved/edited — zero clutter of separate backup files per edit), plus full native Windows Save As & Android SAF document picker support and foreign-key integrity validation (`PRAGMA foreign_key_check`) before restore.
  3. Build `TransactionQueryEngine` for full multi-field sorting (Date, Amount, Type, Account, Category, Description, Creation Date × Asc/Desc) and multi-criteria filtering (Daily/Weekly/Monthly/Yearly/Custom, Types, Account, Category, Subcategory, Amount Range, Search).
  4. Build `PdfReportService` supporting Daily, Weekly (configurable week-start day), Monthly, Yearly, Custom Date Range, and **Export Current View as PDF** (preserving exact sorting & full matching dataset), with embedded `HindSiliguri` + `PlusJakartaSans` fonts and Bengali visual shaping/reordering so Bengali text and numerals render cleanly without missing glyphs or broken matra placement.

---

## 2. Files to Remove (Google OAuth & Cloud Cleanup)

- `lib/domain/services/google_auth_service.dart`
- `lib/domain/services/google_drive_backup_service.dart`
- `lib/domain/services/google_sheets_service.dart`
- `lib/core/security/secure_credential_store.dart`
- `lib/presentation/screens/data_management/cloud_backup_tab.dart`
- `lib/presentation/screens/data_management/google_sheets_tab.dart`
- `test/google_drive_and_sheets_test.dart`
- `GOOGLE_DRIVE_INTEGRATION_PLAN.md`
- `GOOGLE_DRIVE_BACKUP.md`
- `GOOGLE_SHEETS_INTEGRATION.md`
- `GOOGLE_OAUTH_SETUP.md`
- Unused dependencies removed from `pubspec.yaml`: `flutter_secure_storage`, `app_links`, `http`.
- Android permissions/intents removed from `android/app/src/main/AndroidManifest.xml`: `android.permission.INTERNET`, OAuth `<intent-filter>`, `https` browser `<queries>`.

---

## 3. Files to Create & Modify

### New Core Services & UI
- `lib/domain/services/transaction_query_engine.dart`: Pure filtering & sorting engine shared by Transactions UI and PDF Export.
- `lib/domain/services/pdf_report_service.dart`: Dedicated multi-page PDF generator with Spendly branding, embedded `HindSiliguri` & `PlusJakartaSans` TTF fonts, Bengali visual matra reordering, full period calculators (Daily/Weekly/Monthly/Yearly/Custom/Filtered View), category summaries, opening/closing balance context, repeated table headers, page numbers, and footers.
- `lib/presentation/screens/data_management/local_backup_tab.dart`: Liquid Glass UI for Create Backup (native Save As / SAF), Active Auto-Updating Single-File Backup management, Optional AES-256-GCM encryption, real stage-by-stage progress, and Import/Restore with full confirmation modal.
- `lib/presentation/screens/data_management/pdf_reports_tab.dart`: Liquid Glass UI for Daily, Weekly (with week-start selector), Monthly, Yearly, and Custom Range PDF reports with dynamic filenames, Save As / SAF destination picker, and Open/Share actions.
- `test/local_backup_and_restore_test.dart`: Exhaustive 19+ scenario backup/restore, auto-increment single-file replacement, corruption, password, schema, and rollback test suite.
- `test/pdf_report_and_sorting_test.dart`: Exhaustive sorting, filtering, period report, Bengali glyph/numeral rendering, multi-page, and filtered-view PDF export test suite.

### Modified Files
- `lib/domain/models/models.dart`: Add `firstDayOfWeek` (`1=Mon..7=Sun`, default `6=Sat` or `1=Mon` configurable) and linked single-file backup metadata (`linkedBackupPath`, `linkedBackupAutoUpdate`, `linkedBackupRevision`, `linkedBackupUpdatedAt`) to `AppSettingsState`.
- `lib/domain/services/spendly_backup_package.dart`: Add `revisionNumber` and `checksums` map to `SpendlyBackupManifest` + strict max-size & integrity guards.
- `lib/domain/services/backup_service.dart`: Implement portable single-file `.spendlybackup` creation (`createPortableBackupBytes`, `saveAndLinkSingleFileBackup`, `autoIncrementLinkedBackupIfEnabled`, `inspectPortableBackupBytes`, `restorePortableBackupBytes` with `PRAGMA integrity_check` + `PRAGMA foreign_key_check` + safety backup + atomic rollback).
- `lib/data/repositories/spendly_repository.dart`: Persist `first_day_of_week` and linked backup preferences cleanly in `app_settings`.
- `lib/providers/spendly_providers.dart`: Remove Google providers; wire `TransactionQueryEngine`, `PdfReportService`, and automatic single-file backup refresh hook when mutations commit.
- `lib/presentation/screens/transactions/transactions_screen.dart`: Upgrade with complete Sorting & Filtering panel, active sort/filter indicators, Clear/Reset actions, and **`Export Current View as PDF`** preview & export workflow.
- `lib/presentation/screens/data_management/data_management_screen.dart`: Restructure cleanly into 4 offline tabs: **Local Backup & Restore**, **PDF Reports**, **CSV Import & Export**, **XLSX Import & Export**.
- `lib/presentation/screens/settings/settings_screen.dart`: Add configurable **First Day of Week** preference for Weekly reports & filters.

---

## 4. Single-File Auto-Incrementing Backup Strategy

To fulfill the single-file incrementing backup requirement cleanly without creating duplicate files on every edit:
1. User creates a backup via **Create Backup** and picks a destination directory/filename (e.g., `D:\Backups\Spendly_Backup_2026-11-20_19-30-00.spendlybackup`).
2. Spendly compiles the entire SQLite database + manifest (`revisionNumber: 1`) + SHA-256 checksums into that single `.spendlybackup` file, verifies it on disk, and records its path as the active linked single-file backup.
3. Whenever new data is added or edited in Spendly (when **Auto-Update Single Backup File** is enabled for standard unencrypted backups, or whenever the user clicks **Update Backup Now**):
   - Spendly increments `revisionNumber` (`N → N + 1`), builds the new timestamped filename (`Spendly_Backup_<new_YYYY-MM-DD_HH-mm-ss>.spendlybackup`) in the same folder, writes atomically via `.tmp` rename, verifies SHA-256 integrity, and **removes the previous backup file only after the new file is verified** — guaranteeing **exactly ONE always-current `.spendlybackup` file** with accurate date-time indication!

---

## 5. Testing & Release Build Plan

1. Run `flutter pub get` & `flutter analyze`.
2. Run full `flutter test` suite (preserving all 19 baseline tests + adding comprehensive Local Backup/Restore, Sorting/Filtering, and Bengali PDF tests).
3. Render representative Bengali + English PDF reports to PNG and visually inspect layout, glyphs, table headers, and page numbers.
4. Build and verify **Windows 11 Release** (`flutter build windows --release` → `spendly.exe`, SHA-256, launch check).
5. Build and verify **Android Release APK** (`flutter build apk --release` → `app-release.apk`, SHA-256, APK verification & emulator/device check).
6. Produce all required documentation (`LOCAL_BACKUP_AND_RESTORE.md`, `CROSS_PLATFORM_BACKUP_FORMAT.md`, `PDF_REPORT_EXPORT.md`, `SORTING_AND_FILTERING.md`, `FEATURE_IMPLEMENTATION_REPORT.md`, `FINAL_BUILD_VERIFICATION.md`, and updated project docs).
