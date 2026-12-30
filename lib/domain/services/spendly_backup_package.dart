import 'dart:convert';
import 'dart:typed_data';

import '../../core/app_version.dart';
import '../../core/security/backup_crypto_service.dart';
import '../../data/db/migrations.dart';

class BackupPackageException implements Exception {
  final String code;
  final String message;

  const BackupPackageException(this.code, this.message);

  @override
  String toString() => 'BackupPackageException($code): $message';
}

/// Platform-independent manifest stored inside every single-file `.spendlybackup` package.
class SpendlyBackupManifest {
  final String backupId;
  final int revisionNumber;
  final DateTime createdAtUtc;
  final String sourcePlatform; // 'windows' | 'android'
  final String appVersion;
  final int schemaVersion;
  final int formatVersion;
  final bool isEncrypted;
  final int payloadSizeBytes;
  final String payloadSha256;
  final String sqliteSha256;

  const SpendlyBackupManifest({
    required this.backupId,
    this.revisionNumber = 1,
    required this.createdAtUtc,
    required this.sourcePlatform,
    required this.appVersion,
    required this.schemaVersion,
    required this.formatVersion,
    required this.isEncrypted,
    required this.payloadSizeBytes,
    required this.payloadSha256,
    required this.sqliteSha256,
  });

  Map<String, dynamic> toJson() => {
        'backupId': backupId,
        'revisionNumber': revisionNumber,
        'createdAtUtc': createdAtUtc.toUtc().toIso8601String(),
        'sourcePlatform': sourcePlatform,
        'appVersion': appVersion,
        'schemaVersion': schemaVersion,
        'formatVersion': formatVersion,
        'isEncrypted': isEncrypted,
        'payloadSizeBytes': payloadSizeBytes,
        'payloadSha256': payloadSha256,
        'sqliteSha256': sqliteSha256,
      };

  factory SpendlyBackupManifest.fromJson(Map<String, dynamic> map) =>
      SpendlyBackupManifest(
        backupId: map['backupId'] as String,
        revisionNumber: (map['revisionNumber'] as int?) ?? 1,
        createdAtUtc: DateTime.parse(map['createdAtUtc'] as String).toUtc(),
        sourcePlatform: map['sourcePlatform'] as String,
        appVersion: map['appVersion'] as String,
        schemaVersion: map['schemaVersion'] as int,
        formatVersion: map['formatVersion'] as int,
        isEncrypted: map['isEncrypted'] as bool,
        payloadSizeBytes: map['payloadSizeBytes'] as int,
        payloadSha256: map['payloadSha256'] as String,
        sqliteSha256: map['sqliteSha256'] as String,
      );
}

class DecodedBackupPackage {
  final SpendlyBackupManifest manifest;
  final Uint8List payloadBytes;

  const DecodedBackupPackage({
    required this.manifest,
    required this.payloadBytes,
  });
}

/// Cross-platform single-file `.spendlybackup` binary container encoder & decoder.
///
/// Format Specification (v1, identical on Windows 11 & Android 15+):
/// - Bytes 0..7    : ASCII magic `"SPENDLYB"`
/// - Byte  8       : Format version (`1`)
/// - Bytes 9..12   : Manifest JSON byte length `L` (uint32 big-endian, max 1 MB)
/// - Bytes 13..13+L: UTF-8 JSON `SpendlyBackupManifest`
/// - Bytes 13+L..  : Payload (raw SQLite 3 bytes OR AES-256-GCM `SPBK` bytes)
class SpendlyBackupPackage {
  static const List<int> magicBytes = [
    0x53, 0x50, 0x45, 0x4E, 0x44, 0x4C, 0x59, 0x42, // "SPENDLYB"
  ];
  static const int currentFormatVersion = 1;
  static const String currentAppVersion = kAppVersion;
  static const int maxManifestBytes = 1024 * 1024; // 1 MB safety cap
  static const int maxPackageBytes = 250 * 1024 * 1024; // 250 MB safety cap

  /// Generates standardized date-time filename:
  /// `Spendly_Backup_2026-11-20_19-30-00.spendlybackup`
  static String formatFileName(DateTime localOrUtcTime, {int duplicateIndex = 0}) {
    final t = localOrUtcTime.toLocal();
    final stamp = '${t.year.toString().padLeft(4, '0')}-'
        '${t.month.toString().padLeft(2, '0')}-'
        '${t.day.toString().padLeft(2, '0')}_'
        '${t.hour.toString().padLeft(2, '0')}-'
        '${t.minute.toString().padLeft(2, '0')}-'
        '${t.second.toString().padLeft(2, '0')}';
    final suffix = duplicateIndex > 0 ? '_$duplicateIndex' : '';
    return 'Spendly_Backup_$stamp$suffix.spendlybackup';
  }

