import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:spendly/core/security/backup_crypto_service.dart';
import 'package:spendly/core/storage/single_file_replacer.dart';
import 'package:spendly/data/db/app_database.dart';
import 'package:spendly/data/repositories/spendly_repository.dart';
import 'package:spendly/domain/models/models.dart';
import 'package:spendly/domain/services/backup_service.dart';
import 'package:spendly/domain/services/spendly_backup_package.dart';

/// Deterministic in-memory Android SAF document provider double for automated testing.
class _FakeAndroidSafBridge implements AndroidSafFileBridge {
  final Map<String, Uint8List> store = {};
  final Set<String> readOnlyUris = {};
  bool cancelNextCreate = false;
  bool corruptNextWrite = false;
  int createCounter = 0;

  @override
  Future<SafDocumentInfo?> pickExistingDocument({String mimeType = '*/*'}) async {
    if (store.isEmpty) return null;
    final uri = store.keys.first;
    final bytes = store[uri]!;
    return SafDocumentInfo(
      uri: uri,
      displayName: p.basename(uri),
      sizeBytes: bytes.length,
      bytes: bytes,
    );
  }

  @override
  Future<FileReplaceResult?> createDocumentAndWrite({
    required String suggestedFileName,
    required Uint8List bytes,
    required String expectedSha256,
    String mimeType = 'application/octet-stream',
  }) async {
    if (cancelNextCreate) {
      cancelNextCreate = false;
      return null;
    }
    createCounter++;
    final uri = 'content://com.android.externalstorage.documents/document/primary%3ADownload%2F$suggestedFileName';
    final stored = corruptNextWrite
        ? Uint8List.fromList([0x00, 0x01])
        : Uint8List.fromList(bytes);
    store[uri] = stored;
    final actualSha = BackupCryptoService.sha256Hex(stored);
    if (stored.length != bytes.length || actualSha != expectedSha256) {
      throw const FileReplaceException(
        FileReplaceErrorCode.verificationFailed,
        'Simulated SAF write verification mismatch.',
      );
    }
    return FileReplaceResult(
      destination: uri,
      fileName: suggestedFileName,
      sizeBytes: stored.length,
      sha256: actualSha,
      replacedExisting: false,
      isContentUri: true,
    );
  }

  @override
  Future<FileReplaceResult> overwriteDocumentUri({
    required String contentUri,
    required Uint8List bytes,
    required String expectedSha256,
  }) async {
    if (readOnlyUris.contains(contentUri)) {
      throw const FileReplaceException(
        FileReplaceErrorCode.providerReadOnly,
        'Read-only SAF document provider refused direct overwrite.',
      );
    }
    if (!store.containsKey(contentUri)) {
      throw const FileReplaceException(
        FileReplaceErrorCode.permissionDenied,
        'Document URI permission expired.',
      );
    }
    final stored = corruptNextWrite
        ? Uint8List.fromList([0xFF])
        : Uint8List.fromList(bytes);
    if (stored.length != bytes.length ||
        BackupCryptoService.sha256Hex(stored) != expectedSha256) {
      throw const FileReplaceException(
        FileReplaceErrorCode.verificationFailed,
        'Simulated SAF overwrite verification mismatch.',
      );
    }
    store[contentUri] = stored;
    return FileReplaceResult(
      destination: contentUri,
      fileName: Uri.decodeComponent(contentUri.split('%2F').last),
      sizeBytes: stored.length,
      sha256: BackupCryptoService.sha256Hex(stored),
      replacedExisting: true,
      isContentUri: true,
    );
  }

  @override
  Future<SafDocumentInfo> readDocumentUri(String contentUri) async {
    final bytes = store[contentUri];
    if (bytes == null || bytes.isEmpty) {
      throw const FileReplaceException(
        FileReplaceErrorCode.invalidSource,
        'SAF document missing or empty.',
      );
    }
    return SafDocumentInfo(
      uri: contentUri,
      displayName: Uri.decodeComponent(contentUri.split('%2F').last),
      sizeBytes: bytes.length,
      bytes: bytes,
    );
  }
}

