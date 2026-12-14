import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:uuid/uuid.dart';

import '../../core/money/money_formatter.dart';
import '../../core/utils/date_period.dart';
import '../../data/repositories/spendly_repository.dart';
import '../models/models.dart';
import 'financial_engine.dart';
import 'pdf_report_service.dart';

class RawTabularData {
  final List<String> headers;
  final List<List<String>> rows;
  final String sourceType; // 'csv' | 'xlsx'
  final String sourceName;

  const RawTabularData({
    required this.headers,
    required this.rows,
    required this.sourceType,
    required this.sourceName,
  });
}

class ImportColumnMapping {
  final int dateColumn;
  final int typeColumn; // -1 if inferred from sign or fixed
  final int amountColumn;
  final int accountColumn; // -1 uses fallbackAccountId
  final int categoryColumn; // -1 optional
  final int descriptionColumn; // -1 optional
  final int notesColumn; // -1 optional
  final String fallbackAccountId;

  const ImportColumnMapping({
    required this.dateColumn,
    required this.amountColumn,
    required this.fallbackAccountId,
    this.typeColumn = -1,
    this.accountColumn = -1,
    this.categoryColumn = -1,
    this.descriptionColumn = -1,
    this.notesColumn = -1,
  });
}

class ValidatedImportRow {
  final int rowIndex;
  final DateTime occurredAt;
  final TransactionType type;
  final int amountMinor;
  final String accountId;
  final String? categoryId;
  final String description;
  final String notes;
  final bool isDuplicate;
  final String? error;

  const ValidatedImportRow({
    required this.rowIndex,
    required this.occurredAt,
    required this.type,
    required this.amountMinor,
    required this.accountId,
    this.categoryId,
    required this.description,
    required this.notes,
    this.isDuplicate = false,
    this.error,
  });

  bool get isValid => error == null;
}

class ImportPreviewSummary {
  final List<ValidatedImportRow> rows;
  final int validNewCount;
  final int duplicateCount;
  final int errorCount;

  const ImportPreviewSummary({
    required this.rows,
    required this.validNewCount,
    required this.duplicateCount,
    required this.errorCount,
  });
}

/// Handles offline CSV, XLSX, and PDF import/export workflows for Spendly.
/// Enforces: Select -> Preview -> Map -> Validate -> Detect Duplicates ->
/// Summarize -> Confirm -> Transactional Commit.
class ImportExportService {
  final SpendlyRepository repository;
  final FinancialEngine engine;
  final Uuid _uuid;

