# Spendly Cross-Platform Portable Backup Format (`.spendlybackup` v1)

Spendly uses an open, self-contained, platform-neutral binary container format (`.spendlybackup`) so any backup created on **Windows 11** restores identically on **Android 15+** and vice versa, completely offline without any external cloud service.

---

## 1. Filename Convention

```text
Spendly_Backup_YYYY-MM-DD_HH-mm-ss.spendlybackup
```

- Uses local wall-clock date and time (`SpendlyBackupPackage.formatFileName`) so users can immediately see when the backup was compiled.
- When Spendly's **Single-File Auto-Update** mode is active, each edit compiles a fresh snapshot with an incremented `revisionNumber` and updated timestamp filename, then deletes the superseded `.spendlybackup` file after post-write SHA-256 verification succeeds.

---

## 2. Binary Container Layout (Big-Endian)

| Offset | Length | Field | Description |
|---|---|---|---|
| `0` | `8 bytes` | Magic + Format Version | `53 50 45 4E 42 4B 00 01` (`"SPENBK\x00\x01"`) |
| `8` | `4 bytes` | `manifestLength` (`uint32 BE`) | Byte length of UTF-8 JSON manifest (`1 .. 1,048,576`) |
| `12` | `manifestLength` | `manifestJson` | UTF-8 encoded JSON metadata object |
| `12 + manifestLength` | remaining | `payloadBytes` | Raw SQLite 3 database bytes (unencrypted) OR `SPBK` AES-256-GCM container (encrypted) |

### Safety Guards
- **Empty file guard**: Zero-byte files are rejected immediately (`BackupPackageException(code: 'empty_file')`).
- **Max manifest size**: `1,048,576 bytes` (1 MB).
- **Max package size**: `262,144,000 bytes` (250 MB).

---

## 3. Manifest JSON Schema (v1)

```json
{
  "formatVersion": 1,
  "backupId": "c81b6820-9045-4af0-80f4-3129a319820a",
  "revisionNumber": 3,
  "appVersion": "1.0.0+1",
  "schemaVersion": 1,
  "sourcePlatform": "windows",
  "createdAtUtc": "2026-11-20T13:30:15.000Z",
  "isEncrypted": true,
  "encryptionAlgorithm": "AES-256-GCM+PBKDF2-HMAC-SHA256-100000",
  "payloadSha256": "<hex SHA-256 of payloadBytes>",
  "sqliteSha256": "<hex SHA-256 of raw SQLite 3 database>",
  "sqliteSizeBytes": 135168
}
```

### Field Reference
- `formatVersion`: Container format version (`1`). Unknown future versions fail cleanly.
- `backupId`: Unique UUID v4 generated per snapshot.
- `revisionNumber`: Monotonically incrementing revision counter (`>= 1`) tracking single-file incremental updates.
- `appVersion`: Spendly build version string (`1.0.0+1`).
- `schemaVersion`: SQLite `PRAGMA user_version` (`1`). Restoring a backup from a newer schema version than the running app is blocked safely.
- `sourcePlatform`: Originating platform (`"windows"` or `"android"`).
- `createdAtUtc`: ISO-8601 UTC timestamp of snapshot creation.
- `isEncrypted`: `true` if `payloadBytes` is wrapped in `BackupCryptoService` (`SPBK` v1 container), `false` if raw SQLite 3.
- `payloadSha256`: SHA-256 digest of `payloadBytes` checked BEFORE decryption or SQLite inspection.
- `sqliteSha256` & `sqliteSizeBytes`: Plaintext SQLite 3 SHA-256 digest and byte size verified AFTER decryption (or immediately when unencrypted).

---

## 4. Optional Encryption Layer (`SPBK` v1)

When `isEncrypted == true`, `payloadBytes` is produced by `BackupCryptoService.encryptBytes`:

| Offset | Length | Field |
|---|---|---|
| `0` | `4 bytes` | `"SPBK"` (`0x53 0x50 0x42 0x4B`) |
| `4` | `1 byte` | Crypto format version (`0x01`) |
| `5` | `16 bytes` | Cryptographically random salt |
| `21` | `12 bytes` | Cryptographically random AES-GCM nonce |
| `33` | `16 bytes` | AES-256-GCM authentication tag (MAC) |
| `49` | variable | AES-256-GCM ciphertext of raw SQLite 3 bytes |

- **Key Derivation**: `PBKDF2-HMAC-SHA256`, `100,000` iterations, `256-bit` derived key.
- **Wrong Passphrase Behavior**: Authentication tag verification fails immediately before any SQLite file is written or opened; live database remains 100% untouched.

---

## 5. Compatibility & Validation Matrix

| Condition | Behavior |
|---|---|
| Windows backup → Android restore | Supported (standard & encrypted) |
| Android backup → Windows restore | Supported (standard & encrypted) |
| Legacy `.db` / `.spbk` backups | Backward-compatible via `BackupService.validateBackupFile` / `restoreBackupFile` |
| Tampered or truncated file | Rejected at outer `payloadSha256` check |
| Missing table / corrupt SQLite | Rejected in isolated temp DB check (`PRAGMA integrity_check`, `PRAGMA foreign_key_check`, 12-table check) |
| Newer schema version (`schemaVersion > currentVersion`) | Rejected safely with upgrade message |
