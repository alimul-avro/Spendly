# Spendly — Targeted Bug Fix Report
**Date:** 2026-11-20  
**Scope:** (1) Single-File Update/Replace Reliability (Windows 11 + Android SAF) & (2) True HarfBuzz OpenType Bangla PDF Font Rendering

---

## 1. Root Cause of the Single-File Update/Replace Problem

Tracing the full UI → Service → Filesystem pipeline uncovered five concrete root causes across Windows and Android:

1. **Destructive Delete-Before-Rename (`backup_service.dart`)**:
   - The previous `savePortableBackupToPath` deleted the existing destination file (`await targetFile.delete()`) *before* renaming the temporary file into place. If rename failed (e.g., Windows file lock, antivirus lock, or permission error), the original file was already deleted and lost.
2. **Windows Double-Write & Extensionless Orphan Files (`local_backup_tab.dart`)**:
   - `FilePicker.saveFile(..., bytes: pkg.bytes)` on Windows already writes the bytes directly to disk. The UI then appended `.spendlybackup` if omitted and called `savePortableBackupToPath`, rebuilding a second package (incrementing revision again) and leaving behind an extensionless orphan file.
3. **Broken Android SAF Single-File Update (`local_backup_tab.dart`)**:
   - On Android, creating a backup wrote to the user-chosen SAF `content://` URI *and* silently created a hidden copy inside private app storage (`getApplicationDocumentsDirectory()`), linking `linkedBackupPath` to that hidden internal file. Tapping **Update & Replace Single File Now** updated only the hidden private file — the user's actual Downloads/Documents SAF file never changed.
4. **Silently Swallowed Lock Failures & Missing Overwrite Flow**:
   - Locked superseded files threw `FileSystemException` inside an empty `catch (_) {}`, leaving duplicate backup files while reporting success. There was also no dedicated **Replace Existing Backup File** flow with source inspection and explicit overwrite confirmation.
5. **Stale UI Toggle State**:
   - `_autoUpdateSingleFile` was stored in local widget state (`true`) rather than synchronized from `settings.linkedBackupAutoUpdate`.

---

## 2. Exact Files Changed for Single-File Update/Replace

- **Created**: [lib/core/storage/single_file_replacer.dart](lib/core/storage/single_file_replacer.dart) — Universal `SingleFileReplacer`, `FileReplaceResult`, `FileReplaceException`, `FileReplaceErrorCode`, `AndroidSafFileBridge`, and `MethodChannelAndroidSafBridge`.
- **Modified**: [android/app/src/main/kotlin/com/spendly/spendly/MainActivity.kt](android/app/src/main/kotlin/com/spendly/spendly/MainActivity.kt) — Native Android SAF `MethodChannel` (`com.spendly.spendly/saf_file_ops`) handling `ACTION_OPEN_DOCUMENT`, `ACTION_CREATE_DOCUMENT`, `takePersistableUriPermission`, `ContentResolver.openOutputStream(uri, "wt")`, and read-back SHA-256 verification without broad storage permissions.
- **Modified**: [lib/domain/services/backup_service.dart](lib/domain/services/backup_service.dart) — Wired `SingleFileReplacer` into `savePortableBackupToPath`, `updateLinkedSingleFileBackup` (both Windows paths and Android `content://` URIs), `createAndroidSafPortableBackup`, and `replaceExistingBackupDestination`; added `sha256`, `replacedExisting`, and `warningMessage` to `PortableBackupResult`.
- **Modified**: [lib/presentation/screens/data_management/local_backup_tab.dart](lib/presentation/screens/data_management/local_backup_tab.dart) — Fixed Windows double-write & orphan cleanup, synced auto-update toggle with `settings.linkedBackupAutoUpdate`, added **Replace Existing Backup File** with explicit overwrite confirmation modal, enabled real Android SAF in-place updates, and added automatic **Export New Copy** fallback when an Android provider is read-only.
- **Created Regression Suite**: [test/single_file_replacement_test.dart](test/single_file_replacement_test.dart)

---

## 3. Replacement Strategy & Platform Considerations