  ImportExportService({
    required this.repository,
    this.engine = const FinancialEngine(),
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  // ---------------------------------------------------------------------------
  // PARSING (CSV & XLSX)
  // ---------------------------------------------------------------------------

  RawTabularData parseCsvString({
    required String content,
    required String sourceName,
  }) {
    final matrix = _parseRfc4180Csv(content);
    if (matrix.isEmpty) {
      return RawTabularData(
        headers: const [],
        rows: const [],
        sourceType: 'csv',
        sourceName: sourceName,
      );
    }
    final headers = matrix.first.map((e) => e.trim()).toList();
    final rows = matrix
        .skip(1)
        .where((r) => r.any((c) => c.trim().isNotEmpty))
        .toList();
    return RawTabularData(
      headers: headers,
      rows: rows,
      sourceType: 'csv',
      sourceName: sourceName,
    );
  }

  Future<RawTabularData> parseCsvFile(String path) async {
    final content = await File(path).readAsString();
    final name = path.split(Platform.pathSeparator).last;
    return parseCsvString(content: content, sourceName: name);
  }

  RawTabularData parseXlsxBytes({
    required Uint8List bytes,
    required String sourceName,
    String? sheetName,
  }) {
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) {
      return RawTabularData(
        headers: const [],
        rows: const [],
        sourceType: 'xlsx',
        sourceName: sourceName,
      );
    }
    final targetKey =
        (sheetName != null && excel.tables.containsKey(sheetName))
            ? sheetName
            : excel.tables.keys.first;
    final table = excel.tables[targetKey]!;
    if (table.rows.isEmpty) {
      return RawTabularData(
        headers: const [],
        rows: const [],
        sourceType: 'xlsx',
        sourceName: sourceName,
      );
    }
    final headers = table.rows.first
        .map((c) => (c?.value?.toString() ?? '').trim())
        .toList();
    final rows = <List<String>>[];
    for (var i = 1; i < table.rows.length; i++) {
      final r = table.rows[i]
          .map((c) => (c?.value?.toString() ?? '').trim())
          .toList();
      if (r.any((cell) => cell.isNotEmpty)) {
        rows.add(r);
      }
    }
    return RawTabularData(
      headers: headers,
      rows: rows,
      sourceType: 'xlsx',
      sourceName: sourceName,
    );
  }

  Future<RawTabularData> parseXlsxFile(String path) async {
    final bytes = await File(path).readAsBytes();
    final name = path.split(Platform.pathSeparator).last;
    return parseXlsxBytes(bytes: bytes, sourceName: name);
  }

  /// Auto-guesses column indices from common header names.
  ImportColumnMapping suggestMapping(
    List<String> headers, {
    required String fallbackAccountId,
  }) {
    int find(List<String> keywords) {
      for (var i = 0; i < headers.length; i++) {
        final h = headers[i].toLowerCase().trim();
        for (final k in keywords) {
          if (h.contains(k)) return i;
        }
      }
      return -1;
    }

    final dateCol = find(['date', 'time', 'occurred', 'তারিখ']);
    final amountCol = find(['amount', 'value', 'total', 'টাকা', 'পরিমাণ']);
    final typeCol = find(['type', 'kind', 'flow', 'ধরন']);
    final accCol = find(['account', 'wallet', 'অ্যাকাউন্ট']);
    final catCol = find(['category', 'ক্যাটাগরি']);
    final descCol = find(['desc', 'title', 'merchant', 'বিবরণ']);
    final notesCol = find(['note', 'memo', 'remark', 'নোট']);

    return ImportColumnMapping(
      dateColumn: dateCol >= 0 ? dateCol : 0,
      amountColumn: amountCol >= 0 ? amountCol : (headers.length > 1 ? 1 : 0),
      typeColumn: typeCol,
      accountColumn: accCol,
      categoryColumn: catCol,
      descriptionColumn: descCol,
      notesColumn: notesCol,
      fallbackAccountId: fallbackAccountId,
    );
  }

  // ---------------------------------------------------------------------------
  // VALIDATION & DUPLICATE DETECTION
  // ---------------------------------------------------------------------------

  Future<ImportPreviewSummary> validateAndPreview({
    required RawTabularData data,
    required ImportColumnMapping mapping,
  }) async {
    final accounts = await repository.getAccounts();
    final categories = await repository.getCategories();
    final existing = await repository.getTransactions();

    final accByName = <String, Account>{
      for (final a in accounts) a.name.toLowerCase().trim(): a,
    };
    final catByName = <String, Category>{};
    for (final c in categories) {
      catByName[c.nameEn.toLowerCase().trim()] = c;
      catByName[c.nameBn.toLowerCase().trim()] = c;
    }

    // Build duplicate fingerprint set: (yyyy-mm-dd | type | amountMinor | accountId | descriptionLower)
    final existingFingerprints = <String>{
      for (final t in existing) _fingerprint(t.occurredAt, t.type, t.amountMinor, t.accountId, t.description),
    };
    final seenInBatch = <String>{};

    final validated = <ValidatedImportRow>[];
    var validNew = 0;
    var dupes = 0;
    var errs = 0;

    for (var i = 0; i < data.rows.length; i++) {
      final row = data.rows[i];
      String cell(int col) => (col >= 0 && col < row.length) ? row[col].trim() : '';

      final rawDate = cell(mapping.dateColumn);
      final rawAmount = cell(mapping.amountColumn);
      final rawType = cell(mapping.typeColumn);
      final rawAcc = cell(mapping.accountColumn);
      final rawCat = cell(mapping.categoryColumn);
      final rawDesc = cell(mapping.descriptionColumn);
      final rawNotes = cell(mapping.notesColumn);

      final parsedDate = _parseFlexibleDate(rawDate);
      final parsedAmountSigned =
          MoneyFormatter.parseToMinorUnits(rawAmount, allowNegative: true);

      if (parsedDate == null || parsedAmountSigned == null || parsedAmountSigned == 0) {
        errs++;
        validated.add(
          ValidatedImportRow(
            rowIndex: i + 2,
            occurredAt: DateTime.now(),
            type: TransactionType.expense,
            amountMinor: 0,
            accountId: mapping.fallbackAccountId,
            description: rawDesc,
            notes: rawNotes,
            error: parsedDate == null
                ? 'Invalid date: "$rawDate"'
                : 'Invalid amount: "$rawAmount"',
          ),
        );
        continue;
      }

      final txType = _resolveType(rawType, parsedAmountSigned);
      final amountMinor = parsedAmountSigned.abs();
      final matchedAcc =
          rawAcc.isNotEmpty ? accByName[rawAcc.toLowerCase()] : null;
      final accountId = matchedAcc?.id ?? mapping.fallbackAccountId;
      final matchedCat =
          rawCat.isNotEmpty ? catByName[rawCat.toLowerCase()] : null;

      final fp = _fingerprint(parsedDate, txType, amountMinor, accountId, rawDesc);
      final isDup = existingFingerprints.contains(fp) || seenInBatch.contains(fp);
      seenInBatch.add(fp);

      if (isDup) {
        dupes++;
      } else {
        validNew++;
      }

      validated.add(
        ValidatedImportRow(
          rowIndex: i + 2,
          occurredAt: parsedDate,
          type: txType,
          amountMinor: amountMinor,
          accountId: accountId,
          categoryId: matchedCat?.id,
          description: rawDesc,
          notes: rawNotes,
          isDuplicate: isDup,
        ),
      );
    }

    return ImportPreviewSummary(
      rows: validated,
      validNewCount: validNew,
      duplicateCount: dupes,
      errorCount: errs,
    );
  }

  /// Commits all valid non-duplicate rows inside a single SQLite transaction
  /// and writes an audit entry to `import_history`.
  Future<ImportHistoryRecord> commitImport({
    required RawTabularData data,
    required ImportPreviewSummary preview,
    bool skipDuplicates = true,
  }) async {
    final db = await repository.appDatabase.database;
    final accounts = await repository.getAccounts();
    final accMap = {for (final a in accounts) a.id: a};
    final now = DateTime.now();
    var imported = 0;

    await db.transaction((txn) async {
      for (final row in preview.rows) {
        if (!row.isValid) continue;
        if (skipDuplicates && row.isDuplicate) continue;
        final acc = accMap[row.accountId];
        if (acc == null) continue;
        final tx = MoneyTransaction(
          id: _uuid.v4(),
          type: row.type,
          amountMinor: row.amountMinor,
          currency: acc.currency,
          accountId: acc.id,
          categoryId: row.categoryId,
          occurredAt: row.occurredAt,
          description: row.description,
          notes: row.notes,
          createdAt: now,
          updatedAt: now,
        );
        await txn.insert('transactions', tx.toMap());
        imported++;
      }
    });

    final record = ImportHistoryRecord(
      id: _uuid.v4(),
      sourceType: data.sourceType,
      sourceName: data.sourceName,
      totalRows: preview.rows.length,
      importedRows: imported,
      skippedDuplicates: skipDuplicates ? preview.duplicateCount : 0,
      failedRows: preview.errorCount,
      importedAt: now,
    );
    await repository.recordImportHistory(record);
    return record;
  }

  // ---------------------------------------------------------------------------
  // EXPORTING (CSV, XLSX, PDF FINANCIAL STATEMENT)
  // ---------------------------------------------------------------------------

  Future<String> exportToCsvString({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final rows = await _buildExportRows(startDate: startDate, endDate: endDate);
    final buf = StringBuffer();
    for (final r in rows) {
      buf.writeln(r.map(_escapeCsvCell).join(','));
    }
    return buf.toString();
  }

  Future<Uint8List> exportToXlsxBytes({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final rows = await _buildExportRows(startDate: startDate, endDate: endDate);
    final excel = Excel.createExcel();
    final sheet = excel['Spendly_Ledger'];
    excel.delete('Sheet1');
    for (final r in rows) {
      sheet.appendRow(r.map((cell) => TextCellValue(cell)).toList());
    }
    final encoded = excel.encode();
    if (encoded == null) {
      throw StateError('Failed to encode XLSX workbook.');
    }
    return Uint8List.fromList(encoded);
  }

  Future<Uint8List> exportToPdfBytes({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final accounts = await repository.getAccounts();
    final categories = await repository.getCategories();
    final allTxs = await repository.getTransactions();
    final rates = await repository.getExchangeRates();
    final settings = await repository.getSettings();

    final filtered = allTxs
        .where((t) =>
            !t.occurredAt.isBefore(startDate) && !t.occurredAt.isAfter(endDate))
        .toList();

    final pdfService = PdfReportService(engine: engine);
    try {
      final result = await pdfService.generateReport(
        PdfReportRequest(
          title: 'Spendly — Financial Statement',
          periodLabel:
              '${_fmtIsoDate(startDate)} to ${_fmtIsoDate(endDate)}',
          period: DatePeriod.forCustomRange(startDate, endDate),
          transactions: filtered,
          allTransactionsForBalances: allTxs,
          accounts: accounts,
          categories: categories,
          exchangeRates: rates,
          settings: settings,
          suggestedFileName:
              'Spendly_Statement_${_fmtIsoDate(startDate)}_to_${_fmtIsoDate(endDate)}.pdf',
        ),
      );
      return result.bytes;
    } finally {
      pdfService.dispose();
    }
  }

  Future<List<List<String>>> _buildExportRows({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final accounts = await repository.getAccounts();
    final categories = await repository.getCategories();
    final txs = await repository.getTransactions();

    final accMap = {for (final a in accounts) a.id: a.name};
    final catMap = {for (final c in categories) c.id: c.nameEn};

    final out = <List<String>>[
      [
        'Date',
        'Type',
        'Amount',
        'Currency',
        'Account',
        'Category',
        'Description',
        'Notes',
      ],
    ];

    for (final t in txs) {
      if (startDate != null && t.occurredAt.isBefore(startDate)) continue;
      if (endDate != null && t.occurredAt.isAfter(endDate)) continue;
      out.add([
        _fmtIsoDate(t.occurredAt),
        t.type.dbValue,
        _fmtMajorAscii(t.amountMinor),
        t.currency,
        accMap[t.accountId] ?? t.accountId,
        t.categoryId != null ? (catMap[t.categoryId] ?? '') : '',
        t.description,
        t.notes,
      ]);
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // HELPERS
  // ---------------------------------------------------------------------------

  String _fingerprint(
    DateTime dt,
    TransactionType type,
    int amountMinor,
    String accountId,
    String desc,
  ) =>
      '${_fmtIsoDate(dt)}|${type.dbValue}|$amountMinor|$accountId|${desc.trim().toLowerCase()}';

  TransactionType _resolveType(String raw, int signedAmount) {
    final lower = raw.toLowerCase().trim();
    if (lower.contains('refund') || lower.contains('reversal')) {
      return TransactionType.refund;
    }
    if (lower.contains('income') || lower.contains('credit') || lower == 'in') {
      return TransactionType.income;
    }
    if (lower.contains('expense') || lower.contains('debit') || lower == 'out') {
      return TransactionType.expense;
    }
    return signedAmount >= 0 ? TransactionType.income : TransactionType.expense;
  }

  DateTime? _parseFlexibleDate(String raw) {
    final s = MoneyFormatter.toAsciiDigits(raw).trim();
    if (s.isEmpty) return null;
    final iso = DateTime.tryParse(s);
    if (iso != null) return iso;
    // dd/MM/yyyy or dd-MM-yyyy
    final m = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(s);
    if (m != null) {
      final d = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      final y = int.parse(m.group(3)!);
      if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) {
        return DateTime(y, mo, d);
      }
    }
    return null;
  }

  String _fmtIsoDate(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  String _fmtMajorAscii(int minor) {
    final neg = minor < 0 ? '-' : '';
    final abs = minor.abs();
    return '$neg${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
  }

  String _escapeCsvCell(String val) {
    if (val.contains(',') || val.contains('"') || val.contains('\n')) {
      return '"${val.replaceAll('"', '""')}"';
    }
    return val;
  }

  List<List<String>> _parseRfc4180Csv(String input) {
    final rows = <List<String>>[];
    final currentRow = <String>[];
    final field = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          currentRow.add(field.toString());
          field.clear();
        } else if (ch == '\r') {
          continue;
        } else if (ch == '\n') {
          currentRow.add(field.toString());
          field.clear();
          rows.add(List<String>.from(currentRow));
          currentRow.clear();
        } else {
          field.write(ch);
        }
      }
    }
    if (field.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(field.toString());
      rows.add(List<String>.from(currentRow));
    }
    return rows;
  }
}
