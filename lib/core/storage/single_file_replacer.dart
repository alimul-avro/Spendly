import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../security/backup_crypto_service.dart';

enum FileReplaceErrorCode {
  invalidSource,
  cancelled,
  permissionDenied,
  fileLocked,
  providerReadOnly,
  verificationFailed,
  ioFailure,
}

class FileReplaceException implements Exception {
  final FileReplaceErrorCode code;
  final String message;

  const FileReplaceException(this.code, this.message);

  @override
  String toString() => 'FileReplaceException(${code.name}): $message';
}

class FileReplaceResult {
  final String destination;
  final String fileName;
  final int sizeBytes;
  final String sha256;
  final bool replacedExisting;
  final bool isContentUri;
  final String? supersededFilePath;
  final String? supersededDeleteWarning;

  const FileReplaceResult({
    required this.destination,
    required this.fileName,
    required this.sizeBytes,
    required this.sha256,
    required this.replacedExisting,
    this.isContentUri = false,
    this.supersededFilePath,
    this.supersededDeleteWarning,
  });
}

class SafDocumentInfo {
  final String uri;
  final String displayName;
  final int sizeBytes;
  final Uint8List? bytes;

  const SafDocumentInfo({
    required this.uri,
    required this.displayName,
    required this.sizeBytes,
    this.bytes,
  });
}

/// Platform abstraction for Android Storage Access Framework (SAF) `content://`
/// document read, create, and in-place overwrite operations.
abstract class AndroidSafFileBridge {
  Future<SafDocumentInfo?> pickExistingDocument({
    String mimeType = '*/*',
  });

  Future<FileReplaceResult?> createDocumentAndWrite({
    required String suggestedFileName,
    required Uint8List bytes,
    required String expectedSha256,
    String mimeType = 'application/octet-stream',
  });

  Future<FileReplaceResult> overwriteDocumentUri({
    required String contentUri,
    required Uint8List bytes,
    required String expectedSha256,
  });

  Future<SafDocumentInfo> readDocumentUri(String contentUri);
}

/// Default Android SAF MethodChannel implementation backed by `MainActivity.kt`.
class MethodChannelAndroidSafBridge implements AndroidSafFileBridge {
  static const MethodChannel _channel =
      MethodChannel('com.spendly.spendly/saf_file_ops');

  const MethodChannelAndroidSafBridge();