- **Shared Safety Pipeline (`SingleFileReplacer`)**:
  1. Validates source file/bytes (rejects missing files, directories, and 0-byte payloads).
  2. Computes expected SHA-256 digest.
  3. **Windows / Desktop**: Stages replacement bytes into `<dest>.spendly_tmp_<ts>_<rand>` in the destination directory via explicit `RandomAccessFile` `writeFrom` + `flush` + `close`, verifies staged size + SHA-256 *before* touching the destination, moves existing destination to `<dest>.spendly_orig_<ts>` (rollback guard — fails safely if locked!), renames staged file into destination, re-reads destination to verify exact size + SHA-256, deletes rollback backup & superseded file *only* after verification succeeds, and always cleans up abandoned temp files in `finally` (restoring rollback backup on any failure).
  4. **Android (SAF)**: Uses `ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT` with `FLAG_GRANT_PERSISTABLE_URI_PERMISSION | FLAG_GRANT_WRITE_URI_PERMISSION`, overwrites via `openOutputStream(uri, "wt")`, flushes/closes, and verifies exact size & SHA-256 by reading back via `openInputStream(uri)`. If a provider refuses direct overwrite (`SecurityException` / `UnsupportedOperationException`), throws `FileReplaceErrorCode.providerReadOnly` and prompts the user with a one-tap **Export New Copy** SAF fallback.

---

## 4. Root Cause of Bengali PDF Rendering Problems

- `package:pdf` maps Unicode codepoints directly to single TrueType `cmap` glyph IDs and **does not execute OpenType `GSUB` (Glyph Substitution) or `GPOS` (Glyph Positioning) layout tables**.
- Simple Unicode character reordering (`BengaliPdfShaper`) could only reorder basic pre-base vowels (`ি`, `ে`, `ৈ`, `ো`, `ৌ`); it could **not** form Bengali conjunct consonants (`যুক্তাক্ষর`), contextual `reph` (`র্`), `ya-phala` (`্য`), `ra-phala` (`্র`), half-forms, or GPOS mark positioning.
- Consequently, complex Bengali words like `সর্বোচ্চ`, `রাষ্ট্র`, `শ্রদ্ধা`, `স্বাধীনতা`, `দৃষ্টান্ত`, `কার্যক্রম`, `ব্যাংক`, `সম্পূর্ণ`, and `প্রয়োজনীয়` rendered with disconnected visible viramas (`্`) instead of proper Bengali ligatures.
- In addition, legacy `ImportExportService.exportToPdfBytes` still used built-in Helvetica (which lacks Unicode support entirely).

---

## 5. Font & OpenType Shaping Solution Selected

- Integrated **`pdf_text_shaper: ^1.1.1`** (Apache-2.0) backed by **`harfbuzz_ffi: ^0.5.1`** (MIT, native **HarfBuzz 14.4.0** compiled for Windows `x64` and Android `arm64-v8a`, `armeabi-v7a`, `x86_64`).
- Updated [lib/domain/services/pdf_report_service.dart](lib/domain/services/pdf_report_service.dart) to remove manual Unicode reordering completely and render every PDF text element (headers, titles, sort/filter banners, summary KPIs, category tables, multi-page transaction cells, wrapped descriptions/notes, and footers) via `ShapedText` using HarfBuzz OpenType `GSUB` + `GPOS` shaping (`language: 'bn'` for Bengali/mixed runs, `'en'` for pure English runs).
- Added `_sanitizeForFonts` guard so ZWNJ (`U+200C`) and ZWJ (`U+200D`) pass through to HarfBuzz intact while any rare unsupported symbol (e.g., emoji in a note) falls back safely instead of crashing PDF generation.
- Updated [lib/domain/services/import_export_service.dart](lib/domain/services/import_export_service.dart) so `exportToPdfBytes` delegates to `PdfReportService` (eliminating the legacy Helvetica path).
- Wired `ref.onDispose(service.dispose)` in [lib/providers/spendly_providers.dart](lib/providers/spendly_providers.dart) so native HarfBuzz font pointers are cleanly released.

---

## 6. Font License & Embedding Details

