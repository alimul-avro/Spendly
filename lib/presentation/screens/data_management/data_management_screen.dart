import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/spendly_theme.dart';
import '../../../domain/services/import_export_service.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';
import 'local_backup_tab.dart';
import 'pdf_reports_tab.dart';

/// 100% Offline Data Management Hub with 4 clean tabs (zero Google OAuth):
/// 0. Local Backup & Restore (Portable single-file `.spendlybackup`)
/// 1. PDF Reports (Daily, Weekly, Monthly, Yearly, Custom Range)
/// 2. CSV Import & Export
/// 3. XLSX Import & Export
class DataManagementScreen extends ConsumerStatefulWidget {
  const DataManagementScreen({super.key});

  @override
  ConsumerState<DataManagementScreen> createState() =>
      _DataManagementScreenState();
}

class _DataManagementScreenState extends ConsumerState<DataManagementScreen> {
  int _tab = 0;

  // Shared Import Wizard state (for CSV & XLSX)
  RawTabularData? _rawImport;
  ImportColumnMapping? _mapping;
  ImportPreviewSummary? _preview;
  bool _skipDuplicates = true;

  // Export date range
  DateTime _exportStart = DateTime(DateTime.now().year, 1, 1);
  DateTime _exportEnd = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final settings = data.settings;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(
                  value: 0,
                  icon: const Icon(Icons.shield_outlined, size: 16),
                  label: Text(s.localBackupRestore),
                ),
                ButtonSegment(
                  value: 1,
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                  label: Text(s.pdfReports),
                ),
                ButtonSegment(
                  value: 2,
                  icon: const Icon(Icons.table_rows_outlined, size: 16),
                  label: Text(s.csvImportExport),
                ),
                ButtonSegment(
                  value: 3,
                  icon: const Icon(Icons.grid_on_rounded, size: 16),
                  label: Text(s.xlsxImportExport),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (v) => setState(() => _tab = v.first),
            ),
          ),
        ),
        const SizedBox(height: 12),
        switch (_tab) {
          0 => const LocalBackupTab(),
          1 => const PdfReportsTab(),
          2 => _buildSpreadsheetTab(context, data, format: 'csv'),
          _ => _buildSpreadsheetTab(context, data, format: 'xlsx'),
        },
      ],
    );
  }

  Widget _buildSpreadsheetTab(
    BuildContext context,
    SpendlyAppData data, {
    required String format,
  }) {
    final g = context.glass;
    final settings = data.settings;
    final activeAccounts = data.accounts.where((a) => !a.isArchived).toList();
    final isXlsx = format == 'xlsx';
    final label = isXlsx ? 'Excel (.xlsx)' : 'CSV (.csv)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Import Section
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Import $label Transactions',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: g.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Select file -> Map columns -> Validate dates & amounts -> Detect duplicates -> Commit atomically.',
                style: TextStyle(fontSize: 12, color: g.textSecondary),
              ),
              const SizedBox(height: 12),
              if (activeAccounts.isEmpty)
                DataWell(
                  child: Text(
                    'Create at least one Account first before importing transactions.',
                    style: TextStyle(
                        color: g.warningColor, fontWeight: FontWeight.w600),
                  ),
                )
              else
                FilledButton.icon(
                  onPressed: () =>
                      _pickImportFile(activeAccounts.first.id, format),
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: Text('Select $label File'),
                ),
            ],
          ),
        ),

        if (_rawImport != null && _mapping != null) ...[
          const SizedBox(height: 12),
          GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Loaded (${_rawImport!.sourceType.toUpperCase()}): ${_rawImport!.sourceName} (${_rawImport!.rows.length} rows)',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: g.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    _colDropdown('Date Column', _mapping!.dateColumn,
                        (v) => _updateMapping(dateColumn: v)),
                    _colDropdown('Amount Column', _mapping!.amountColumn,
                        (v) => _updateMapping(amountColumn: v)),
                    _colDropdown('Type Column', _mapping!.typeColumn,
                        (v) => _updateMapping(typeColumn: v),
                        allowNone: true),
                    _colDropdown('Category Column', _mapping!.categoryColumn,
                        (v) => _updateMapping(categoryColumn: v),
                        allowNone: true),
                    _colDropdown(
                        'Description Column',
                        _mapping!.descriptionColumn,
                        (v) => _updateMapping(descriptionColumn: v),
                        allowNone: true),
                  ],
                ),
                if (_preview != null) ...[
                  const SizedBox(height: 12),
                  DataWell(
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        Text('Total: ${_preview!.rows.length}',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: g.textPrimary)),
                        Text('Valid New: ${_preview!.validNewCount}',
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: g.incomeColor)),
                        Text('Duplicates: ${_preview!.duplicateCount}',
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: g.warningColor)),
                        Text('Invalid: ${_preview!.errorCount}',
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: g.expenseColor)),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Skip detected duplicates'),
                    value: _skipDuplicates,
                    onChanged: (v) => setState(() => _skipDuplicates = v),
                  ),
                  FilledButton.icon(
                    onPressed: _preview!.validNewCount == 0 && _skipDuplicates
                        ? null
                        : _confirmImport,
                    icon: const Icon(Icons.check_circle_outline_rounded,
                        size: 18),
                    label: Text(
                      'Confirm & Import ${_skipDuplicates ? _preview!.validNewCount : (_preview!.validNewCount + _preview!.duplicateCount)} Rows',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],

        // Export Section
        const SizedBox(height: 12),
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Export $label Ledger',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: g.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _exportStart,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (d != null) setState(() => _exportStart = d);
                    },
                    icon: const Icon(Icons.date_range_rounded, size: 16),
                    label: Text(
                        'From: ${_exportStart.year}-${_exportStart.month.toString().padLeft(2, '0')}-${_exportStart.day.toString().padLeft(2, '0')}'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _exportEnd,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (d != null) setState(() => _exportEnd = d);
                    },
                    icon: const Icon(Icons.date_range_rounded, size: 16),
                    label: Text(
                        'To: ${_exportEnd.year}-${_exportEnd.month.toString().padLeft(2, '0')}-${_exportEnd.day.toString().padLeft(2, '0')}'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _exportSpreadsheet(format),
                icon: Icon(
                    isXlsx ? Icons.grid_on_rounded : Icons.table_rows_outlined,
                    size: 18),
                label: Text('Export $label File'),
              ),
            ],
          ),
        ),

        if (data.importHistory.isNotEmpty) ...[
          const SizedBox(height: 12),
          GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Recent Import History',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: g.textPrimary)),
                const SizedBox(height: 8),
                for (final h in data.importHistory.take(5)) ...[
                  DataWell(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${h.sourceType.toUpperCase()} • ${h.sourceName}',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: g.textPrimary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          'Imported ${h.importedRows} / Skipped ${h.skippedDuplicates} / Err ${h.failedRows}',
                          style: TextStyle(fontSize: 11.5, color: g.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _colDropdown(
    String label,
    int value,
    ValueChanged<int> onChanged, {
    bool allowNone = false,
  }) {
    final headers = _rawImport?.headers ?? const [];
    return SizedBox(
      width: 200,
      child: DropdownButtonFormField<int>(
        isExpanded: true,
        initialValue: value,
        decoration: InputDecoration(labelText: label, isDense: true),
        items: [
          if (allowNone) const DropdownMenuItem(value: -1, child: Text('None')),
          for (var i = 0; i < headers.length; i++)
            DropdownMenuItem(
                value: i,
                child: Text(headers[i], overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }

  Future<void> _pickImportFile(String fallbackAccountId, String ext) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [ext],
    );
    if (files.isEmpty) return;
    final picked = files.first;
    final svc = ref.read(importExportServiceProvider);
    final bytes = await picked.readAsBytes();
    final RawTabularData raw;
    if (ext == 'xlsx') {
      raw = svc.parseXlsxBytes(bytes: bytes, sourceName: picked.name);
    } else {
      raw = svc.parseCsvString(
        content: utf8.decode(bytes),
        sourceName: picked.name,
      );
    }
    final map =
        svc.suggestMapping(raw.headers, fallbackAccountId: fallbackAccountId);
    final prev = await svc.validateAndPreview(data: raw, mapping: map);
    setState(() {
      _rawImport = raw;
      _mapping = map;
      _preview = prev;
    });
  }

  Future<void> _updateMapping({
    int? dateColumn,
    int? amountColumn,
    int? typeColumn,
    int? categoryColumn,
    int? descriptionColumn,
  }) async {
    if (_rawImport == null || _mapping == null) return;
    final updated = ImportColumnMapping(
      dateColumn: dateColumn ?? _mapping!.dateColumn,
      amountColumn: amountColumn ?? _mapping!.amountColumn,
      typeColumn: typeColumn ?? _mapping!.typeColumn,
      accountColumn: _mapping!.accountColumn,
      categoryColumn: categoryColumn ?? _mapping!.categoryColumn,
      descriptionColumn: descriptionColumn ?? _mapping!.descriptionColumn,
      notesColumn: _mapping!.notesColumn,
      fallbackAccountId: _mapping!.fallbackAccountId,
    );
    final prev = await ref
        .read(importExportServiceProvider)
        .validateAndPreview(data: _rawImport!, mapping: updated);
    setState(() {
      _mapping = updated;
      _preview = prev;
    });
  }

  Future<void> _confirmImport() async {
    if (_rawImport == null || _preview == null) return;
    final rec = await ref.read(importExportServiceProvider).commitImport(
          data: _rawImport!,
          preview: _preview!,
          skipDuplicates: _skipDuplicates,
        );
    await ref.read(spendlyDataProvider.notifier).refresh();
    setState(() {
      _rawImport = null;
      _mapping = null;
      _preview = null;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${rec.importedRows} transactions (${rec.skippedDuplicates} duplicates skipped).',
          ),
        ),
      );
    }
  }

  Future<void> _exportSpreadsheet(String ext) async {
    final svc = ref.read(importExportServiceProvider);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final defaultName = 'spendly_export_$stamp.$ext';

    final Uint8List bytes;
    final String mime;
    if (ext == 'csv') {
      final csv = await svc.exportToCsvString(
          startDate: _exportStart, endDate: _exportEnd);
      bytes = Uint8List.fromList(utf8.encode(csv));
      mime = 'text/csv';
    } else {
      bytes = await svc.exportToXlsxBytes(
          startDate: _exportStart, endDate: _exportEnd);
      mime =
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    }

    final savedUri = await FilePicker.saveFile(
      dialogTitle: 'Save Spendly Export',
      fileName: defaultName,
      bytes: bytes,
      mimeType: mime,
    );
    if (savedUri == null) return;

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export saved: $savedUri')),
      );
    }
  }
}