  @override
  Future<SafDocumentInfo?> pickExistingDocument({
    String mimeType = '*/*',
  }) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'pickExistingDocument',
        {'mimeType': mimeType},
      );
      if (res == null) return null;
      return SafDocumentInfo(
        uri: res['uri'] as String,
        displayName: (res['displayName'] as String?) ?? 'backup.spendlybackup',
        sizeBytes: (res['sizeBytes'] as int?) ?? 0,
        bytes: res['bytes'] as Uint8List?,
      );
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  @override
  Future<FileReplaceResult?> createDocumentAndWrite({
    required String suggestedFileName,
    required Uint8List bytes,
    required String expectedSha256,
    String mimeType = 'application/octet-stream',
  }) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'createDocumentAndWrite',
        {
          'fileName': suggestedFileName,
          'mimeType': mimeType,
          'bytes': bytes,
          'expectedSha256': expectedSha256,
        },
      );
      if (res == null) return null;
      final verifiedSha = (res['sha256'] as String?) ?? '';
      final verifiedSize = (res['sizeBytes'] as int?) ?? 0;
      if (verifiedSize != bytes.length ||
          verifiedSha.toLowerCase() != expectedSha256.toLowerCase()) {
        throw const FileReplaceException(
          FileReplaceErrorCode.verificationFailed,
          'Android SAF write verification failed: checksum or size mismatch.',
        );
      }
      return FileReplaceResult(
        destination: res['uri'] as String,
        fileName: (res['displayName'] as String?) ?? suggestedFileName,
        sizeBytes: verifiedSize,
        sha256: verifiedSha,
        replacedExisting: false,
        isContentUri: true,
      );
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  @override
  Future<FileReplaceResult> overwriteDocumentUri({
    required String contentUri,
    required Uint8List bytes,
    required String expectedSha256,
  }) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'overwriteDocumentUri',
        {
          'uri': contentUri,
          'bytes': bytes,
          'expectedSha256': expectedSha256,
        },
      );
      if (res == null) {
        throw const FileReplaceException(
          FileReplaceErrorCode.ioFailure,
          'Android SAF returned empty response during overwrite.',
        );
      }
      final verifiedSha = (res['sha256'] as String?) ?? '';
      final verifiedSize = (res['sizeBytes'] as int?) ?? 0;
      if (verifiedSize != bytes.length ||
          verifiedSha.toLowerCase() != expectedSha256.toLowerCase()) {
        throw const FileReplaceException(
          FileReplaceErrorCode.verificationFailed,
          'Post-write SAF read-back verification failed: file bytes do not match.',
        );
      }
      return FileReplaceResult(
        destination: res['uri'] as String,
        fileName: (res['displayName'] as String?) ?? 'backup.spendlybackup',
        sizeBytes: verifiedSize,
        sha256: verifiedSha,
        replacedExisting: true,
        isContentUri: true,
      );
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  @override
  Future<SafDocumentInfo> readDocumentUri(String contentUri) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'readDocumentUri',
        {'uri': contentUri},
      );
      if (res == null) {
        throw const FileReplaceException(
          FileReplaceErrorCode.invalidSource,
          'Could not read document from Android SAF URI.',
        );
      }
      return SafDocumentInfo(
        uri: res['uri'] as String,
        displayName: (res['displayName'] as String?) ?? 'backup.spendlybackup',
        sizeBytes: (res['sizeBytes'] as int?) ?? 0,
        bytes: res['bytes'] as Uint8List?,
      );
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    }
  }

  FileReplaceException _mapPlatformException(PlatformException e) {
    switch (e.code) {
      case 'PROVIDER_READ_ONLY':
        return FileReplaceException(
          FileReplaceErrorCode.providerReadOnly,
          e.message ??
              'This storage provider does not allow direct overwrite. Please export as a new copy.',
        );
      case 'PERMISSION_DENIED':
        return FileReplaceException(
          FileReplaceErrorCode.permissionDenied,
          e.message ??
              'Write permission for this document expired or was denied by Android.',
        );
      case 'VERIFICATION_FAILED':
        return FileReplaceException(
          FileReplaceErrorCode.verificationFailed,
          e.message ?? 'Document verification failed after writing.',
        );
      case 'INVALID_SOURCE':
        return FileReplaceException(
          FileReplaceErrorCode.invalidSource,
          e.message ?? 'Selected document is missing or empty.',
        );
      default:
        return FileReplaceException(
          FileReplaceErrorCode.ioFailure,
          e.message ?? 'Android SAF file operation failed (${e.code}).',
        );
    }
  }
}

/// Universal, rollback-protected single-file write/update/replace service.
///
/// Guarantees:
/// - Never deletes or truncates an existing destination before a staged replacement
///   has been written, flushed, closed, and verified by exact byte length & SHA-256.
/// - Preserves original file via rollback backup if replacement fails (e.g. file lock,
///   permission error, disk full).
/// - Cleans up abandoned `.spendly_tmp_*` temporary files safely.
/// - Works across Windows native file paths and Android SAF `content://` URIs.
class SingleFileReplacer {
  final AndroidSafFileBridge safBridge;
  static final Random _rand = Random.secure();

  const SingleFileReplacer({
    this.safBridge = const MethodChannelAndroidSafBridge(),
  });

  static bool isContentUri(String pathOrUri) =>
      pathOrUri.trim().toLowerCase().startsWith('content://');

