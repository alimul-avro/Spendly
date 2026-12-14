import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../../core/security/backup_crypto_service.dart';
import '../../core/storage/single_file_replacer.dart';
import '../../data/db/app_database.dart';
import '../../data/db/migrations.dart';
import '../../data/repositories/spendly_repository.dart';
import '../models/models.dart';
import 'spendly_backup_package.dart';

enum LocalBackupStage {
  preparingDatabase,
  creatingSnapshot,
  packagingBackup,
  encrypting,
  writingFile,
  verifyingBackup,
  completed,
}

enum LocalRestoreStage {
  readingFile,
  validatingPackage,
  verifyingChecksum,
  decrypting,
  validatingSqlite,
  creatingSafetyBackup,
  restoringDatabase,
  completed,
}

class BackupValidationResult {
  final bool isValid;
  final bool isEncrypted;
  final int? schemaVersion;
  final String? errorMessage;

  const BackupValidationResult({
    required this.isValid,
    this.isEncrypted = false,
    this.schemaVersion,
    this.errorMessage,
  });
}

class PortableBackupResult {
  final String fileName;
  final String filePath;
  final int sizeBytes;
  final String sha256;
  final SpendlyBackupManifest manifest;
  final bool replacedExisting;
  final String? replacedPreviousFilePath;
  final String? warningMessage;

  const PortableBackupResult({
    required this.fileName,
    required this.filePath,
    required this.sizeBytes,
    required this.sha256,
    required this.manifest,
    this.replacedExisting = false,
    this.replacedPreviousFilePath,
    this.warningMessage,
  });
}

class InspectedPortableBackup {
  final String fileName;
  final int totalSizeBytes;
  final DecodedBackupPackage decoded;

  const InspectedPortableBackup({
    required this.fileName,
    required this.totalSizeBytes,
    required this.decoded,
  });
}

/// Complete offline-first portable single-file `.spendlybackup` & SQLite backup service.
///
/// Key guarantees:
/// - **Cross-platform single-file format**: `.spendlybackup` created on Windows 11
///   restores identically on Android 15+ and vice versa.
/// - **Auto-incrementing single backup file**: When linked to a destination folder/file,
///   new edits compile into ONE updated `.spendlybackup` file with an incremented
///   `revisionNumber` and fresh date-time filename (`Spendly_Backup_YYYY-MM-DD_HH-mm-ss.spendlybackup`),
///   safely replacing the previous backup file ONLY AFTER SHA-256 verification succeeds.
/// - **Optional AES-256-GCM client-side encryption** via `BackupCryptoService`.
/// - **Zero-damage safe restore**: Validates outer SHA-256, schema version, inner
///   SQLite SHA-256, `PRAGMA integrity_check`, `PRAGMA foreign_key_check`, and core tables;
///   creates a local safety backup first; swaps atomically with automatic rollback on failure.
class BackupService {
  final AppDatabase appDatabase;
  final SpendlyRepository repository;
  final SingleFileReplacer fileReplacer;
  final Uuid _uuid;
  final String Function() _platformProvider;

  BackupService({
    required this.appDatabase,
    required this.repository,
    this.fileReplacer = const SingleFileReplacer(),
    Uuid? uuid,
    String Function()? platformProvider,
  })  : _uuid = uuid ?? const Uuid(),
        _platformProvider = platformProvider ?? _defaultPlatformName;

