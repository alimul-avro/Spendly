import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/backup_crypto_service.dart';
import '../../../core/storage/single_file_replacer.dart';
import '../../../core/theme/spendly_theme.dart';
import '../../../domain/services/backup_service.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';

/// Data Management -> Local Backup & Restore.
/// 100% offline, cross-platform single-file `.spendlybackup` engine.
/// Supports Windows Save As, Android SAF document picker with persistable write
/// permissions, rollback-protected single-file update/replace, optional
/// AES-256-GCM encryption, and validated cross-platform restore.
class LocalBackupTab extends ConsumerStatefulWidget {
  const LocalBackupTab({super.key});

  @override
  ConsumerState<LocalBackupTab> createState() => _LocalBackupTabState();
}

class _LocalBackupTabState extends ConsumerState<LocalBackupTab> {
  bool _encryptBackup = false;
  final _passCtrl = TextEditingController();
  final _passConfirmCtrl = TextEditingController();

  LocalBackupStage? _backupStage;
  LocalRestoreStage? _restoreStage;
  PortableBackupResult? _lastBackupResult;
  String? _statusMessage;
  String? _errorMessage;

  @override
  void dispose() {
    _passCtrl.dispose();
    _passConfirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final data = ref.watch(spendlyDataProvider).value;
    if (data == null) return const SizedBox.shrink();
    final settings = data.settings;
    final busy = _backupStage != null || _restoreStage != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Create / Manage Single-File Local Backup Card
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: g.tealAccent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.shield_outlined,
                        size: 22, color: g.tealAccent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Portable Local Backup & Cross-Platform Restore',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: g.textPrimary,
                          ),
                        ),
                        Text(
                          'Single portable .spendlybackup file compatible across Windows 11 and Android — 100% offline.',
                          style: TextStyle(fontSize: 12, color: g.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Active Linked Single-File Backup Status
              if (settings.linkedBackupPath != null &&
                  settings.linkedBackupPath!.isNotEmpty) ...[
                DataWell(
                  borderColor: g.tealAccent.withValues(alpha: 0.45),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.sync_alt_rounded,
                              size: 16, color: g.tealAccent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Active Single Backup File (Rev #${settings.linkedBackupRevision})',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                                color: g.textPrimary,
                              ),
                            ),
                          ),
                          if (settings.linkedBackupUpdatedAt != null)
                            Text(
                              _fmtDateTime(settings.linkedBackupUpdatedAt!),
                              style:
                                  TextStyle(fontSize: 11, color: g.textMuted),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        settings.linkedBackupPath!,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontFamily: 'JetBrainsMono',
                          color: g.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            onPressed: busy ? null : _updateLinkedSingleBackup,
                            icon: const Icon(Icons.update_rounded, size: 16),
                            label: const Text('Update & Replace Single File Now'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // Encryption & Auto-Update Options
              DataWell(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Auto-update single backup file on edits (replaces old file safely)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                          color: g.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        'Keeps ONE verified .spendlybackup file updated with your latest financial changes instead of creating separate copies (for standard unencrypted backups).',
                        style: TextStyle(fontSize: 11.5, color: g.textMuted),
                      ),
                      value: settings.linkedBackupAutoUpdate,
                      onChanged: busy
                          ? null
                          : (v) async {
                              await ref
                                  .read(spendlyDataProvider.notifier)
                                  .updateSettings(
                                    settings.copyWith(linkedBackupAutoUpdate: v),
                                  );
                            },
                    ),
                    Divider(height: 1, color: g.divider),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Password-Protected Encrypted Backup (AES-256-GCM)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                          color: g.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        'Warning: Forgetting this password makes the encrypted backup permanently unrecoverable.',
                        style: TextStyle(fontSize: 11.5, color: g.warningColor),
                      ),
                      value: _encryptBackup,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => _encryptBackup = v),
                    ),
                    if (_encryptBackup)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            SizedBox(
                              width: 240,
                              child: TextField(
                                controller: _passCtrl,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  labelText: 'Backup Password (min 8 chars)',
                                  isDense: true,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 240,
                              child: TextField(
                                controller: _passConfirmCtrl,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  labelText: 'Confirm Password',
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Primary Action Buttons
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: busy ? null : _createPortableBackup,
                    icon: const Icon(Icons.save_alt_rounded, size: 18),
                    label: const Text('Create Backup'),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : _selectAndReplaceExistingBackup,
                    icon: const Icon(Icons.published_with_changes_rounded,
                        size: 18),
                    label: const Text('Replace Existing Backup File'),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : _importAndRestoreBackup,
                    icon: const Icon(Icons.restore_page_outlined, size: 18),
                    label: const Text('Import / Restore Backup'),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Real Step-by-Step Progress Indicator
        if (_backupStage != null || _restoreStage != null) ...[
          const SizedBox(height: 12),
          GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            accentBorderColor: g.tealAccent.withValues(alpha: 0.6),
            child: Row(
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _backupStage != null
                        ? _backupStageLabel(_backupStage!)
                        : _restoreStageLabel(_restoreStage!),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: g.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Detailed Last Backup Result Card
        if (_lastBackupResult != null) ...[
          const SizedBox(height: 12),
          DataWell(
            borderColor: g.incomeColor.withValues(alpha: 0.55),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.check_circle_outline_rounded,
                        size: 18, color: g.incomeColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _lastBackupResult!.replacedExisting
                            ? 'Backup File Replaced & Verified Successfully'
                            : 'Backup Created & Verified Successfully',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: g.incomeColor,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => setState(() => _lastBackupResult = null),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'File: ${_lastBackupResult!.fileName}\n'
                  'Location: ${_lastBackupResult!.filePath}\n'
                  'Size: ${(_lastBackupResult!.sizeBytes / 1024).toStringAsFixed(1)} KB  •  '
                  'Revision: #${_lastBackupResult!.manifest.revisionNumber}  •  '
                  'Format v${_lastBackupResult!.manifest.formatVersion} (Schema v${_lastBackupResult!.manifest.schemaVersion})\n'
                  'SHA-256: ${_lastBackupResult!.sha256.substring(0, 16)}...\n'
                  'Timestamp: ${_fmtDateTime(_lastBackupResult!.manifest.createdAtUtc.toLocal())}'
                  '${_lastBackupResult!.replacedPreviousFilePath != null ? '\nReplaced previous backup cleanly.' : ''}',
                  style: TextStyle(fontSize: 12, color: g.textPrimary, height: 1.4),
                ),
                if (_lastBackupResult!.warningMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Warning: ${_lastBackupResult!.warningMessage!}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: g.warningColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],

        if (_statusMessage != null) ...[
          const SizedBox(height: 12),
          DataWell(
            borderColor: g.incomeColor.withValues(alpha: 0.5),
            child: Text(_statusMessage!,
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: g.incomeColor)),
          ),
        ],

        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          DataWell(
            borderColor: g.expenseColor.withValues(alpha: 0.55),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded,
                    size: 18, color: g.expenseColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_errorMessage!,
                      style: TextStyle(
                          fontWeight: FontWeight.w600, color: g.expenseColor)),
                ),
              ],
            ),
          ),
        ],

        // Supported Format & Replacement Safety Notes
        const SizedBox(height: 12),
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cross-Platform Backup Format & Safety Rules',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: g.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '• Supported format: Portable single-file .spendlybackup (v1) containing WAL-checkpointed SQLite database, JSON manifest, and SHA-256 checksums.\n'
                '• Safe single-file replacement: Writes to a staged temporary file, verifies size & SHA-256 checksum, swaps with rollback protection, and never deletes your previous file before verification passes.\n'
                '• Cross-platform transfer: Copy a .spendlybackup file between Windows 11 and Android via USB, SD card, local network, or personal file transfer and import it directly.',
                style: TextStyle(fontSize: 12, color: g.textSecondary, height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String? _validateOptionalPassphrase() {
    if (!_encryptBackup) return null;
    if (_passCtrl.text.length < 8) {
      setState(() =>
          _errorMessage = 'Encryption password must be at least 8 characters.');
      return '';
    }
    if (_passCtrl.text != _passConfirmCtrl.text) {
      setState(() => _errorMessage = 'Encryption passwords do not match.');
      return '';
    }
    return _passCtrl.text;
  }

  Future<void> _createPortableBackup() async {
    final passphrase = _validateOptionalPassphrase();
    if (passphrase == '') return;

    setState(() {
      _errorMessage = null;
      _statusMessage = null;
      _lastBackupResult = null;
      _backupStage = LocalBackupStage.preparingDatabase;
    });

    try {
      final backupSvc = ref.read(backupServiceProvider);
      final settings = ref.read(appSettingsProvider);
      final now = DateTime.now();

      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        final pkg = await backupSvc.buildPortableBackupPackage(
          passphrase: passphrase,
          timestamp: now,
          onStage: (st) {
            if (mounted) setState(() => _backupStage = st);
          },
        );
        final savedUri = await FilePicker.saveFile(
          dialogTitle: 'Save Spendly Portable Backup',
          fileName: pkg.suggestedFileName,
          bytes: pkg.bytes,
          mimeType: 'application/octet-stream',
        );
        if (savedUri == null) {
          if (mounted) setState(() => _backupStage = null);
          return; // Cancelled safely without modifying data
        }

        final rawPath = savedUri.toFilePath();
        final targetPath = rawPath.toLowerCase().endsWith('.spendlybackup')
            ? rawPath
            : '$rawPath.spendlybackup';

        // Avoid double-building or leaving an extensionless orphan file behind:
        // pass the exact prebuilt package through SingleFileReplacer for rollback-safe
        // verification and clean removal of any extensionless FilePicker artifact.
        final res = await backupSvc.savePortableBackupToPath(
          destinationFilePath: targetPath,
          passphrase: passphrase,
          previousBackupPath: settings.linkedBackupPath,
          linkAsPrimarySingleFileBackup: true,
          autoUpdateEnabled: settings.linkedBackupAutoUpdate,
          timestamp: now,
          prebuiltPackage: pkg,
          onStage: (st) {
            if (mounted) setState(() => _backupStage = st);
          },
        );

        if (rawPath != targetPath) {
          final orphan = File(rawPath);
          if (await orphan.exists()) {
            try {
              await orphan.delete();
            } catch (_) {}
          }
        }

        _passCtrl.clear();
        _passConfirmCtrl.clear();
        await ref
            .read(spendlyDataProvider.notifier)
            .refresh(syncLinkedSingleBackup: false);
        if (mounted) {
          setState(() {
            _backupStage = null;
            _lastBackupResult = res;
          });
        }
      } else {
        // Android: native SAF ACTION_CREATE_DOCUMENT with persistable write permission
        // and read-back SHA-256 verification on the ACTUAL chosen document URI.
        final res = await backupSvc.createAndroidSafPortableBackup(
          passphrase: passphrase,
          linkAsPrimarySingleFileBackup: true,
          autoUpdateEnabled: settings.linkedBackupAutoUpdate,
          timestamp: now,
          onStage: (st) {
            if (mounted) setState(() => _backupStage = st);
          },
        );
        if (res == null) {
          if (mounted) setState(() => _backupStage = null);
          return; // Cancelled safely
        }
        _passCtrl.clear();
        _passConfirmCtrl.clear();
        await ref
            .read(spendlyDataProvider.notifier)
            .refresh(syncLinkedSingleBackup: false);
        if (mounted) {
          setState(() {
            _backupStage = null;
            _lastBackupResult = res;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _backupStage = null;
          _errorMessage = 'Backup failed: $e';
        });
      }
    }
  }

  /// Lets the user pick an existing `.spendlybackup` file on Windows or Android SAF,
  /// inspects it, asks explicit overwrite confirmation, replaces it safely with the
  /// latest compiled Spendly backup, and verifies size & SHA-256 before reporting success.
  Future<void> _selectAndReplaceExistingBackup() async {
    final passphrase = _validateOptionalPassphrase();
    if (passphrase == '') return;

    setState(() {
      _errorMessage = null;
      _statusMessage = null;
      _lastBackupResult = null;
    });

    final backupSvc = ref.read(backupServiceProvider);
    final settings = ref.read(appSettingsProvider);

    String destinationPathOrUri;
    String displayName;
    Uint8List existingBytes;

    try {
      if (Platform.isAndroid) {
        final doc = await backupSvc.fileReplacer.safBridge
            .pickExistingDocument(mimeType: '*/*');
        if (doc == null) return; // Cancelled safely
        if (doc.bytes == null || doc.bytes!.isEmpty) {
          setState(() => _errorMessage =
              'Selected file "${doc.displayName}" is empty (0 bytes) or unreadable.');
          return;
        }
        destinationPathOrUri = doc.uri;
        displayName = doc.displayName;
        existingBytes = doc.bytes!;
      } else {
        final files = await FilePicker.pickFiles(
          type: FileType.any,
          dialogTitle: 'Select Existing Spendly Backup to Update & Replace',
        );
        if (files.isEmpty) return; // Cancelled safely
        final picked = files.first;
        if (picked.path == null || picked.path!.isEmpty) {
          setState(() =>
              _errorMessage = 'Could not resolve filesystem path for selected file.');
          return;
        }
        final targetFile = File(picked.path!);
        if (!await targetFile.exists()) {
          setState(() =>
              _errorMessage = 'Selected file does not exist on disk.');
          return;
        }
        existingBytes = await targetFile.readAsBytes();
        if (existingBytes.isEmpty) {
          setState(() => _errorMessage =
              'Selected file "${picked.name}" is empty (0 bytes) and cannot be verified.');
          return;
        }
        destinationPathOrUri = picked.path!;
        displayName = picked.name;
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not read selected file: $e');
      }
      return;
    }

    // Inspect existing destination so overwrite confirmation shows real details
    String existingDetails;
    try {
      final inspected = backupSvc.inspectPortableBackupBytes(
        bytes: existingBytes,
        fileName: displayName,
      );
      final m = inspected.decoded.manifest;
      existingDetails =
          'Existing Spendly Backup: $displayName\n'
          'Existing Revision: #${m.revisionNumber}  •  '
          'Size: ${(existingBytes.length / 1024).toStringAsFixed(1)} KB\n'
          'Created: ${_fmtDateTime(m.createdAtUtc.toLocal())} (${m.sourcePlatform.toUpperCase()})\n'
          'SHA-256: ${BackupCryptoService.sha256Hex(existingBytes).substring(0, 16)}...';
    } catch (_) {
      existingDetails =
          'Selected File: $displayName (${(existingBytes.length / 1024).toStringAsFixed(1)} KB)\n'
          'Note: This file is not a recognized .spendlybackup v1 archive. Replacing it will overwrite its contents with a verified Spendly backup.';
    }

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Overwrite & Replace File'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(existingDetails, style: const TextStyle(fontSize: 12.5, height: 1.45)),
            const SizedBox(height: 12),
            const Text(
              'Overwrite this file with a freshly compiled, verified Spendly backup? Your original file will be preserved if verification fails.',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Replace File'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _backupStage = LocalBackupStage.preparingDatabase);
    try {
      final res = await backupSvc.replaceExistingBackupDestination(
        destinationPathOrUri: destinationPathOrUri,
        passphrase: passphrase,
        linkAsPrimarySingleFileBackup: true,
        autoUpdateEnabled: settings.linkedBackupAutoUpdate,
        onStage: (st) {
          if (mounted) setState(() => _backupStage = st);
        },
      );
      _passCtrl.clear();
      _passConfirmCtrl.clear();
      await ref
          .read(spendlyDataProvider.notifier)
          .refresh(syncLinkedSingleBackup: false);
      if (mounted) {
        setState(() {
          _backupStage = null;
          _lastBackupResult = res;
        });
      }
    } on FileReplaceException catch (e) {
      if (mounted) setState(() => _backupStage = null);
      if (Platform.isAndroid &&
          (e.code == FileReplaceErrorCode.providerReadOnly ||
              e.code == FileReplaceErrorCode.permissionDenied)) {
        await _offerAndroidExportNewCopyFallback(
          reason: e.message,
          passphrase: passphrase,
        );
      } else if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _backupStage = null;
          _errorMessage = 'Failed to replace backup file: $e';
        });
      }
    }
  }

  Future<void> _updateLinkedSingleBackup() async {
    final passphrase = _validateOptionalPassphrase();
    if (passphrase == '') return;

    setState(() {
      _errorMessage = null;
      _statusMessage = null;
      _lastBackupResult = null;
      _backupStage = LocalBackupStage.preparingDatabase;
    });

    try {
      final res = await ref
          .read(backupServiceProvider)
          .updateLinkedSingleFileBackup(
            passphrase: passphrase,
            onStage: (st) {
              if (mounted) setState(() => _backupStage = st);
            },
          );
      if (res == null) {
        if (mounted) {
          setState(() {
            _backupStage = null;
            _errorMessage =
                'No active single backup file is linked yet. Create or select a backup file first.';
          });
        }
        return;
      }
      _passCtrl.clear();
      _passConfirmCtrl.clear();
      await ref
          .read(spendlyDataProvider.notifier)
          .refresh(syncLinkedSingleBackup: false);
      if (mounted) {
        setState(() {
          _backupStage = null;
          _lastBackupResult = res;
        });
      }
    } on FileReplaceException catch (e) {
      if (mounted) setState(() => _backupStage = null);
      if (Platform.isAndroid &&
          (e.code == FileReplaceErrorCode.providerReadOnly ||
              e.code == FileReplaceErrorCode.permissionDenied)) {
        await _offerAndroidExportNewCopyFallback(
          reason: e.message,
          passphrase: passphrase,
        );
      } else if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _backupStage = null;
          _errorMessage = 'Failed to update linked backup: $e';
        });
      }
    }
  }

  /// Safe Android fallback when a document provider refuses direct in-place overwrite.
  Future<void> _offerAndroidExportNewCopyFallback({
    required String reason,
    String? passphrase,
  }) async {
    if (!mounted) return;
    final exportCopy = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Direct Overwrite Not Permitted by Provider'),
        content: Text(
          '$reason\n\nWould you like to save a verified updated copy to a new location using Android Storage Access Framework?',
          style: const TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Export New Copy'),
          ),
        ],
      ),
    );
    if (exportCopy != true) {
      if (mounted) setState(() => _errorMessage = reason);
      return;
    }

    setState(() => _backupStage = LocalBackupStage.preparingDatabase);
    try {
      final settings = ref.read(appSettingsProvider);
      final res = await ref
          .read(backupServiceProvider)
          .createAndroidSafPortableBackup(
            passphrase: passphrase,
            linkAsPrimarySingleFileBackup: true,
            autoUpdateEnabled: settings.linkedBackupAutoUpdate,
            onStage: (st) {
              if (mounted) setState(() => _backupStage = st);
            },
          );
      await ref
          .read(spendlyDataProvider.notifier)
          .refresh(syncLinkedSingleBackup: false);
      if (mounted) {
        setState(() {
          _backupStage = null;
          _lastBackupResult = res;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _backupStage = null;
          _errorMessage = 'Fallback export failed: $e';
        });
      }
    }
  }

  Future<void> _importAndRestoreBackup() async {
    setState(() {
      _errorMessage = null;
      _statusMessage = null;
      _lastBackupResult = null;
    });

    final files = await FilePicker.pickFiles(
      type: FileType.any,
      dialogTitle: 'Select Spendly Backup (.spendlybackup)',
    );
    if (files.isEmpty) return; // Cancelled safely

    final picked = files.first;
    final fileName = picked.name;
    Uint8List bytes;
    try {
      bytes = await picked.readAsBytes();
    } catch (e) {
      setState(() => _errorMessage = 'Could not read selected backup file: $e');
      return;
    }
    if (bytes.isEmpty) {
      setState(
          () => _errorMessage = 'Selected backup file is empty or unreadable.');
      return;
    }

    final backupSvc = ref.read(backupServiceProvider);
    InspectedPortableBackup inspected;
    try {
      inspected = backupSvc.inspectPortableBackupBytes(
        bytes: bytes,
        fileName: fileName,
      );
    } catch (e) {
      setState(() => _errorMessage = 'Backup validation failed: $e');
      return;
    }

    final m = inspected.decoded.manifest;
    String? passphrase;
    if (m.isEncrypted) {
      if (!mounted) return;
      final ctrl = TextEditingController();
      passphrase = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Unlock Encrypted Backup'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Enter the AES-256-GCM password for "$fileName":'),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Backup Password'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, ctrl.text),
                child: const Text('Continue')),
          ],
        ),
      );
      if (passphrase == null || passphrase.isEmpty) return;
    }

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Full Database Restore'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Filename: ${inspected.fileName}\n'
                'Created: ${_fmtDateTime(m.createdAtUtc.toLocal())}\n'
                'Source Platform: ${m.sourcePlatform.toUpperCase()}\n'
                'Spendly Version: ${m.appVersion}\n'
                'Database Schema: v${m.schemaVersion} (Format v${m.formatVersion}, Rev #${m.revisionNumber})\n'
                'Backup Size: ${(inspected.totalSizeBytes / 1024).toStringAsFixed(1)} KB\n'
                'Encryption: ${m.isEncrypted ? 'AES-256-GCM Password-Protected' : 'Standard Unencrypted'}',
                style: const TextStyle(fontSize: 12.5, height: 1.45),
              ),
              const SizedBox(height: 12),
              const Text(
                'Restoring this backup will replace the current Spendly database on this device. Transactions and changes created after this backup may be lost. Create a backup of your current data before continuing.',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFFB7185),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Replace & Restore')),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _restoreStage = LocalRestoreStage.validatingPackage);
    try {
      await backupSvc.restorePortableBackupBytes(
        containerBytes: bytes,
        fileName: fileName,
        passphrase: passphrase,
        onStage: (st) {
          if (mounted) setState(() => _restoreStage = st);
        },
      );
      await ref
          .read(spendlyDataProvider.notifier)
          .refresh(syncLinkedSingleBackup: false);
      if (mounted) {
        setState(() {
          _restoreStage = null;
          _statusMessage =
              'Restored "$fileName" (Rev #${m.revisionNumber}, ${m.sourcePlatform.toUpperCase()}) successfully! All accounts, transactions, budgets, and goals are loaded.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _restoreStage = null;
          _errorMessage =
              'Restore safely aborted (existing database untouched): $e';
        });
      }
    }
  }

  String _backupStageLabel(LocalBackupStage s) => switch (s) {
        LocalBackupStage.preparingDatabase => 'Preparing database...',
        LocalBackupStage.creatingSnapshot =>
          'Creating consistent SQLite snapshot...',
        LocalBackupStage.packagingBackup => 'Packaging .spendlybackup archive...',
        LocalBackupStage.encrypting => 'Encrypting backup with AES-256-GCM...',
        LocalBackupStage.writingFile => 'Writing backup file safely...',
        LocalBackupStage.verifyingBackup =>
          'Verifying SHA-256 checksum after write...',
        LocalBackupStage.completed => 'Completed.',
      };

  String _restoreStageLabel(LocalRestoreStage s) => switch (s) {
        LocalRestoreStage.readingFile => 'Reading backup file...',
        LocalRestoreStage.validatingPackage =>
          'Validating .spendlybackup manifest...',
        LocalRestoreStage.verifyingChecksum => 'Verifying SHA-256 checksums...',
        LocalRestoreStage.decrypting => 'Decrypting AES-256-GCM payload...',
        LocalRestoreStage.validatingSqlite =>
          'Validating SQLite PRAGMA integrity_check & foreign keys...',
        LocalRestoreStage.creatingSafetyBackup =>
          'Creating local safety backup of current database...',
        LocalRestoreStage.restoringDatabase =>
          'Restoring database atomically...',
        LocalRestoreStage.completed => 'Restore completed.',
      };

  String _fmtDateTime(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
}
