# Spendly Testing Strategy & Verification Results

## Automated Test Suites
1. **Financial Engine & Formatting Unit Tests (`test/financial_engine_test.dart` — 11 tests)**:
   - Bangladeshi Lakh/Crore and International grouping (`MoneyFormatter`).
   - Independent English & Bengali numeral localization and inline arithmetic parsing (`1200 + 450.25 - 50.25`).
   - Exact integer minor-unit currency conversion (`BigInt` intermediate, zero IEEE-754 drift).
   - Opening balances excluded from income; transfers invariant to wealth; refunds excluded from income & offsetting expenses/budgets; budget rollover; archived accounts separating Active Balance from Net Worth; locked historical exchange rates; missing exchange rate transparency; savings goals distinct from net worth.
2. **SQLite Database & Services Integration Tests (`test/database_and_services_test.dart` — 5 tests)**:
   - 12-table schema creation, `PRAGMA foreign_keys = ON`, `PRAGMA integrity_check == ok`, bilingual seed categories, zero fake user data.
   - Account deletion protection (`ON DELETE RESTRICT` + `StateError`), cross-currency transfer pair atomicity + fee accounting + atomic pair deletion.
   - Idempotent recurring transaction processing.
   - CSV & XLSX import validation, duplicate detection, invalid row rejection, transactional commit, XLSX export round-trip, and PDF statement generation.
   - Legacy AES-256-GCM encrypted backup, wrong-passphrase rejection, and atomic rollback-safe restore.
3. **Local Portable Backup & Cross-Platform Restore Tests (`test/local_backup_and_restore_test.dart` — 3 comprehensive suites)**:
   - Full Windows → Android (unencrypted) and Android → Windows (AES-256-GCM encrypted) restore across all 12 tables, settings (`firstDayOfWeek`, bilingual locale), and safety backup creation.
   - Single-file auto-incrementing backup replacement: verifies revisions `1 → 2 → 3` compile all new entries into **one updated `.spendlybackup` file** with a fresh date-time filename and delete the superseded file cleanly, restoring all incremental records onto Android.
   - Negative security & corruption matrix: empty file, non-backup text file / invalid magic, wrong encryption password, 1-byte tampered payload (SHA-256 mismatch), unsupported format version (`v99`), incompatible future DB schema (`v99`), missing required tables, corrupted inner SQLite bytes — verifying live database remains 100% untouched after every failure.
4. **PDF Report Export, Bengali Shaping & Sorting/Filtering Tests (`test/pdf_report_and_sorting_test.dart` — 5 tests)**:
   - `DatePeriod` Daily, Weekly (`Saturday` vs `Monday` first day of week), Monthly, Yearly, Custom Range, and invalid range (`end < start`) rejection.
   - `TransactionQueryEngine`: all 7 sort fields (`date`, `amount`, `type`, `account`, `category`, `description`, `createdAt`) × Asc/Desc, combined multi-filters (period + multi-type + account + category + subcategory + min/max amount + search), and input immutability.
   - `BengaliPdfShaper`: pre-base matra (`ি`, `ে`, `ৈ`), split vowel (`ো`, `ৌ`), and `র + ্` reph boundary handling while preserving English text.
   - Exact cross-currency PDF report math (transfers excluded, transfer fees counted, refunds offset expenses) + dynamic filename conventions.
   - Empty date range PDF & 110-transaction multi-page Bengali + English sorted PDF generation.
5. **Cross-Platform UI & Widget Tests (`test/widget_test.dart` — 5 tests)**:
   - Windows Desktop (`1280×800`): 9 sidebar destinations, Light/Dark Glass switch, bilingual English/বাংলা switch.
   - Android Mobile (`360×800`): 5-tab floating pill dock (`Home`, `Ledger`, `Add`, `Budgets`, `More`), `More` hub navigation, Settings Low-GPU fallback.
   - Offline Data Management Hub: verifies 4 offline tabs (`Local Backup & Restore`, `PDF Reports`, `CSV Import & Export`, `XLSX Import & Export`) and asserts zero Google Drive / Google Sheets / Sign-In UI.
   - Transactions Screen: verifies active `Sorted by:` indicator, filter controls, and `Export Current View as PDF`.
   - End-to-end live SQLite balance rendering with independent English UI + Bengali numerals.

## Visual PDF Verification
- Exported a 7-page (110-transaction) bilingual Bengali + English PDF via `PdfReportService`, rendered pages 1–2 to `1240px`-wide PNGs via Windows WinRT `Windows.Data.Pdf.PdfDocument`, and visually inspected both pages confirming razor-sharp SVG logo, Lakh/Crore `৳` Bengali numerals, proper pre-base/split vowel placement, localized headers/footers (`পৃষ্ঠা ১ / ৭`), repeated teal table headers on Page 2, right-aligned amounts, and zero tofu/missing glyphs.

## Latest Executed Test Results (2026-11-20)
- **Static Analysis**: `flutter analyze --no-fatal-infos` → **Exit 0** (`0` errors, `0` warnings; 22 Flutter 3.50 `material.dart` deprecation `info` notices only).
- **Automated Tests**: `flutter test --reporter expanded` → **29 / 29 PASSED** (`0` failures, `0` RenderFlex overflows).