void main() {
  group('Single-File Update & Replace Regression Tests (Windows & Android SAF)', () {
    late Directory tempDir;
    late SingleFileReplacer replacer;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('spendly_replace_test_');
      replacer = const SingleFileReplacer();
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    List<FileSystemEntity> findTempArtifacts(Directory dir) => dir
        .listSync()
        .where((e) =>
            p.basename(e.path).contains('.spendly_tmp_') ||
            p.basename(e.path).contains('.spendly_orig_'))
        .toList();

    test('creates a new file when destination does not exist and verifies exact contents & SHA-256', () async {
      final dest = p.join(tempDir.path, 'sub', 'brand_new.spendlybackup');
      final payload = Uint8List.fromList(utf8.encode('NEW_BACKUP_PAYLOAD_V1'));

      final res = await replacer.replaceLocalFile(
        destinationPath: dest,
        bytes: payload,
      );

      expect(res.replacedExisting, isFalse);
      expect(res.sizeBytes, payload.length);
      expect(res.sha256, BackupCryptoService.sha256Hex(payload));
      expect(await File(dest).readAsBytes(), payload);
      expect(findTempArtifacts(File(dest).parent), isEmpty);
    });

    test('replaces an existing file safely, verifies final contents, and leaves zero temporary files', () async {
      final dest = p.join(tempDir.path, 'existing.spendlybackup');
      final original = Uint8List.fromList(utf8.encode('ORIGINAL_OLD_DATA'));
      final replacement =
          Uint8List.fromList(utf8.encode('UPDATED_VERIFIED_DATA_REVISION_2'));
      await File(dest).writeAsBytes(original, flush: true);

      final res = await replacer.replaceLocalFile(
        destinationPath: dest,
        bytes: replacement,
      );

      expect(res.replacedExisting, isTrue);
      expect(res.sizeBytes, replacement.length);
      expect(res.sha256, BackupCryptoService.sha256Hex(replacement));
      expect(await File(dest).readAsBytes(), replacement);
      expect(findTempArtifacts(tempDir), isEmpty);
    });

    test('rejects zero-byte payloads, empty source files, missing sources, and directories without modifying destination', () async {
      final dest = p.join(tempDir.path, 'protected.spendlybackup');
      final original = Uint8List.fromList(utf8.encode('KEEP_ME_SAFE'));
      await File(dest).writeAsBytes(original, flush: true);

      // 1. Zero-byte payload
      await expectLater(
        () => replacer.replaceLocalFile(
          destinationPath: dest,
          bytes: Uint8List(0),
        ),
        throwsA(isA<FileReplaceException>()
            .having((e) => e.code, 'code', FileReplaceErrorCode.invalidSource)),
      );

      // 2. Zero-byte source file
      final emptySrc = p.join(tempDir.path, 'empty_source.bin');
      await File(emptySrc).writeAsBytes(Uint8List(0), flush: true);
      await expectLater(
        () => replacer.replaceLocalFileFromSource(
          sourceFilePath: emptySrc,
          destinationPath: dest,
        ),
        throwsA(isA<FileReplaceException>()
            .having((e) => e.code, 'code', FileReplaceErrorCode.invalidSource)),
      );

      // 3. Missing source file
      await expectLater(
        () => replacer.replaceLocalFileFromSource(
          sourceFilePath: p.join(tempDir.path, 'does_not_exist.bin'),
          destinationPath: dest,
        ),
        throwsA(isA<FileReplaceException>()
            .having((e) => e.code, 'code', FileReplaceErrorCode.invalidSource)),
      );

      // 4. Directory passed as source file
      await expectLater(
        () => replacer.replaceLocalFileFromSource(
          sourceFilePath: tempDir.path,
          destinationPath: dest,
        ),
        throwsA(isA<FileReplaceException>()
            .having((e) => e.code, 'code', FileReplaceErrorCode.invalidSource)),
      );

      // Destination MUST remain 100% unmodified and clean of temp files
      expect(await File(dest).readAsBytes(), original);
      expect(findTempArtifacts(tempDir), isEmpty);
    });

    test('verification failure aborts before touching original file and cleans up staged temp file', () async {
      final dest = p.join(tempDir.path, 'verified_guard.spendlybackup');
      final original = Uint8List.fromList(utf8.encode('ORIGINAL_INTACT'));
      final replacement = Uint8List.fromList(utf8.encode('NEW_CONTENT'));
      await File(dest).writeAsBytes(original, flush: true);

      // Supply deliberately wrong expectedSha256 to trigger pre-replace verification failure
      await expectLater(
        () => replacer.replaceLocalFile(
          destinationPath: dest,
          bytes: replacement,
          expectedSha256: '0' * 64,
        ),
        throwsA(isA<FileReplaceException>().having(
          (e) => e.code,
          'code',
          FileReplaceErrorCode.verificationFailed,
        )),
      );

      expect(await File(dest).readAsBytes(), original);
      expect(findTempArtifacts(tempDir), isEmpty);
    });

    test('handles locked destination file on Windows without corrupting original or leaving temp files', () async {
      final dest = p.join(tempDir.path, 'locked_target.spendlybackup');
      final original = Uint8List.fromList(utf8.encode('LOCKED_ORIGINAL_CONTENT'));
      final replacement = Uint8List.fromList(utf8.encode('ATTEMPTED_REPLACE'));
      await File(dest).writeAsBytes(original, flush: true);

      // Hold open handle on destination file (locks rename on Windows)
      final lockHandle = await File(dest).open(mode: FileMode.append);
      try {
        if (Platform.isWindows) {
          await expectLater(
            () => replacer.replaceLocalFile(
              destinationPath: dest,
              bytes: replacement,
            ),
            throwsA(isA<FileReplaceException>().having(
              (e) => e.code,
              'code',
              anyOf(
                FileReplaceErrorCode.fileLocked,
                FileReplaceErrorCode.permissionDenied,
                FileReplaceErrorCode.ioFailure,
              ),
            )),
          );
          expect(await File(dest).readAsBytes(), original);
          expect(findTempArtifacts(tempDir), isEmpty);
        }
      } finally {
        await lockHandle.close();
      }
    });

    test('replaceLocalFileFromSource reads valid source, replaces destination, and preserves source', () async {
      final src = p.join(tempDir.path, 'source.spendlybackup');
      final dest = p.join(tempDir.path, 'dest.spendlybackup');
      final srcBytes = Uint8List.fromList(utf8.encode('VALID_SOURCE_BYTES_123'));
      await File(src).writeAsBytes(srcBytes, flush: true);
      await File(dest).writeAsBytes(utf8.encode('OLD_DEST'), flush: true);

      final res = await replacer.replaceLocalFileFromSource(
        sourceFilePath: src,
        destinationPath: dest,
      );

      expect(res.replacedExisting, isTrue);
      expect(await File(dest).readAsBytes(), srcBytes);
      expect(await File(src).readAsBytes(), srcBytes);
      expect(findTempArtifacts(tempDir), isEmpty);
    });

    test('BackupService replaces existing Windows backup in place & updates Android SAF content:// URI with read-only fallback detection', () async {
      final db = AppDatabase(customPath: p.join(tempDir.path, 'saf_test.db'));
      final repo = SpendlyRepository(appDatabase: db);
      final fakeSaf = _FakeAndroidSafBridge();
      final safReplacer = SingleFileReplacer(safBridge: fakeSaf);
      final backupSvc = BackupService(
        appDatabase: db,
        repository: repo,
        fileReplacer: safReplacer,
        platformProvider: () => 'android',
      );
      await db.database;

      try {
        final acc = await repo.createAccount(
          name: 'bKash',
          type: AccountType.mfs,
          currency: 'BDT',
          openingBalanceMinor: 500000,
        );

        // 1. Simulated Android SAF cancel leaves settings untouched
        fakeSaf.cancelNextCreate = true;
        final cancelled = await backupSvc.createAndroidSafPortableBackup();
        expect(cancelled, isNull);
        expect((await repo.getSettings()).linkedBackupPath, isNull);

        // 2. Successful Android SAF creation links ACTUAL content:// URI
        final created = await backupSvc.createAndroidSafPortableBackup(
          timestamp: DateTime(2026, 11, 20, 12, 0, 0),
        );
        expect(created, isNotNull);
        expect(SingleFileReplacer.isContentUri(created!.filePath), isTrue);
        expect(created.manifest.revisionNumber, 1);
        final linkedUri = (await repo.getSettings()).linkedBackupPath;
        expect(linkedUri, created.filePath);

        // 3. Add transaction & update linked Android SAF single file in place -> Rev #2
        await repo.addStandardTransaction(
          type: TransactionType.income,
          amountMinor: 125000,
          accountId: acc.id,
          categoryId: 'cat_salary',
          occurredAt: DateTime(2026, 11, 20),
          description: 'SAF Incremental Entry',
        );
        final updated = await backupSvc.updateLinkedSingleFileBackup(
          timestamp: DateTime(2026, 11, 20, 12, 5, 0),
        );
        expect(updated, isNotNull);
        expect(updated!.filePath, linkedUri);
        expect(updated.replacedExisting, isTrue);
        expect(updated.manifest.revisionNumber, 2);

        // Verify stored SAF bytes contain a valid Rev #2 .spendlybackup package
        final safStoredBytes = fakeSaf.store[linkedUri]!;
        final decoded = SpendlyBackupPackage.decodeAndVerifyOuter(safStoredBytes);
        expect(decoded.manifest.revisionNumber, 2);

        // 4. Read-only SAF provider triggers typed providerReadOnly error so UI offers Export New Copy fallback
        fakeSaf.readOnlyUris.add(linkedUri!);
        await expectLater(
          () => backupSvc.updateLinkedSingleFileBackup(),
          throwsA(isA<FileReplaceException>().having(
            (e) => e.code,
            'code',
            FileReplaceErrorCode.providerReadOnly,
          )),
        );
        // Existing SAF bytes remain intact at Rev #2!
        expect(
          SpendlyBackupPackage.decodeAndVerifyOuter(fakeSaf.store[linkedUri]!)
              .manifest
              .revisionNumber,
          2,
        );

        // 5. Direct in-place replacement of an existing Windows/local .spendlybackup file
        final localTarget = p.join(tempDir.path, 'existing_user_backup.spendlybackup');
        await File(localTarget).writeAsBytes(safStoredBytes, flush: true);
        final replacedLocal = await backupSvc.replaceExistingBackupDestination(
          destinationPathOrUri: localTarget,
        );
        expect(replacedLocal.replacedExisting, isTrue);
        expect(replacedLocal.filePath, localTarget);
        expect(replacedLocal.manifest.revisionNumber, 3);
        expect(findTempArtifacts(tempDir), isEmpty);
      } finally {
        await db.close();
      }
    });
  });
}
