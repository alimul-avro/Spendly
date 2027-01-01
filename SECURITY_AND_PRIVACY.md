# Spendly Security & Privacy Architecture

## Privacy Guarantees
- **Local-First, Offline Until You Decide**: Spendly makes no connection until you allow it. The only code that can go online is the updater (`lib/core/services/app_updater.dart`). No user registration, login, Google OAuth, cloud storage, analytics telemetry, or advertising SDKs exist anywhere in the application.
- **Internet Access Switch**: Spendly asks once whether it may go online for updates. The answer can be changed in Settings at any time on Windows and Android. When it is off, Spendly makes no connection to the internet. When it is on, Spendly contacts only GitHub, to look for and download new versions. Your data is never sent. As with any download, GitHub sees your IP address.
- **Android Permissions**: Since v1.1.0, `AndroidManifest.xml` requests `INTERNET`, `ACCESS_NETWORK_STATE`, `REQUEST_INSTALL_PACKAGES` and `UPDATE_PACKAGES_WITHOUT_USER_ACTION`, for the updater. Since v1.2.0, local sync uses the first two as well. Android can't limit `INTERNET` to one purpose, so the switch is enforced by Spendly itself.
- **Local Sync**: Off until the person turns it on. While it is off, Spendly opens no port and sends nothing. While it is on, Spendly talks only to private IPv4 addresses (`lib/core/local_sync/`).
- **Sync in the Background**: With a connected device, Spendly can stay in the tray on Windows, or behind a notification on Android (`FOREGROUND_SERVICE_CONNECTED_DEVICE`, `CHANGE_NETWORK_STATE`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`). "Stay connected in the background" turns it off. Each connection uses a fresh key, so recorded traffic stays unreadable even if a device is lost later.
  - **First connection**: both devices agree on a key with X25519 and show the same 6-digit number. The person compares it and allows it on both. Someone in between would cause different numbers. The new device then gets a random 256-bit key of its own.
  - **Every connection**: new keys for each direction (HMAC-SHA256 from the device key and both sides' random numbers) and XChaCha20-Poly1305 for every message. Recorded traffic can't be replayed.
  - **Stored keys**: on Windows protected for the signed-in Windows account (DPAPI), on Android in the app's private folder, which is not in cloud backups.
  - **Removing a device** ends its access at once. It keeps the data that it already has.
- **Signed Updates**: An update is installed only when its `SHA256SUMS.txt` carries a valid Ed25519 signature of the project's own key and the download matches it.
- **Zero Persisted Passwords**: Optional backup encryption passphrases are used transiently in memory during encryption/decryption and are never written to SQLite, `app_settings`, disk, or logs.
- **Strict Relational Data Integrity**: SQLite enforces `PRAGMA foreign_keys = ON`, `CHECK` constraints on positive amounts and rates, atomic transactions for transfer pairs, and `ON DELETE RESTRICT` on accounts/categories with transaction history.

## Portable Backup Security (`.spendlybackup` + AES-256-GCM)
- **Standard Portable Backup (`.spendlybackup`)**: Single-file container with manifest JSON, `revisionNumber`, outer `payloadSha256`, and inner `sqliteSha256`. Suitable for private local storage or encrypted drives.
- **Encrypted Portable Backup (`.spendlybackup` with `SPBK` v1 payload)**:
  - **Cipher**: AES-256-GCM (authenticated encryption with associated data header `"SPBK\x01"`).
  - **Key Derivation**: PBKDF2-HMAC-SHA256 (`100,000` iterations, random 16-byte cryptographic salt per backup, random 12-byte GCM nonce).
  - **Recovery**: Requires the exact user-chosen passphrase. Spendly does NOT store or escrow passphrases; losing the passphrase permanently prevents decrypting an encrypted `.spendlybackup` file.
- **Atomic Write & Safe Single-File Replacement**:
  - Backups write to a temporary `.tmp_<ts>` file with `flush: true`, atomically rename into place, and pass a post-write disk SHA-256 verification BEFORE any superseded previous backup file is removed.
- **Zero-Damage Restore Validation & Rollback**:
  - Every restore verifies container magic, size bounds (≤ 250 MB package, ≤ 1 MB manifest), outer SHA-256, AES-GCM authentication tag (if encrypted), inner SQLite SHA-256, SQLite 3 magic header, isolated `PRAGMA integrity_check == ok`, `PRAGMA foreign_key_check`, schema version compatibility, and all 12 core tables.
  - Before replacing `spendly.db`, Spendly creates a persistent local safety backup (`safety_backups/pre_restore_safety_<ts>.db`) and a `.rollback_tmp` guard that automatically restores the original live database if any write or post-restore check fails.

## Platform Storage Notes (Transparent Disclosure)
- **Windows 11**: Local SQLite database resides under `%APPDATA%\com.spendly\spendly\data\spendly.db` (standard user-profile OS permissions; BitLocker full-disk encryption recommended for at-rest OS-level protection). User-exported backups are saved wherever the user selects via the native Save As dialog.
- **Android 15+**: Local SQLite database resides in the OS-sandboxed internal app directory (`/data/user/0/com.spendly.spendly/databases/spendly.db`), protected by Android file-based encryption and app sandboxing. User-exported backups and PDFs use Android's native Storage Access Framework (SAF) with zero broad external storage permissions.