  /// Validates [sourceFilePath], reads its bytes, and safely replaces [destinationPath].
  Future<FileReplaceResult> replaceLocalFileFromSource({
    required String sourceFilePath,
    required String destinationPath,
    String? supersedePreviousPath,
  }) async {
    final srcFile = File(sourceFilePath);
    if (!await srcFile.exists()) {
      throw FileReplaceException(
        FileReplaceErrorCode.invalidSource,
        'Source file does not exist: $sourceFilePath',
      );
    }
    final stat = await srcFile.stat();
    if (stat.type != FileSystemEntityType.file) {
      throw FileReplaceException(
        FileReplaceErrorCode.invalidSource,
        'Selected source is not a regular file: $sourceFilePath',
      );
    }
    if (stat.size <= 0) {
      throw const FileReplaceException(
        FileReplaceErrorCode.invalidSource,
        'Selected source file is empty (0 bytes) and cannot replace the destination.',
      );
    }

    Uint8List bytes;
    try {
      bytes = await srcFile.readAsBytes();
    } on FileSystemException catch (e) {
      throw _classifyFsError(e, context: 'reading source file');
    }

    return replaceLocalFile(
      destinationPath: destinationPath,
      bytes: bytes,
      supersedePreviousPath: supersedePreviousPath,
    );
  }

