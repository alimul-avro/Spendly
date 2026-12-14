# Spendly Security & Privacy Architecture

## Privacy Guarantees
- **100% Local-First & Offline-Only**: Spendly operates completely offline with zero network calls. No user registration, login, Google OAuth, cloud storage, analytics telemetry, or advertising SDKs exist anywhere in the application.
- **Zero Network Permissions**: Android `AndroidManifest.xml` does **not** request `android.permission.INTERNET` and registers zero external OAuth redirect intent filters.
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