  /// Packages a verified SQLite snapshot into a single portable `.spendlybackup`
  /// container, optionally encrypted client-side with AES-256-GCM.
  static ({Uint8List bytes, SpendlyBackupManifest manifest}) encode({
    required Uint8List sqliteBytes,
    required String backupId,
    required String sourcePlatform,
    required int schemaVersion,
    int revisionNumber = 1,
    DateTime? createdAtUtc,
    String appVersion = currentAppVersion,
    String? encryptionPassphrase,
  }) {
    final isEncrypted =
        encryptionPassphrase != null && encryptionPassphrase.isNotEmpty;
    final sqliteSha = BackupCryptoService.sha256Hex(sqliteBytes);
    final payload = isEncrypted
        ? BackupCryptoService.encryptBytes(
            plaintext: sqliteBytes,
            passphrase: encryptionPassphrase,
          )
        : sqliteBytes;
    final payloadSha = BackupCryptoService.sha256Hex(payload);

    final manifest = SpendlyBackupManifest(
      backupId: backupId,
      revisionNumber: revisionNumber,
      createdAtUtc: (createdAtUtc ?? DateTime.now()).toUtc(),
      sourcePlatform: sourcePlatform,
      appVersion: appVersion,
      schemaVersion: schemaVersion,
      formatVersion: currentFormatVersion,
      isEncrypted: isEncrypted,
      payloadSizeBytes: payload.length,
      payloadSha256: payloadSha,
      sqliteSha256: sqliteSha,
    );

    final manifestBytes =
        Uint8List.fromList(utf8.encode(jsonEncode(manifest.toJson())));
    final lenBuf = ByteData(4)..setUint32(0, manifestBytes.length, Endian.big);

    final out = BytesBuilder(copy: false)
      ..add(magicBytes)
      ..addByte(currentFormatVersion)
      ..add(lenBuf.buffer.asUint8List())
      ..add(manifestBytes)
      ..add(payload);

    return (bytes: out.toBytes(), manifest: manifest);
  }

  /// Parses container header, enforces package bounds, checks format & schema
  /// compatibility, and verifies outer SHA-256 checksum BEFORE decryption or DB access.
  static DecodedBackupPackage decodeAndVerifyOuter(
    Uint8List containerBytes, {
    int maxSupportedSchemaVersion = SpendlyMigrations.currentVersion,
  }) {
    if (containerBytes.isEmpty) {
      throw const BackupPackageException(
        'empty_file',
        'Backup file is empty.',
      );
    }
    if (containerBytes.length > maxPackageBytes) {
      throw const BackupPackageException(
        'file_too_large',
        'Backup file exceeds the maximum safe package limit (250 MB).',
      );
    }
    if (containerBytes.length < 13) {
      throw const BackupPackageException(
        'corrupted_format',
        'Backup file is truncated or corrupted.',
      );
    }
    for (var i = 0; i < magicBytes.length; i++) {
      if (containerBytes[i] != magicBytes[i]) {
        throw const BackupPackageException(
          'invalid_magic',
          'File is not a valid .spendlybackup package.',
        );
      }
    }

    final formatVer = containerBytes[8];
    if (formatVer <= 0 || formatVer > currentFormatVersion) {
      throw BackupPackageException(
        'unsupported_format_version',
        'Backup format v$formatVer is newer than this Spendly version supports (v$currentFormatVersion). Please update Spendly first.',
      );
    }

    final lenData = ByteData.sublistView(containerBytes, 9, 13);
    final manifestLen = lenData.getUint32(0, Endian.big);
    final payloadOffset = 13 + manifestLen;
    if (manifestLen == 0 ||
        manifestLen > maxManifestBytes ||
        payloadOffset > containerBytes.length) {
      throw const BackupPackageException(
        'corrupted_manifest',
        'Backup manifest is missing or corrupted.',
      );
    }

    SpendlyBackupManifest manifest;
    try {
      final jsonStr = utf8.decode(containerBytes.sublist(13, payloadOffset));
      manifest = SpendlyBackupManifest.fromJson(
        jsonDecode(jsonStr) as Map<String, dynamic>,
      );
    } catch (e) {
      throw BackupPackageException(
        'corrupted_manifest',
        'Failed to parse backup manifest metadata: $e',
      );
    }

    if (manifest.schemaVersion <= 0 ||
        manifest.schemaVersion > maxSupportedSchemaVersion) {
      throw BackupPackageException(
        'unsupported_schema_version',
        'This backup uses database schema v${manifest.schemaVersion}, which is incompatible with this Spendly version (supports up to v$maxSupportedSchemaVersion). Update Spendly before restoring.',
      );
    }

    final payload = containerBytes.sublist(payloadOffset);
    if (payload.length != manifest.payloadSizeBytes) {
      throw const BackupPackageException(
        'checksum_mismatch',
        'Backup payload size does not match manifest metadata (truncated or modified file).',
      );
    }

    final actualPayloadSha = BackupCryptoService.sha256Hex(payload);
    if (actualPayloadSha != manifest.payloadSha256) {
      throw const BackupPackageException(
        'checksum_mismatch',
        'Backup SHA-256 checksum verification failed. File may be corrupted.',
      );
    }

    return DecodedBackupPackage(manifest: manifest, payloadBytes: payload);
  }

  /// Extracts plaintext SQLite bytes from a verified [DecodedBackupPackage],
  /// decrypting with AES-256-GCM if encrypted and verifying inner `sqliteSha256`.
  static Uint8List extractSqliteBytes(
    DecodedBackupPackage decoded, {
    String? passphrase,
  }) {
    Uint8List sqliteBytes;
    if (decoded.manifest.isEncrypted) {
      if (passphrase == null || passphrase.isEmpty) {
        throw const BackupPackageException(
          'passphrase_required',
          'This backup is password-protected. Please enter your backup password.',
        );
      }
      try {
        sqliteBytes = BackupCryptoService.decryptBytes(
          container: decoded.payloadBytes,
          passphrase: passphrase,
        );
      } on FormatException {
        throw const BackupPackageException(
          'incorrect_password',
          'Incorrect backup password or corrupted ciphertext. Your local database was not modified.',
        );
      }
    } else {
      sqliteBytes = decoded.payloadBytes;
    }

    final actualSqliteSha = BackupCryptoService.sha256Hex(sqliteBytes);
    if (actualSqliteSha != decoded.manifest.sqliteSha256) {
      throw const BackupPackageException(
        'checksum_mismatch',
        'Decrypted SQLite checksum mismatch. Restore aborted safely.',
      );
    }

    return sqliteBytes;
  }
}