  /// Safely writes or replaces a local filesystem file at [destinationPath] using:
  /// 1. Source non-empty validation + SHA-256 digest computation.
  /// 2. Temp file staging in destination directory (`writeFrom` + `flush` + `close`).
  /// 3. Pre-replacement verification of staged temp file (size + SHA-256).
  /// 4. Rollback-protected swap: existing destination is renamed to a rollback backup
  ///    (never deleted upfront), staged file is moved into place, and rollback restores
  ///    the original automatically on any failure.
  /// 5. Post-replacement verification of final destination (exists + size + SHA-256).
  /// 6. Cleanup of rollback backup & optional superseded previous file ONLY after step 5.
  Future<FileReplaceResult> replaceLocalFile({
    required String destinationPath,
    required Uint8List bytes,
    String? expectedSha256,
    String? supersedePreviousPath,
  }) async {
    if (destinationPath.trim().isEmpty) {
      throw const FileReplaceException(
        FileReplaceErrorCode.invalidSource,
        'Destination path cannot be empty.',
      );
    }
    if (bytes.isEmpty) {
      throw const FileReplaceException(
        FileReplaceErrorCode.invalidSource,
        'Cannot write an empty (0-byte) replacement file.',
      );
    }

    final expectedHash =
        (expectedSha256 ?? BackupCryptoService.sha256Hex(bytes)).toLowerCase();
    final targetFile = File(destinationPath);
    final parentDir = targetFile.parent;

    try {
      if (!await parentDir.exists()) {
        await parentDir.create(recursive: true);
      }
    } on FileSystemException catch (e) {
      throw _classifyFsError(e, context: 'creating destination directory');
    }

    final nonce =
        '${DateTime.now().microsecondsSinceEpoch}_${_rand.nextInt(1 << 20)}';
    final tmpPath = '$destinationPath.spendly_tmp_$nonce';
    final origBackupPath = '$destinationPath.spendly_orig_$nonce';

    final tmpFile = File(tmpPath);
    final origBackupFile = File(origBackupPath);
    var movedOriginalToBackup = false;
    var destinationExisted = false;

    try {
      // 1. Stage replacement to temp file in same directory, flush & close explicitly
      RandomAccessFile? raf;
      try {
        raf = await tmpFile.open(mode: FileMode.writeOnly);
        await raf.writeFrom(bytes);
        await raf.flush();
      } on FileSystemException catch (e) {
        throw _classifyFsError(e, context: 'writing staged temporary file');
      } finally {
        await raf?.close();
      }

      // 2. Verify staged temp file size & SHA-256 BEFORE touching destination
      if (!await tmpFile.exists()) {
        throw const FileReplaceException(
          FileReplaceErrorCode.verificationFailed,
          'Staged temporary file disappeared before replacement.',
        );
      }
      final stagedBytes = await tmpFile.readAsBytes();
      final stagedHash = BackupCryptoService.sha256Hex(stagedBytes);
      if (stagedBytes.length != bytes.length || stagedHash != expectedHash) {
        throw const FileReplaceException(
          FileReplaceErrorCode.verificationFailed,
          'Staged temporary file failed size/SHA-256 verification. Original file untouched.',
        );
      }

      // 3. Rollback-protected swap
      destinationExisted = await targetFile.exists();
      if (destinationExisted) {
        try {
          // Move existing destination to rollback guard rather than deleting it!
          // On Windows, if targetFile is locked by another process, rename fails
          // immediately here and leaves the original file 100% intact.
          await targetFile.rename(origBackupPath);
          movedOriginalToBackup = true;
        } on FileSystemException catch (e) {
          throw _classifyFsError(
            e,
            context: 'preparing existing file for safe replacement',
          );
        }
      }

      try {
        await tmpFile.rename(destinationPath);
      } on FileSystemException catch (e) {
        // Attempt rollback immediately before throwing
        await _rollbackOriginal(
          movedOriginalToBackup: movedOriginalToBackup,
          origBackupFile: origBackupFile,
          destinationPath: destinationPath,
        );
        movedOriginalToBackup = false;
        throw _classifyFsError(e, context: 'moving replacement into place');
      }

      // 4. Verify final destination file exists, exact size & SHA-256 match
      if (!await targetFile.exists()) {
        await _rollbackOriginal(
          movedOriginalToBackup: movedOriginalToBackup,
          origBackupFile: origBackupFile,
          destinationPath: destinationPath,
        );
        movedOriginalToBackup = false;
        throw const FileReplaceException(
          FileReplaceErrorCode.verificationFailed,
          'Replacement file not found at destination after swap.',
        );
      }

      final finalBytes = await targetFile.readAsBytes();
      final finalHash = BackupCryptoService.sha256Hex(finalBytes);
      if (finalBytes.length != bytes.length || finalHash != expectedHash) {
        await _rollbackOriginal(
          movedOriginalToBackup: movedOriginalToBackup,
          origBackupFile: origBackupFile,
          destinationPath: destinationPath,
        );
        movedOriginalToBackup = false;
        throw const FileReplaceException(
          FileReplaceErrorCode.verificationFailed,
          'Final file failed post-replace SHA-256 verification; original restored.',
        );
      }

      // 5. Verified! Now safely remove rollback backup
      if (movedOriginalToBackup && await origBackupFile.exists()) {
        try {
          await origBackupFile.delete();
        } catch (_) {
          // Verified replacement is already in place; best-effort cleanup.
        }
      }

      // 6. Optional: Remove superseded previous timestamped single-backup file
      String? deletedSuperseded;
      String? supersedeWarning;
      if (supersedePreviousPath != null &&
          supersedePreviousPath.trim().isNotEmpty &&
          !isContentUri(supersedePreviousPath) &&
          p.normalize(supersedePreviousPath).toLowerCase() !=
              p.normalize(destinationPath).toLowerCase()) {
        final prevFile = File(supersedePreviousPath);
        if (await prevFile.exists()) {
          try {
            await prevFile.delete();
            deletedSuperseded = supersedePreviousPath;
          } on FileSystemException catch (e) {
            supersedeWarning =
                'New verified backup was written, but the old file (${p.basename(supersedePreviousPath)}) could not be removed because it is locked or read-only (${e.message}).';
          }
        }
      }

      return FileReplaceResult(
        destination: destinationPath,
        fileName: p.basename(destinationPath),
        sizeBytes: finalBytes.length,
        sha256: finalHash,
        replacedExisting: destinationExisted || deletedSuperseded != null,
        isContentUri: false,
        supersededFilePath: deletedSuperseded,
        supersededDeleteWarning: supersedeWarning,
      );
    } finally {
      // Always clean up abandoned temp file on any exit path
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      // If an unexpected exception left origBackup stranded without targetFile, restore!
      if (movedOriginalToBackup &&
          await origBackupFile.exists() &&
          !await targetFile.exists()) {
        try {
          await origBackupFile.rename(destinationPath);
        } catch (_) {}
      }
    }
  }