  static String _defaultPlatformName() {
    if (Platform.isWindows) return 'windows';
    if (Platform.isAndroid) return 'android';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isLinux) return 'linux';
    return 'unknown';
  }

  static const List<int> _sqliteMagic = [
    0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66,
    0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00,
  ]; // "SQLite format 3\0"

  static const List<String> _requiredCoreTables = [
    'accounts',
    'categories',
    'subcategories',
    'transactions',
    'budgets',
    'savings_goals',
    'goal_contributions',
    'recurring_rules',
    'exchange_rates',
    'app_settings',
    'import_history',
    'backup_metadata',
  ];

  Future<Directory> resolveBackupDirectory() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'backups'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Creates a consistent raw SQLite 3 byte snapshot of the live database:
  /// 1. Checkpoints WAL frames cleanly.
  /// 2. Verifies live DB `PRAGMA integrity_check == ok`.
  /// 3. Reads exact database bytes and validates SQLite 3 magic header.
  Future<Uint8List> captureConsistentSqliteSnapshot() async {
    final db = await appDatabase.database;
    final dbPath = await appDatabase.resolveDbPath();
    if (appDatabase.inMemory) {
      throw StateError('Cannot capture a file snapshot of an in-memory database.');
    }

    try {
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {
      // Non-WAL rollback journal mode can safely ignore.
    }

    final healthy = await appDatabase.verifyIntegrity();
    if (!healthy) {
      throw StateError('Live SQLite database failed PRAGMA integrity_check.');
    }

    final rawBytes = await File(dbPath).readAsBytes();
    if (!_hasSqliteHeader(rawBytes)) {
      throw StateError('Live database failed SQLite header check.');
    }
    return rawBytes;
  }

  /// Builds a complete single-file `.spendlybackup` binary package in memory
  /// (ready for either direct disk write on Windows or SAF saveFile on Android).
  Future<({Uint8List bytes, SpendlyBackupManifest manifest, String suggestedFileName})>
      buildPortableBackupPackage({
    String? passphrase,
    int? revisionNumber,
    DateTime? timestamp,
    void Function(LocalBackupStage stage)? onStage,
  }) async {
    onStage?.call(LocalBackupStage.preparingDatabase);
    final settings = await repository.getSettings();
    final nextRev = revisionNumber ?? (settings.linkedBackupRevision + 1);

    onStage?.call(LocalBackupStage.creatingSnapshot);
    final sqliteBytes = await captureConsistentSqliteSnapshot();

    final isEncrypted = passphrase != null && passphrase.isNotEmpty;
    if (isEncrypted) {
      onStage?.call(LocalBackupStage.encrypting);
    } else {
      onStage?.call(LocalBackupStage.packagingBackup);
    }

    final now = timestamp ?? DateTime.now();
    final encoded = SpendlyBackupPackage.encode(
      sqliteBytes: sqliteBytes,
      backupId: _uuid.v4(),
      revisionNumber: nextRev,
      sourcePlatform: _platformProvider(),
      schemaVersion: SpendlyMigrations.currentVersion,
      createdAtUtc: now.toUtc(),
      encryptionPassphrase: passphrase,
    );

    final suggested = SpendlyBackupPackage.formatFileName(now);
    return (
      bytes: encoded.bytes,
      manifest: encoded.manifest,
      suggestedFileName: suggested,
    );
  }

  /// Writes a single-file `.spendlybackup` to [destinationFilePath] safely using
  /// [SingleFileReplacer] (temp staging, flush/close, pre-replace & post-replace
  /// SHA-256 verification, rollback guard so existing file is never deleted before
  /// replacement succeeds), optionally deletes [previousBackupPath] ONLY AFTER
  /// verification succeeds, and updates linked backup settings & metadata.
  Future<PortableBackupResult> savePortableBackupToPath({
    required String destinationFilePath,
    String? passphrase,
    String? previousBackupPath,
    bool linkAsPrimarySingleFileBackup = true,
    bool autoUpdateEnabled = true,
    DateTime? timestamp,
    ({Uint8List bytes, SpendlyBackupManifest manifest, String suggestedFileName})?
        prebuiltPackage,
    void Function(LocalBackupStage stage)? onStage,
  }) async {
    final pkg = prebuiltPackage ??
        await buildPortableBackupPackage(
          passphrase: passphrase,
          timestamp: timestamp,
          onStage: onStage,
        );

    onStage?.call(LocalBackupStage.writingFile);
    final expectedOuterSha = BackupCryptoService.sha256Hex(pkg.bytes);
    final replaceRes = await fileReplacer.replaceLocalFile(
      destinationPath: destinationFilePath,
      bytes: pkg.bytes,
      expectedSha256: expectedOuterSha,
      supersedePreviousPath: previousBackupPath,
    );

    // Double-check written container parses cleanly as a valid .spendlybackup
    onStage?.call(LocalBackupStage.verifyingBackup);
    final writtenBytes = await File(destinationFilePath).readAsBytes();
    final verified = SpendlyBackupPackage.decodeAndVerifyOuter(writtenBytes);
    if (verified.manifest.payloadSha256 != pkg.manifest.payloadSha256) {
      throw const FileReplaceException(
        FileReplaceErrorCode.verificationFailed,
        'Post-write backup verification failed manifest checksum check.',
      );
    }

    await _recordSuccessMetadataAndLink(
      fileName: replaceRes.fileName,
      destinationPathOrUri: replaceRes.destination,
      sizeBytes: replaceRes.sizeBytes,
      sha256: replaceRes.sha256,
      manifest: pkg.manifest,
      linkAsPrimarySingleFileBackup: linkAsPrimarySingleFileBackup,
      autoUpdateEnabled: autoUpdateEnabled,
    );

    onStage?.call(LocalBackupStage.completed);
    return PortableBackupResult(
      fileName: replaceRes.fileName,
      filePath: replaceRes.destination,
      sizeBytes: replaceRes.sizeBytes,
      sha256: replaceRes.sha256,
      manifest: pkg.manifest,
      replacedExisting: replaceRes.replacedExisting,
      replacedPreviousFilePath: replaceRes.supersededFilePath,
      warningMessage: replaceRes.supersededDeleteWarning,
    );
  }

  /// Creates and verifies a new `.spendlybackup` via Android SAF `ACTION_CREATE_DOCUMENT`,
  /// acquiring persistable read/write permission so subsequent single-file updates
  /// can replace the exact chosen document URI directly.
  /// Returns null if the user cancels the SAF picker.
  Future<PortableBackupResult?> createAndroidSafPortableBackup({
    String? passphrase,
    bool linkAsPrimarySingleFileBackup = true,
    bool autoUpdateEnabled = true,
    DateTime? timestamp,
    void Function(LocalBackupStage stage)? onStage,
  }) async {
    final pkg = await buildPortableBackupPackage(
      passphrase: passphrase,
      timestamp: timestamp,
      onStage: onStage,
    );

    onStage?.call(LocalBackupStage.writingFile);
    final expectedOuterSha = BackupCryptoService.sha256Hex(pkg.bytes);
    final safRes = await fileReplacer.createAndroidSafDocument(
      suggestedFileName: pkg.suggestedFileName,
      bytes: pkg.bytes,
      expectedSha256: expectedOuterSha,
    );
    if (safRes == null) {
      return null; // User cancelled safely
    }

    onStage?.call(LocalBackupStage.verifyingBackup);
    await _recordSuccessMetadataAndLink(
      fileName: safRes.fileName,
      destinationPathOrUri: safRes.destination,
      sizeBytes: safRes.sizeBytes,
      sha256: safRes.sha256,
      manifest: pkg.manifest,
      linkAsPrimarySingleFileBackup: linkAsPrimarySingleFileBackup,
      autoUpdateEnabled: autoUpdateEnabled,
    );

    onStage?.call(LocalBackupStage.completed);
    return PortableBackupResult(
      fileName: safRes.fileName,
      filePath: safRes.destination,
      sizeBytes: safRes.sizeBytes,
      sha256: safRes.sha256,
      manifest: pkg.manifest,
      replacedExisting: false,
    );
  }

  /// Replaces an existing user-selected backup file (either a Windows/desktop path
  /// or an Android SAF `content://` URI) in place with a freshly compiled, verified
  /// `.spendlybackup` snapshot.
  Future<PortableBackupResult> replaceExistingBackupDestination({
    required String destinationPathOrUri,
    String? passphrase,
    bool linkAsPrimarySingleFileBackup = true,
    bool autoUpdateEnabled = true,
    DateTime? timestamp,
    void Function(LocalBackupStage stage)? onStage,
  }) async {
    if (!SingleFileReplacer.isContentUri(destinationPathOrUri)) {
      return savePortableBackupToPath(
        destinationFilePath: destinationPathOrUri,
        passphrase: passphrase,
        linkAsPrimarySingleFileBackup: linkAsPrimarySingleFileBackup,
        autoUpdateEnabled: autoUpdateEnabled,
        timestamp: timestamp,
        onStage: onStage,
      );
    }

    final pkg = await buildPortableBackupPackage(
      passphrase: passphrase,
      timestamp: timestamp,
      onStage: onStage,
    );

    onStage?.call(LocalBackupStage.writingFile);
    final expectedOuterSha = BackupCryptoService.sha256Hex(pkg.bytes);
    final safRes = await fileReplacer.replaceAndroidSafUri(
      contentUri: destinationPathOrUri,
      bytes: pkg.bytes,
      expectedSha256: expectedOuterSha,
    );

    onStage?.call(LocalBackupStage.verifyingBackup);
    await _recordSuccessMetadataAndLink(
      fileName: safRes.fileName,
      destinationPathOrUri: safRes.destination,
      sizeBytes: safRes.sizeBytes,
      sha256: safRes.sha256,
      manifest: pkg.manifest,
      linkAsPrimarySingleFileBackup: linkAsPrimarySingleFileBackup,
      autoUpdateEnabled: autoUpdateEnabled,
    );

    onStage?.call(LocalBackupStage.completed);
    return PortableBackupResult(
      fileName: safRes.fileName,
      filePath: safRes.destination,
      sizeBytes: safRes.sizeBytes,
      sha256: safRes.sha256,
      manifest: pkg.manifest,
      replacedExisting: true,
    );
  }

  /// Auto-increments and replaces the user's single linked `.spendlybackup` file:
  /// - On Windows/Desktop: compiles a fresh timestamped `.spendlybackup` in the same
  ///   folder via rollback-protected [SingleFileReplacer], verifies SHA-256 on disk,
  ///   and removes the superseded old file ONLY after verification succeeds.
  /// - On Android SAF (`content://`): overwrites the linked SAF document URI directly
  ///   with read-back SHA-256 verification.
  /// Returns null cleanly if no linked backup is configured.
  Future<PortableBackupResult?> updateLinkedSingleFileBackup({
    String? passphrase,
    DateTime? timestamp,
    void Function(LocalBackupStage stage)? onStage,
  }) async {
    final settings = await repository.getSettings();
    final oldPathOrUri = settings.linkedBackupPath;
    if (oldPathOrUri == null || oldPathOrUri.trim().isEmpty) return null;

    final now = timestamp ?? DateTime.now();

    if (SingleFileReplacer.isContentUri(oldPathOrUri)) {
      return replaceExistingBackupDestination(
        destinationPathOrUri: oldPathOrUri,
        passphrase: passphrase,
        linkAsPrimarySingleFileBackup: true,
        autoUpdateEnabled: settings.linkedBackupAutoUpdate,
        timestamp: now,
        onStage: onStage,
      );
    }

    final folder = p.dirname(oldPathOrUri);
    final freshName = SpendlyBackupPackage.formatFileName(now);
    final nextPath = p.join(folder, freshName);

    return savePortableBackupToPath(
      destinationFilePath: nextPath,
      passphrase: passphrase,
      previousBackupPath: oldPathOrUri,
      linkAsPrimarySingleFileBackup: true,
      autoUpdateEnabled: settings.linkedBackupAutoUpdate,
      timestamp: now,
      onStage: onStage,
    );
  }

  Future<void> _recordSuccessMetadataAndLink({
    required String fileName,
    required String destinationPathOrUri,
    required int sizeBytes,
    required String sha256,
    required SpendlyBackupManifest manifest,
    required bool linkAsPrimarySingleFileBackup,
    required bool autoUpdateEnabled,
  }) async {
    await repository.recordBackupMetadata(
      BackupMetadataRecord(
        id: manifest.backupId,
        fileName: fileName,
        filePath: destinationPathOrUri,
        schemaVersion: manifest.schemaVersion,
        sizeBytes: sizeBytes,
        checksumSha256: sha256,
        isEncrypted: manifest.isEncrypted,
        createdAt: manifest.createdAtUtc.toLocal(),
      ),
    );

    if (linkAsPrimarySingleFileBackup) {
      final settings = await repository.getSettings();
      await repository.saveSettings(
        settings.copyWith(
          linkedBackupPath: destinationPathOrUri,
          // Encrypted backups require explicit password, so auto-update only stays on for unencrypted single-file mode
          linkedBackupAutoUpdate: !manifest.isEncrypted && autoUpdateEnabled,
          linkedBackupRevision: manifest.revisionNumber,
          linkedBackupUpdatedAt: manifest.createdAtUtc.toLocal(),
        ),
      );
    }
  }

  /// Inspects and validates the outer container of a `.spendlybackup` byte buffer
  /// BEFORE asking for a password or showing the restore confirmation dialog.
  InspectedPortableBackup inspectPortableBackupBytes({
    required Uint8List bytes,
    required String fileName,
  }) {
    final decoded = SpendlyBackupPackage.decodeAndVerifyOuter(bytes);
    return InspectedPortableBackup(
      fileName: fileName,
      totalSizeBytes: bytes.length,
      decoded: decoded,
    );
  }

  /// Validates raw SQLite bytes in an isolated temporary file without touching
  /// the live database:
  /// - SQLite 3 magic header
  /// - `PRAGMA integrity_check == ok`
  /// - `PRAGMA foreign_key_check` (zero broken relationships)
  /// - Schema version compatibility (`1 <= user_version <= currentVersion`)
  /// - Presence of all 12 core Spendly tables
  Future<BackupValidationResult> validateRawSqliteBytes(
    Uint8List sqliteBytes, {
    bool isEncryptedSource = false,
  }) async {
    if (!_hasSqliteHeader(sqliteBytes)) {
      return BackupValidationResult(
        isValid: false,
        isEncrypted: isEncryptedSource,
        errorMessage: 'Payload is not a valid SQLite 3 database.',
      );
    }

    final tempDir = Directory.systemTemp.createTempSync('spendly_verify_');
    final tempDbPath = p.join(tempDir.path, 'verify.db');
    try {
      await File(tempDbPath).writeAsBytes(sqliteBytes, flush: true);
      final bool useFfi =
          Platform.isWindows || Platform.isLinux || Platform.isMacOS;
      final Database testDb;
      if (useFfi) {
        AppDatabase.ensureFfiInitialized();
        testDb = await databaseFactoryFfi.openDatabase(
          tempDbPath,
          options: OpenDatabaseOptions(readOnly: true),
        );
      } else {
        testDb = await sqflite.openReadOnlyDatabase(tempDbPath);
      }
      try {
        final integrity = await testDb.rawQuery('PRAGMA integrity_check;');
        final status = integrity.first.values.first?.toString().toLowerCase();
        if (status != 'ok') {
          return BackupValidationResult(
            isValid: false,
            isEncrypted: isEncryptedSource,
            errorMessage: 'SQLite integrity_check failed: $status',
          );
        }

        final verRows = await testDb.rawQuery('PRAGMA user_version;');
        final schemaVer = (verRows.first.values.first as int?) ?? 0;
        if (schemaVer <= 0 || schemaVer > SpendlyMigrations.currentVersion) {
          return BackupValidationResult(
            isValid: false,
            isEncrypted: isEncryptedSource,
            schemaVersion: schemaVer,
            errorMessage:
                'Unsupported backup schema version ($schemaVer). Current app supports up to v${SpendlyMigrations.currentVersion}.',
          );
        }

        final tableRows = await testDb.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table';",
        );
        final existingTables =
            tableRows.map((r) => (r['name'] as String?) ?? '').toSet();
        final missing = _requiredCoreTables
            .where((t) => !existingTables.contains(t))
            .toList();
        if (missing.isNotEmpty) {
          return BackupValidationResult(
            isValid: false,
            isEncrypted: isEncryptedSource,
            errorMessage:
                'Backup database is missing required tables: ${missing.join(', ')}.',
          );
        }

        // Validate relational integrity (foreign keys)
        final fkViolations = await testDb.rawQuery('PRAGMA foreign_key_check;');
        if (fkViolations.isNotEmpty) {
          return BackupValidationResult(
            isValid: false,
            isEncrypted: isEncryptedSource,
            errorMessage:
                'Backup database has ${fkViolations.length} foreign-key integrity violation(s).',
          );
        }

        return BackupValidationResult(
          isValid: true,
          isEncrypted: isEncryptedSource,
          schemaVersion: schemaVer,
        );
      } finally {
        await testDb.close();
      }
    } catch (e) {
      return BackupValidationResult(
        isValid: false,
        isEncrypted: isEncryptedSource,
        errorMessage: 'Validation error: $e',
      );
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  }

  /// Full safe restore pipeline from verified `.spendlybackup` bytes:
  /// decrypts if needed -> verifies inner SQLite checksum -> validates SQLite
  /// integrity & foreign keys -> saves safety backup -> atomically replaces DB
  /// with rollback protection!
  Future<String?> restorePortableBackupBytes({
    required Uint8List containerBytes,
    required String fileName,
    String? passphrase,
    void Function(LocalRestoreStage stage)? onStage,
  }) async {
    onStage?.call(LocalRestoreStage.validatingPackage);
    final decoded = SpendlyBackupPackage.decodeAndVerifyOuter(containerBytes);

    onStage?.call(LocalRestoreStage.verifyingChecksum);
    if (decoded.manifest.isEncrypted) {
      onStage?.call(LocalRestoreStage.decrypting);
    }
    final sqliteBytes = SpendlyBackupPackage.extractSqliteBytes(
      decoded,
      passphrase: passphrase,
    );

    onStage?.call(LocalRestoreStage.validatingSqlite);
    final validation = await validateRawSqliteBytes(
      sqliteBytes,
      isEncryptedSource: decoded.manifest.isEncrypted,
    );
    if (!validation.isValid) {
      throw StateError(validation.errorMessage ?? 'Invalid backup database.');
    }

    onStage?.call(LocalRestoreStage.creatingSafetyBackup);
    onStage?.call(LocalRestoreStage.restoringDatabase);
    final safetyPath = await restoreValidatedSqliteBytes(sqliteBytes);
    onStage?.call(LocalRestoreStage.completed);
    return safetyPath;
  }

  /// Safely replaces the live database with pre-validated [sqliteBytes],
  /// creating a local safety backup first and rolling back automatically on error.
  Future<String?> restoreValidatedSqliteBytes(
    Uint8List sqliteBytes, {
    String? safetyBackupDirectoryPath,
  }) async {
    final check = await validateRawSqliteBytes(sqliteBytes);
    if (!check.isValid) {
      throw StateError(check.errorMessage ?? 'Invalid SQLite payload.');
    }

    final livePath = await appDatabase.resolveDbPath();
    final rollbackPath = '$livePath.rollback_tmp';
    final stagedPath = '$livePath.staged_tmp';

    String? safetyBackupPath;
    try {
      if (await File(livePath).exists()) {
        final safeDir = safetyBackupDirectoryPath ??
            p.join(p.dirname(livePath), 'safety_backups');
        final dir = Directory(safeDir);
        if (!await dir.exists()) await dir.create(recursive: true);
        final ts = DateTime.now().millisecondsSinceEpoch;
        safetyBackupPath = p.join(dir.path, 'pre_restore_safety_$ts.db');
        final liveSnap = await captureConsistentSqliteSnapshot();
        await File(safetyBackupPath).writeAsBytes(liveSnap, flush: true);
      }
    } catch (_) {
      // Proceed with atomic rollback copy even if optional archive copy fails.
    }

    await appDatabase.close();

    try {
      await File(stagedPath).writeAsBytes(sqliteBytes, flush: true);
      if (await File(livePath).exists()) {
        await File(livePath).copy(rollbackPath);
      }
      for (final suffix in ['-wal', '-shm']) {
        final f = File('$livePath$suffix');
        if (await f.exists()) await f.delete();
      }
      await File(stagedPath).rename(livePath);

      final ok = await appDatabase.verifyIntegrity();
      if (!ok) {
        throw StateError('Restored database failed post-restore integrity check.');
      }
      if (await File(rollbackPath).exists()) {
        await File(rollbackPath).delete();
      }
      return safetyBackupPath;
    } catch (e) {
      await appDatabase.close();
      if (await File(rollbackPath).exists()) {
        await File(rollbackPath).rename(livePath);
      }
      if (await File(stagedPath).exists()) {
        await File(stagedPath).delete();
      }
      rethrow;
    }
  }

  /// Legacy compatibility helper preserved for existing local `.db`/`.spbk` tests.
  Future<BackupMetadataRecord> createBackup({
    String? destinationDirectoryPath,
    String? passphrase,
  }) async {
    final rawBytes = await captureConsistentSqliteSnapshot();
    final isEncrypted = passphrase != null && passphrase.isNotEmpty;
    final outputBytes = isEncrypted
        ? BackupCryptoService.encryptBytes(
            plaintext: rawBytes,
            passphrase: passphrase,
          )
        : rawBytes;

    final checksum = BackupCryptoService.sha256Hex(outputBytes);
    final dirPath =
        destinationDirectoryPath ?? (await resolveBackupDirectory()).path;
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    final ext = isEncrypted ? 'spbk' : 'db';
    final fileName = 'spendly_backup_$stamp.$ext';
    final targetPath = p.join(dirPath, fileName);
    final tmpPath = '$targetPath.tmp';

    await File(tmpPath).writeAsBytes(outputBytes, flush: true);
    await File(tmpPath).rename(targetPath);

    final record = BackupMetadataRecord(
      id: _uuid.v4(),
      fileName: fileName,
      filePath: targetPath,
      schemaVersion: SpendlyMigrations.currentVersion,
      sizeBytes: outputBytes.length,
      checksumSha256: checksum,
      isEncrypted: isEncrypted,
      createdAt: now,
    );
    await repository.recordBackupMetadata(record);
    return record;
  }

  Future<BackupValidationResult> validateBackupFile({
    required String filePath,
    String? passphrase,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return const BackupValidationResult(
        isValid: false,
        errorMessage: 'Backup file does not exist.',
      );
    }

    final bytes = await file.readAsBytes();
    // Support `.spendlybackup` transparently as well as legacy `.db`/`.spbk`
    if (bytes.length >= 8 &&
        bytes[0] == 0x53 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x45 &&
        bytes[3] == 0x4E) {
      try {
        final decoded = SpendlyBackupPackage.decodeAndVerifyOuter(bytes);
        final sqlite = SpendlyBackupPackage.extractSqliteBytes(
          decoded,
          passphrase: passphrase,
        );
        return await validateRawSqliteBytes(
          sqlite,
          isEncryptedSource: decoded.manifest.isEncrypted,
        );
      } catch (e) {
        return BackupValidationResult(
          isValid: false,
          isEncrypted: true,
          errorMessage: e.toString(),
        );
      }
    }

    final isEnc = BackupCryptoService.isEncryptedContainer(bytes);
    Uint8List sqliteBytes;

    if (isEnc) {
      if (passphrase == null || passphrase.isEmpty) {
        return const BackupValidationResult(
          isValid: false,
          isEncrypted: true,
          errorMessage: 'Passphrase required to unlock encrypted backup.',
        );
      }
      try {
        sqliteBytes = BackupCryptoService.decryptBytes(
          container: bytes,
          passphrase: passphrase,
        );
      } catch (e) {
        return BackupValidationResult(
          isValid: false,
          isEncrypted: true,
          errorMessage: e.toString(),
        );
      }
    } else {
      sqliteBytes = bytes;
    }

    return validateRawSqliteBytes(sqliteBytes, isEncryptedSource: isEnc);
  }

  Future<void> restoreBackupFile({
    required String filePath,
    String? passphrase,
  }) async {
    final bytes = await File(filePath).readAsBytes();
    if (bytes.length >= 8 &&
        bytes[0] == 0x53 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x45 &&
        bytes[3] == 0x4E) {
      await restorePortableBackupBytes(
        containerBytes: bytes,
        fileName: p.basename(filePath),
        passphrase: passphrase,
      );
      return;
    }

    final validation = await validateBackupFile(
      filePath: filePath,
      passphrase: passphrase,
    );
    if (!validation.isValid) {
      throw StateError(validation.errorMessage ?? 'Invalid backup file.');
    }

    final sqliteBytes = validation.isEncrypted
        ? BackupCryptoService.decryptBytes(
            container: bytes,
            passphrase: passphrase!,
          )
        : bytes;

    await restoreValidatedSqliteBytes(sqliteBytes);
  }

  bool _hasSqliteHeader(Uint8List bytes) {
    if (bytes.length < _sqliteMagic.length) return false;
    for (var i = 0; i < _sqliteMagic.length; i++) {
      if (bytes[i] != _sqliteMagic[i]) return false;
    }
    return true;
  }
}
