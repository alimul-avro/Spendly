# Spendly — Feature Implementation Report
**Scope:** Complete Google OAuth Removal, Portable Single-File Local Backup & Cross-Platform Restore, Advanced Offline PDF Export (with Bengali Support), Transaction Sorting & Multi-Filtering, and Windows 11 + Android Release Builds.

---

## 1. Summary of Changes

### A. Complete Removal of Google OAuth, Google Drive & Google Sheets
- **Deleted 11 files**:
  - `lib/domain/services/google_auth_service.dart`
  - `lib/domain/services/google_drive_backup_service.dart`
  - `lib/domain/services/google_sheets_service.dart`
  - `lib/core/security/secure_credential_store.dart`
  - `lib/presentation/screens/data_management/cloud_backup_tab.dart`
  - `lib/presentation/screens/data_management/google_sheets_tab.dart`
  - `test/google_drive_and_sheets_test.dart`
  - `GOOGLE_DRIVE_INTEGRATION_PLAN.md`, `GOOGLE_DRIVE_BACKUP.md`, `GOOGLE_SHEETS_INTEGRATION.md`, `GOOGLE_OAUTH_SETUP.md`
- **Removed dependencies from `pubspec.yaml`**: `flutter_secure_storage`, `app_links`, `http`.
- **Android Manifest hardened (`android/app/src/main/AndroidManifest.xml`)**: Removed `android.permission.INTERNET`, OAuth deep-link `<intent-filter>`, and `https` browser `<queries>`. Confirmed via `aapt2 dump permissions` on the compiled release APK: **zero `INTERNET` permission** in final APK.
- **Clean Windows Release bundle**: Rebuilt cleanly so leftover `app_links_plugin.dll` and `flutter_secure_storage_windows_plugin.dll` were purged; only active runtime DLLs remain.
- **Codebase Audit**: Verified zero Google OAuth / Drive / Sheets references remain in `lib/`, `pubspec.yaml`, or `AndroidManifest.xml`.

### B. Portable Single-File Local Backup & Cross-Platform Restore (`.spendlybackup`)
- **Files Created / Modified**:
  - `lib/domain/services/spendly_backup_package.dart` — Binary `.spendlybackup` v1 container with `revisionNumber`, outer/inner SHA-256 checksums, empty-file & size guards (`≤ 250 MB` package, `≤ 1 MB` manifest), and local date-time filename formatter (`Spendly_Backup_YYYY-MM-DD_HH-mm-ss.spendlybackup`).
  - `lib/domain/services/backup_service.dart` — Consistent SQLite WAL-checkpointed snapshot capture, atomic `.tmp` write + post-write SHA-256 verification, **single-file auto-incrementing backup replacement** (`updateLinkedSingleFileBackup` replaces old backup file ONLY after new file verification succeeds), optional AES-256-GCM encryption via `BackupCryptoService`, isolated temp-DB validation (`PRAGMA integrity_check`, `PRAGMA foreign_key_check`, 12 required tables, schema compatibility), pre-restore local safety backup, and atomic swap with automatic rollback on error.
  - `lib/domain/models/models.dart` & `lib/data/repositories/spendly_repository.dart` — Added `firstDayOfWeek`, `linkedBackupPath`, `linkedBackupAutoUpdate`, `linkedBackupRevision`, `linkedBackupUpdatedAt` to `AppSettingsState` & `app_settings`.
  - `lib/providers/spendly_providers.dart` — Wired `SpendlyDataNotifier.refresh(syncLinkedSingleBackup: true)` to automatically compile incremental edits into the single linked `.spendlybackup` file when enabled.
  - `lib/presentation/screens/data_management/local_backup_tab.dart` — Full Liquid Glass UI with native Save As (Windows) / SAF (Android), optional AES-256-GCM passphrase toggle, Auto-Update Single Backup toggle, manual `Update & Replace Single File Now` action, visible stage progress (`LocalBackupStage` / `LocalRestoreStage`), and mandatory restore replacement warning modal.

### C. Advanced Offline PDF Report Export & Bengali Support
- **Files Created / Modified**:
  - `lib/core/utils/date_period.dart` — Added `DatePeriod.forDay`, `DatePeriod.forWeek(anchor, firstDayOfWeek: ...)`, `DatePeriod.forCustomRange(start, endInclusive)` (rejects `end < start`), and `endInclusive`.
  - `lib/domain/services/pdf_report_service.dart` — Offline multi-page A4 branded PDF generator supporting Daily, Weekly, Monthly, Yearly, Custom Date Range, and **Export Current View as PDF**:
    - Embeds offline OFL fonts (`HindSiliguri-Regular.ttf`, `HindSiliguri-Bold.ttf`, `PlusJakartaSans-Variable.ttf`) and Spendly's vector SVG logo (`spendly_logo_light_primary.svg`).
    - Includes `BengaliPdfShaper` for pre-base vowel (`ি`, `ে`, `ৈ`), split vowel (`ো`, `ৌ`), and `র + ্` (reph) visual reordering.
    - Computes exact integer minor-unit totals via `FinancialEngine` (transfers excluded from income/expense, fees included, refunds offset expenses, historical FX conversion, opening & closing balances).
    - Exports ALL matching rows in exact sorted order across multi-page tables with repeated teal headers, right-aligned amounts, wrapped descriptions/notes, and localized page numbers (`Page X of Y` / `পৃষ্ঠা ১ / ৭`).
  - `lib/presentation/screens/data_management/pdf_reports_tab.dart` — Period selector, sort selector, live financial preview card, native Save As/SAF export, and Open PDF action.
  - `lib/presentation/screens/settings/settings_screen.dart` — Added **First Day of Week** setting (`Saturday` / `Sunday` / `Monday`) used by weekly reports and filters.