  /// Replaces an Android SAF `content://` document URI in place and verifies
  /// exact size and SHA-256 via read-back. Throws `FileReplaceErrorCode.providerReadOnly`
  /// if the storage provider refuses direct overwrite so the UI can offer a clean
  /// "Export New Copy" fallback.
  Future<FileReplaceResult> replaceAndroidSafUri({
    required String contentUri,
    required Uint8List bytes,
    String? expectedSha256,
  }) async {
    if (!isContentUri(contentUri)) {
      throw FileReplaceException(
        FileReplaceErrorCode.invalidSource,
        'Expected a content:// URI, received: $contentUri',
      );
    }
    if (bytes.isEmpty) {
      throw const FileReplaceException(
        FileReplaceErrorCode.invalidSource,
        'Cannot write an empty (0-byte) replacement file.',
      );
    }
    final expectedHash =
        (expectedSha256 ?? BackupCryptoService.sha256Hex(bytes)).toLowerCase();
    return safBridge.overwriteDocumentUri(
      contentUri: contentUri,
      bytes: bytes,
      expectedSha256: expectedHash,
    );
  }

  /// Creates and verifies a new Android SAF document via `ACTION_CREATE_DOCUMENT`.
  Future<FileReplaceResult?> createAndroidSafDocument({
    required String suggestedFileName,
    required Uint8List bytes,
    String? expectedSha256,
    String mimeType = 'application/octet-stream',
  }) async {
    if (bytes.isEmpty) {
      throw const FileReplaceException(
        FileReplaceErrorCode.invalidSource,
        'Cannot save an empty (0-byte) file.',
      );
    }
    final expectedHash =
        (expectedSha256 ?? BackupCryptoService.sha256Hex(bytes)).toLowerCase();
    return safBridge.createDocumentAndWrite(
      suggestedFileName: suggestedFileName,
      bytes: bytes,
      expectedSha256: expectedHash,
      mimeType: mimeType,
    );
  }

  Future<void> _rollbackOriginal({
    required bool movedOriginalToBackup,
    required File origBackupFile,
    required String destinationPath,
  }) async {
    if (!movedOriginalToBackup) return;
    try {
      final target = File(destinationPath);
      if (await target.exists()) {
        await target.delete();
      }
      if (await origBackupFile.exists()) {
        await origBackupFile.rename(destinationPath);
      }
    } catch (_) {
      // Best-effort rollback
    }
  }

  FileReplaceException _classifyFsError(
    FileSystemException e, {
    required String context,
  }) {
    final osCode = e.osError?.errorCode;
    final msgLower =
        '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();

    // Windows ERROR_SHARING_VIOLATION (32) / ERROR_LOCK_VIOLATION (33)
    if (osCode == 32 ||
        osCode == 33 ||
        msgLower.contains('being used by another process') ||
        msgLower.contains('locked') ||
        msgLower.contains('sharing violation')) {
      return FileReplaceException(
        FileReplaceErrorCode.fileLocked,
        'File is currently open or locked by another application while $context. Close any program using the file and try again.',
      );
    }

    // Windows ERROR_ACCESS_DENIED (5) / POSIX EACCES (13) / EPERM (1) / EROFS (30)
    if (osCode == 5 ||
        osCode == 13 ||
        osCode == 1 ||
        osCode == 30 ||
        msgLower.contains('access is denied') ||
        msgLower.contains('permission denied') ||
        msgLower.contains('read-only')) {
      return FileReplaceException(
        FileReplaceErrorCode.permissionDenied,
        'Permission denied while $context. Choose a folder where you have write access.',
      );
    }

    return FileReplaceException(
      FileReplaceErrorCode.ioFailure,
      'File error while $context: ${e.message}${e.osError != null ? ' (${e.osError!.message})' : ''}',
    );
  }
}