- **Primary Bengali + Latin Font**: **Hind Siliguri** (`assets/fonts/HindSiliguri-Regular.ttf`, `assets/fonts/HindSiliguri-Bold.ttf`) — licensed under **SIL Open Font License 1.1** ([assets/fonts/OFL-HindSiliguri.txt](assets/fonts/OFL-HindSiliguri.txt)), permitting free commercial/offline bundling and PDF embedding.
- **Fallback Latin Font**: **Plus Jakarta Sans** (`assets/fonts/PlusJakartaSans-Variable.ttf`) — licensed under **SIL OFL 1.1** ([assets/fonts/OFL-PlusJakartaSans.txt](assets/fonts/OFL-PlusJakartaSans.txt)).
- **Embedding & Portability**: Every `ShapedTextStyle` enables `preserveUnicodeText: true`, which embeds `HindSiliguri` (`/FontFile2` verified in automated PDF byte tests) as an invisible searchable Unicode text layer alongside infinitely scalable HarfBuzz-shaped vector glyph outlines. Generated PDFs render identically on any PDF viewer with zero dependency on system fonts.
- **Both Platform Bundles Verified**:
  - Windows `Release\` bundles `harfbuzz_ffi.dll` (`2,616.5 KB`) + `HindSiliguri-*.ttf`.
  - Android `app-release.apk` bundles `lib/arm64-v8a/libharfbuzz_ffi.so`, `lib/armeabi-v7a/libharfbuzz_ffi.so`, `lib/x86_64/libharfbuzz_ffi.so`, and all `HindSiliguri-*.ttf` assets.

---

## 7. Bengali Test Strings & Visual Inspection Results

A real 5-page (53-transaction) PDF containing **every supplied Bengali test string** was generated via `PdfReportService`, rendered to `1400px`-wide PNGs (Pages 1 & 2) using Windows WinRT `Windows.Data.Pdf.PdfDocument`, and visually inspected:

| Category | Verified Strings | Visual Inspection Result |
|---|---|---|
| **Basic Bengali** | `বাংলা ভাষায় ব্যক্তিগত আয় ও ব্যয়ের হিসাব।`, `দৈনিক, সাপ্তাহিক, মাসিক ও বার্ষিক প্রতিবেদন।` | Crisp, properly shaped `ব্য`, `ক্ত`, `প্ত`, `র্ষি`, `প্র`; zero clipped or overlapping glyphs |
| **Complex Conjuncts & Reph** | `সর্বোচ্চ`, `রাষ্ট্র`, `শ্রদ্ধা`, `স্বাধীনতা`, `দৃষ্টান্ত`, `কার্যক্রম`, `ব্যাংক`, `সম্পূর্ণ`, `প্রয়োজনীয়` | **100% authentic fused conjuncts & reph** (`র্বো`, `চ্চ`, `ষ্ট্র`, `শ্র`, `দ্ধ`, `স্ব`, `দৃ`, `ষ্ট`, `ন্ত`, `র্য`, `ক্র`, `ব্যা`, `ম্প`, `র্পূ`, `প্র`); automated HarfBuzz assertions confirmed `glyphs.length < runes.length` and zero `.notdef` (`0`) |
| **Mixed Bengali & English** | `Spendly — মাসিক প্রতিবেদন`, `Total Income: ৳৫০,০০০`, `Total Expense: ৳১২,৫০০`, `Balance: ৳৩৭,৫০০` | Unified baseline alignment and clean script transitions within the same paragraph and table cell |
| **Numerals & Currency** | `০১২৩৪৫৬৭৮৯`, `৳১,২৫,০০০.৫০`, `৳১২,৩৪,৫৬৭.০০` | Authentic `৳` Taka glyph, Bengali digits, and Lakh/Crore grouping; right-aligned cleanly in amount column |
| **Multi-Page Layout** | 5 pages (`পৃষ্ঠা ১ / ৫`, `পৃষ্ঠা ২ / ৫`) | Spendly SVG logo repeated in header, teal table header row repeated automatically on Page 2, wrapped multi-line notes, zero overflow |

---

## 8. Regression Test Results

- **Command**: `flutter test --reporter expanded`
- **Result**: **36 / 36 PASSED** (`0` failures, `0` warnings):
  - `test/single_file_replacement_test.dart`: **7 / 7 passed** (new file creation, safe overwrite with temp cleanup, zero-byte/missing/directory rejection, pre-replace SHA-256 verification abort preserving original, locked destination file handling on Windows, source-file replacement, Android SAF cancel + create + in-place overwrite + `providerReadOnly` fallback detection + local in-place backup replacement)
  - `test/pdf_report_and_sorting_test.dart`: **5 / 5 passed** (periods, 7-field sorting & filters, HarfBuzz OpenType GSUB conjunct verification on all supplied Bengali strings, embedded `/FontFile2` + `HindSiliguri` verification, empty + multi-page verification PDF)
  - `test/local_backup_and_restore_test.dart`: **3 / 3 suites passed**
  - `test/database_and_services_test.dart`: **5 / 5 passed**
  - `test/financial_engine_test.dart`: **11 / 11 passed**
  - `test/widget_test.dart`: **5 / 5 passed**

---

## 9. Flutter Analyzer Results

- **Command**: `flutter analyze --no-fatal-infos`
- **Result**: **Exit code 0 — 0 errors, 0 warnings** (22 Flutter 3.50 `package:flutter/material.dart` deprecation `info` notices only).

---

## 10. Windows Build Result & Artifact Location

- **Command**: `flutter build windows --release` (`94.8s`, clean `Release\` rebuild)
- **Result**: **SUCCEEDED**
- **Release Folder**: `d:\Projects\SPENDLY\build\windows\x64\runner\Release\` (`37.84 MB` total bundle)
- **Main Executable**: `d:\Projects\SPENDLY\build\windows\x64\runner\Release\spendly.exe` (`84,480 bytes`)
- **SHA-256**: `92DE5BEBBC7B1F2DBE1FAA7249E3D193028BE9AB12D56AAF8A75231A46F23844`
- **Runtime Check**: Launched `spendly.exe` from `Release\`, verified live execution (`PID=10272`, zero crash), closed cleanly. Confirmed `harfbuzz_ffi.dll` (`2,616.5 KB`), `flutter_windows.dll`, `sqlite3.dll`, `url_launcher_windows_plugin.dll`, and `dartjni.dll` are all bundled.

---

## 11. Android Build Result & Artifact Location

- **Command**: `flutter build apk --release` (`309.3s`)
- **Result**: **SUCCEEDED**
- **APK Path**: `d:\Projects\SPENDLY\build\app\outputs\flutter-apk\app-release.apk`
- **APK Size**: `78,398,970 bytes` (`74.77 MB`)
- **SHA-256**: `51A08266B72F3C9481684F3392B4C84FA7C86D0C5BD66F4FEA486294C875A61C`
- **APK Inspection**: Verified via `aapt2` and ZIP inspection: `com.spendly.spendly` (`1.0.0+1`, `minSdk 24`, `targetSdk 36`), **zero `INTERNET` permission**, zero storage permissions, native `libharfbuzz_ffi.so` present for `arm64-v8a`, `armeabi-v7a`, and `x86_64`, and all `HindSiliguri-*.ttf` fonts bundled.

---

## 12. Known Limitations (Transparent Disclosure)

1. **Android Physical Device Verification**: `adb devices` reported zero connected Android devices or emulators during this verification session. Android SAF behavior was verified through Kotlin compilation, APK packaging/manifest verification, and deterministic automated tests against `AndroidSafFileBridge`, not live physical hardware execution.
2. **Dependency Override for `excel 4.0.6`**: `pubspec.yaml` includes `dependency_overrides: xml: ^7.0.1` so `pdf_text_shaper: ^1.1.1` (`pdf: ^3.13.1`, `xml: ^7.0.1`) coexists with `excel: ^4.0.6` (`xml <7.0.0`). All XLSX import/export tests in `database_and_services_test.dart` passed with `xml 7.1.0`.
3. **PDF File Size with Vector Outlines**: Embedding `HindSiliguri` + HarfBuzz vector glyph outlines makes multi-page Bengali PDFs larger (~1.5 MB for a dense 5-page bilingual report) compared to simple ASCII PDFs, in exchange for 100% viewer-independent, razor-sharp OpenType Bengali conjunct rendering and searchable text.
4. **Android Release Signing**: `app-release.apk` is signed with the local debug signing config in `android/app/build.gradle.kts`; configure a production keystore (`android/key.properties`) prior to Play Store publishing.