### D. Transaction Sorting & Multi-Filter Engine
- **Files Created / Modified**:
  - `lib/domain/services/transaction_query_engine.dart` — Pure presentation-side `TransactionQueryState` & `TransactionQueryEngine` supporting all 7 sort fields (`Date`, `Amount`, `Type`, `Account`, `Category`, `Description`, `Creation Date`) × Asc/Desc and combinable filters (Period, Multi-Type, Account, Category, Subcategory, Min/Max Amount, Search).
  - `lib/presentation/screens/transactions/transactions_screen.dart` — Full sorting dropdown + direction toggle, collapsible filter controls, visible `Sorted by:` indicator, active filter chips, `Clear All Filters`, and `Export Current View as PDF` with preview dialog.
  - `lib/presentation/screens/data_management/data_management_screen.dart` — Clean 4-tab offline hub (`Local Backup & Restore`, `PDF Reports`, `CSV Import & Export`, `XLSX Import & Export`) using `PlatformFile.readAsBytes()` for full Windows + Android SAF compatibility.

---

## 2. Automated Testing & Visual Verification Summary
- **Static Analysis**: `flutter analyze --no-fatal-infos` → **0 errors, 0 warnings** (22 Flutter 3.50 `material.dart` deprecation `info` notices only).
- **Automated Tests**: `flutter test --reporter expanded` → **29 / 29 PASSED**:
  - `test/financial_engine_test.dart`: 11 tests
  - `test/database_and_services_test.dart`: 5 tests
  - `test/local_backup_and_restore_test.dart`: 3 comprehensive suites (Windows ↔ Android unencrypted & encrypted restore, single-file auto-incrementing revisions 1→2→3 leaving 1 file on disk, and 7-case corruption/tampering/wrong-password/schema-mismatch safety matrix)
  - `test/pdf_report_and_sorting_test.dart`: 5 tests (periods, 7-field sorting & combined filters, Bengali shaper, exact cross-currency math & filenames, empty + 110-row multi-page PDF)
  - `test/widget_test.dart`: 5 tests (Windows 1280×800, Android 360×800, 4-tab offline Data Management with zero Google UI, Transactions sorting/export button, live bilingual EN UI + BN numerals)
- **Visual Bengali PDF Inspection**: Rendered pages 1–2 of a generated 7-page (110-transaction) bilingual Bengali + English PDF to `1240px`-wide PNGs via Windows WinRT `Windows.Data.Pdf.PdfDocument` and visually inspected both pages. Caught and fixed a `র + ্` reph matra ordering issue on `সর্বোচ্চ` and localized PDF sort/filter/page footer labels (`পৃষ্ঠা ১ / ৭`).

---

## 3. Known & Transparently Disclosed Limitations
1. **Bengali Conjunct Ligatures in Vector PDF (`dart_pdf`)**: Because `package:pdf` maps TrueType `cmap` glyphs without an OpenType GSUB conjunct shaper, Bengali virama conjuncts (`যুক্তাক্ষর`, e.g., `প্র`, `ব্য`, `সর্বোচ্চ`) display with an explicit visible hasanta (`প্‌র`, `ব্‌য`, `সর্‌বোচ্‌চ`) rather than fused ligature glyphs. Pre-base/split vowels (`ি`, `ে`, `ৈ`, `ো`, `ৌ`), `৳`, and Bengali numerals (`০-৯`) render cleanly, and text remains 100% vector-sharp and searchable.
2. **Android Single-File Auto-Update Scope**: On Windows 11, direct writable file paths enable automatic silent replacement of the single linked `.spendlybackup` file after every edit. On Android 15+, Storage Access Framework (`FilePicker.saveFile`) grants one-shot `content://` write URIs, so Android users update their single backup explicitly via Save As/SAF when exporting, while manual replacement and restore work seamlessly via SAF.
3. **Android Physical Device Runtime Test**: `adb devices` reported no attached Android device or emulator during final verification. The Android Release APK compiled cleanly (`67.17 MB`), passed `aapt2` manifest & zero-permission verification, and all Android responsive UI layouts (`360×800`) passed widget tests.
4. **Release Signing**: `app-release.apk` is signed with the standard local debug/development key configured in `android/app/build.gradle.kts`; configure a production keystore (`key.properties`) prior to Play Store distribution.
