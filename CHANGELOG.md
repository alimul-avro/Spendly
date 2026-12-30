# Changelog

## [1.0.2]
- The updater no longer offers the version that is already installed.
- Windows updates are installed only when they match the SHA-256 published by GitHub.
- Android no longer copies app data to the device's cloud backup.

## [1.0.0] - 2026-11-20 (Phase 2 Initial Release)
### Added
- Complete cross-platform Flutter 3.50 application for Windows 11 and Android 15+.
- Locked Phase 1 **Equilibrium Flow** brand identity, 8 theme-adaptive SVG logos, Windows multi-resolution `.ico`, and Android Adaptive Launcher Icons.
- Locked **Spendly Apple Liquid Glass** 4-tier visual system with Light Glass, Dark Glass, Low-GPU Solid Surface Fallback, and Reduced Motion support.
- 12-table local SQLite schema with non-destructive versioned migrations, strict foreign keys, and 64-bit integer minor-unit monetary storage.
- Pure unit-tested `FinancialEngine` supporting BDT (`৳`) Lakh/Crore formatting, multi-currency (`BDT`, `USD`, `EUR`, `GBP`, `INR`), transfers, cross-currency transfers with fees, refunds, monthly/weekly budgets with rollover, savings goals, and historical exchange-rate accuracy.
- Independent English / বাংলা (Bengali) localization and English / Bengali numeral script with offline-bundled SIL OFL 1.1 fonts (`Plus Jakarta Sans`, `Hind Siliguri`, `JetBrains Mono`).
- CSV & XLSX import wizard (preview, map, validate, deduplicate, atomic commit), CSV/XLSX/PDF export, optional manual Google Sheets REST v4 Push/Pull bridge, and AES-256-GCM encrypted backup & validated restore.
- Automated unit, database integration, and cross-platform widget test suites.
