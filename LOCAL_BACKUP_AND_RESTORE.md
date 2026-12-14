# Spendly — Local Backup & Cross-Platform Restore

Spendly is a **100% offline-first, local-first** personal finance application. Users own their financial database completely and can create, update, encrypt, transfer, and restore portable `.spendlybackup` files between **Windows 11** and **Android 15+** without Google Drive, Google OAuth, or an internet connection.

---

## 1. Key Capabilities

1. **Single-File Portable Format (`.spendlybackup`)**
   - Packages the entire consistent SQLite 3 database (all 12 tables: `accounts`, `categories`, `subcategories`, `transactions`, `budgets`, `savings_goals`, `goal_contributions`, `recurring_rules`, `exchange_rates`, `app_settings`, `import_history`, `backup_metadata`), manifest metadata, and SHA-256 integrity checksums into one portable binary file.
2. **User-Selected Save Location**
   - **Windows 11**: Native OS Save As dialog via `file_picker` (`FilePicker.saveFile`) — save to Documents, USB flash drive, external SSD, NAS, or any user folder.
   - **Android 15+**: Native Storage Access Framework (SAF) document picker (`FilePicker.saveFile` / `FilePicker.pickFiles` via `PlatformFile.readAsBytes()`) — save to Downloads, Documents, SD card, or local storage with zero legacy `READ_EXTERNAL_STORAGE` permissions.
3. **Single-File Auto-Incrementing Replacement (Default Mode)**
   - Once the user creates a local unencrypted `.spendlybackup` file (on Windows direct file path), Spendly links that single backup location and stores its `linked_backup_path`, `linked_backup_revision`, and `linked_backup_updated_at` in `app_settings`.
   - Whenever financial data is added, edited, or deleted (and `Auto-Update Single Backup` is enabled), Spendly automatically compiles the latest database snapshot into **one updated `.spendlybackup` file** with an incremented `revisionNumber` and fresh date-time filename (`Spendly_Backup_YYYY-MM-DD_HH-mm-ss.spendlybackup`), verifies its SHA-256 checksum on disk, and **safely replaces (deletes) the previous `.spendlybackup` file** so backups never pile up as dozens of separate files.
   - Users can also trigger **Update & Replace Single File Now** manually from **Data Management → Local Backup & Restore**.
4. **Optional AES-256-GCM Client-Side Encryption**
   - Users may optionally protect any `.spendlybackup` with a passphrase (`PBKDF2-HMAC-SHA256`, 100,000 iterations, random 16-byte salt, random 12-byte nonce, AES-256-GCM authenticated tag via `BackupCryptoService`).
   - Passphrases are never persisted to disk, logs, or settings. Encrypted backups require entering the passphrase explicitly during restore.

---

## 2. Backup Creation Pipeline (`BackupService`)

Every portable backup runs through deterministic, visible stages (`LocalBackupStage`):

1. `preparingDatabase`: Reads current settings and computes the next `revisionNumber`.
2. `creatingSnapshot`: Runs `PRAGMA wal_checkpoint(TRUNCATE);`, verifies `PRAGMA integrity_check == ok`, and reads a consistent SQLite 3 byte snapshot without mutating live financial records.
3. `packagingBackup` / `encrypting`: Encodes manifest JSON + optional AES-256-GCM encryption + outer/inner SHA-256 checksums into `.spendlybackup` container bytes.
4. `writingFile`: Writes atomically to a temporary `.tmp_<ts>` file with `flush: true`, then renames into place.
5. `verifyingBackup`: Re-reads the written file from disk and verifies the outer container SHA-256 matches the generated manifest BEFORE removing any replaced previous backup file.
6. `completed`: Records an audit entry in `backup_metadata` and updates `linked_backup_path` / `linked_backup_revision` / `linked_backup_updated_at`.

---

## 3. Safe Import & Cross-Platform Restore Pipeline

Restoring a `.spendlybackup` created on Windows onto Android (or vice versa) executes through `LocalRestoreStage`:

1. `readingFile`: Reads selected file bytes via `PlatformFile.readAsBytes()` (works uniformly for Windows paths and Android SAF `content://` URIs).
2. `validatingPackage`: Verifies container magic (`SPENBK\x00\x01`), format version (`1`), manifest JSON size cap (≤ 1 MB), package size cap (≤ 250 MB), and schema compatibility (`1 <= schemaVersion <= currentVersion`).
3. `verifyingChecksum`: Recomputes SHA-256 of the container payload and rejects any bit corruption or truncation.
4. `decrypting` (if encrypted): Prompts user for passphrase and authenticates AES-256-GCM tag; verifies inner plaintext SQLite SHA-256.
5. `validatingSqlite`: Writes decrypted SQLite bytes to an isolated temporary file (never touching live DB) and verifies:
   - SQLite 3 header (`SQLite format 3\0`)
   - `PRAGMA integrity_check == ok`
   - `PRAGMA user_version` compatibility
   - Presence of all 12 required Spendly tables
   - `PRAGMA foreign_key_check` (zero relational violations)
6. **Mandatory Confirmation Modal**: Displays backup metadata (file name, timestamp, revision number, source platform, schema version, encryption state, size) and requires explicit user confirmation with the warning:
   > *"Restoring this backup will replace your current Spendly financial data on this device. A local safety backup will be created before restoring."*
7. `creatingSafetyBackup`: Captures a consistent snapshot of the current live database into `safety_backups/pre_restore_safety_<timestamp>.db`.
8. `restoringDatabase`: Closes live SQLite handle, copies current DB to a `.rollback_tmp` guard, removes stale `-wal`/`-shm` sidecars, renames staged DB into live path, and runs post-restore `PRAGMA integrity_check`. If any step fails, the rollback guard automatically restores the original live database untouched.
9. `completed`: Reloads `spendlyDataProvider` and refreshes all screens (Dashboard, Transactions, Accounts, Categories, Budgets, Savings Goals, Overview, Settings).

---

## 4. Cross-Platform Transfer Workflow (Windows ↔ Android)

1. On **Windows 11**, open **Data Management → Local Backup & Restore** and click **Create Local Backup** (optionally enable encryption).
2. Copy the resulting `.spendlybackup` file to your **Android** device via USB cable, SD card, Quick Share / Nearby Share, or local file manager.
3. On **Android**, open **Data Management → Local Backup & Restore** and tap **Import & Restore Backup**.
4. Select the `.spendlybackup` file in Android's native picker, inspect the metadata, enter the passphrase (if encrypted), and confirm restore.
5. All accounts, transactions, categories, subcategories, budgets, savings goals, contributions, recurring rules, exchange rates, and app settings appear identically. The reverse flow (**Android → Windows 11**) works identically.
