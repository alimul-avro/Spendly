# Changelog

## [1.2.0] - 2027-01-01

### Added
- **Local sync** switch, off at first. Your own PCs and Android phones keep each other up to date over your Wi-Fi or network, encrypted, without internet or an account. You allow each new device on both sides after comparing a 6-digit number.
- Synced devices **stay connected in the background** and reconnect by themselves: on the PC in the tray next to the clock, on the phone with a quiet notification. A small notice shows when changes arrive. You can turn this off, or let Spendly start with Windows.
- Automatic updates, when you allow them, also install while Spendly stays in the background.
- Opening Spendly again shows the window that is already open instead of a second one.
- The Android app can update a copy that was built on the owner's PC, and keeps its data.
- Shared: accounts, categories, transactions with their attachments, recurring rules, budgets, savings goals and exchange rates.
- Stays on each device: language, theme, the linked backup file and the lists of imports and backups.

### Good to know
- At least one of the devices must be a Windows PC, and all of them need version 1.2.0 or newer.
- Sync is not a backup. What you delete on one device is deleted on the others too.

### Security
- While the switch is off, Spendly opens no port and sends nothing. While it is on, Spendly talks only to devices that you allowed, at private network addresses.

## [1.1.0] - 2027-01-01

### Added
- **Internet access** switch. Spendly makes no connection until you allow it, and contacts only GitHub, for updates only.
- **Update automatically** switch. Spendly looks for a new version once a day and installs it while you aren't using it: on Windows when you close it, on Android in the background, downloading on Wi-Fi only.
- **Check for updates** button that downloads the new version and shows what changed.
- The Android app updates itself too, and is now published as a signed APK.

### Security
- Updates are installed only when they are signed with the project's own key. A failed install leaves the old version in place.
- The Android app now has the `INTERNET` permission, which only the updater uses.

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
