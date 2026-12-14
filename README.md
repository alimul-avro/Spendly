# Spendly

**Manage Money. Find Your Balance.**  
An independent, **100% offline-first, local-first**, cross-platform personal finance application for **Windows 11** and **Android 15+**, featuring **The Equilibrium Flow** brand identity and the **Spendly Apple Liquid Glass** design system.

## Highlights
- **100% Offline-First Local SQLite Ledger**: Works completely without internet access, Google Account sign-in, Google OAuth, ads, or external cloud storage. Even the Android `INTERNET` permission is omitted.
- **Exact Integer Financial Arithmetic**: Stores all monetary amounts in 64-bit integer minor units (`100 minor units = 1.00`) and exchange rates in micro-units (`1,000,000 = 1.000000`) — zero IEEE-754 floating-point drift.
- **Bangladeshi Taka (BDT `৳`) First + Multi-Currency**: Native Lakh/Crore (`৳ 1,25,450.00`) and International Million grouping across `BDT`, `USD`, `EUR`, `GBP`, and `INR` with manually maintained historical exchange rates.
- **Independent Bilingual Localization**: Configure **English / বাংলা** interface language and **English (`1,25,450`) / Bengali (`১,২৫,৪৫০`)** numerals independently, using offline-bundled OFL fonts (`Plus Jakarta Sans`, `Hind Siliguri`, `JetBrains Mono`).
- **Apple Liquid Glass Visual Language**: Light Glass & Dark Glass themes with 4-tier optical depth, 90%–93% opaque Tier-3 Financial Data Wells (`17.7:1` AAA contrast), Low-GPU Solid Surface Mode, and Reduced Motion support.
- **Portable Cross-Platform Single-File Backup & Restore (`.spendlybackup`)**: Choose where to save backups on Windows or Android (SAF), optionally encrypt with AES-256-GCM, automatically compile incremental edits into **one date-time-stamped `.spendlybackup` file** that replaces the previous backup after verification, and restore seamlessly between Windows ↔ Android with automatic safety backup & rollback protection.
- **Advanced Offline PDF Report Export + Full Transaction Sorting & Filtering**: Export Daily, Weekly (configurable first day of week), Monthly, Yearly, Custom Date Range, and **Export Current View as PDF** (preserving exact sorting & all matching filtered rows across multi-page A4 reports with embedded Bengali + English typography).
- **Complete Personal Finance Suite**: Accounts & Wallets, Categories & Subcategories, Unified Add Transaction (Income, Expense, Same & Cross-Currency Transfers with fees, Refunds), Transaction Calendar, Full 7-Field Sorting & Multi-Filter Engine, Recurring Rules, Monthly/Weekly Budgets with optional Rollover, Savings Goals & Contributions, Monthly/Yearly Financial Overview & Analytics, and Local CSV/XLSX Import & Export.

## Quick Start
```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run -d windows
flutter build windows --release
flutter build apk --release
```

## Documentation Index
- [ARCHITECTURE.md](ARCHITECTURE.md)
- [DATABASE_SCHEMA.md](DATABASE_SCHEMA.md)
- [FINANCIAL_LOGIC.md](FINANCIAL_LOGIC.md)
- [LOCALIZATION.md](LOCALIZATION.md)
- [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md)
- [SECURITY_AND_PRIVACY.md](SECURITY_AND_PRIVACY.md)
- [LOCAL_BACKUP_AND_RESTORE.md](LOCAL_BACKUP_AND_RESTORE.md)
- [CROSS_PLATFORM_BACKUP_FORMAT.md](CROSS_PLATFORM_BACKUP_FORMAT.md)
- [PDF_REPORT_EXPORT.md](PDF_REPORT_EXPORT.md)
- [SORTING_AND_FILTERING.md](SORTING_AND_FILTERING.md)
- [TESTING.md](TESTING.md)
- [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md)
- [FEATURE_IMPLEMENTATION_REPORT.md](FEATURE_IMPLEMENTATION_REPORT.md)
- [FINAL_BUILD_VERIFICATION.md](FINAL_BUILD_VERIFICATION.md)
- [CHANGELOG.md](CHANGELOG.md)
- [PHASE2_PROGRESS.md](PHASE2_PROGRESS.md)
