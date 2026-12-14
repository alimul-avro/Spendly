import '../../core/utils/date_period.dart';
import '../models/models.dart';

enum TransactionSortField {
  date,
  amount,
  type,
  account,
  category,
  description,
  createdAt,
}

enum SortDirection {
  descending,
  ascending,
}

enum ReportPeriodPreset {
  all,
  daily,
  weekly,
  monthly,
  yearly,
  custom,
}

/// Immutable state defining active filters and sorting on Transactions.
/// Shared identically by `TransactionsScreen` and `PdfReportService` so
/// "Export Current View as PDF" always matches the exact displayed dataset.
class TransactionQueryState {
  final TransactionSortField sortField;
  final SortDirection sortDirection;
  final ReportPeriodPreset periodPreset;
  final DateTime anchorDate;
  final DateTime? customStart;
  final DateTime? customEnd;
  final Set<TransactionType> selectedTypes; // empty = all types
  final String? accountId;
  final String? categoryId;
  final String? subcategoryId;
  final int? minAmountMinor;
  final int? maxAmountMinor;
  final String searchQuery;

  const TransactionQueryState({
    this.sortField = TransactionSortField.date,
    this.sortDirection = SortDirection.descending,
    this.periodPreset = ReportPeriodPreset.all,
    required this.anchorDate,
    this.customStart,
    this.customEnd,
    this.selectedTypes = const {},
    this.accountId,
    this.categoryId,
    this.subcategoryId,
    this.minAmountMinor,
    this.maxAmountMinor,
    this.searchQuery = '',
  });

  factory TransactionQueryState.initial() =>
      TransactionQueryState(anchorDate: DateTime.now());

  bool get hasActiveFilters =>
      periodPreset != ReportPeriodPreset.all ||
      selectedTypes.isNotEmpty ||
      accountId != null ||
      categoryId != null ||
      subcategoryId != null ||
      minAmountMinor != null ||
      maxAmountMinor != null ||
      searchQuery.trim().isNotEmpty;

  TransactionQueryState copyWith({
    TransactionSortField? sortField,
    SortDirection? sortDirection,
    ReportPeriodPreset? periodPreset,
    DateTime? anchorDate,
    DateTime? customStart,
    DateTime? customEnd,
    Set<TransactionType>? selectedTypes,
    String? accountId,
    bool clearAccount = false,
    String? categoryId,
    bool clearCategory = false,
    String? subcategoryId,
    bool clearSubcategory = false,
    int? minAmountMinor,
    bool clearMinAmount = false,
    int? maxAmountMinor,
    bool clearMaxAmount = false,
    String? searchQuery,
  }) {
    return TransactionQueryState(
      sortField: sortField ?? this.sortField,
      sortDirection: sortDirection ?? this.sortDirection,
      periodPreset: periodPreset ?? this.periodPreset,
      anchorDate: anchorDate ?? this.anchorDate,
      customStart: customStart ?? this.customStart,
      customEnd: customEnd ?? this.customEnd,
      selectedTypes: selectedTypes ?? this.selectedTypes,
      accountId: clearAccount ? null : (accountId ?? this.accountId),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      subcategoryId:
          clearSubcategory ? null : (subcategoryId ?? this.subcategoryId),
      minAmountMinor:
          clearMinAmount ? null : (minAmountMinor ?? this.minAmountMinor),
      maxAmountMinor:
          clearMaxAmount ? null : (maxAmountMinor ?? this.maxAmountMinor),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }

  /// Resolves the active [DatePeriod], or null when `periodPreset == all`.
  DatePeriod? resolvePeriod({int firstDayOfWeek = DateTime.monday}) {
    switch (periodPreset) {
      case ReportPeriodPreset.all:
        return null;
      case ReportPeriodPreset.daily:
        return DatePeriod.forDay(anchorDate);
      case ReportPeriodPreset.weekly:
        return DatePeriod.forWeek(anchorDate, firstDayOfWeek: firstDayOfWeek);
      case ReportPeriodPreset.monthly:
        return DatePeriod.forMonth(anchorDate.year, anchorDate.month);
      case ReportPeriodPreset.yearly:
        return DatePeriod.forYear(anchorDate.year);
      case ReportPeriodPreset.custom:
        final s = customStart ?? anchorDate;
        final e = customEnd ?? s;
        if (e.isBefore(s)) {
          return DatePeriod.forCustomRange(s, s);
        }
        return DatePeriod.forCustomRange(s, e);
    }
  }

  String sortLabel({bool isBn = false}) {
    final fieldLabel = switch (sortField) {
      TransactionSortField.date => isBn ? 'তারিখ' : 'Date',
      TransactionSortField.amount => isBn ? 'পরিমাণ' : 'Amount',
      TransactionSortField.type => isBn ? 'ধরন' : 'Type',
      TransactionSortField.account => isBn ? 'অ্যাকাউন্ট' : 'Account',
      TransactionSortField.category => isBn ? 'ক্যাটাগরি' : 'Category',
      TransactionSortField.description => isBn ? 'বিবরণ' : 'Description',
      TransactionSortField.createdAt => isBn ? 'তৈরির সময়' : 'Creation Date',
    };
    final dirLabel = switch (sortField) {
      TransactionSortField.date || TransactionSortField.createdAt =>
        sortDirection == SortDirection.descending
            ? (isBn ? 'নতুন থেকে পুরানো' : 'Newest First')
            : (isBn ? 'পুরানো থেকে নতুন' : 'Oldest First'),
      TransactionSortField.amount => sortDirection == SortDirection.descending
          ? (isBn ? 'সর্বোচ্চ থেকে সর্বনিম্ন' : 'Highest to Lowest')
          : (isBn ? 'সর্বনিম্ন থেকে সর্বোচ্চ' : 'Lowest to Highest'),
      _ => sortDirection == SortDirection.ascending
          ? (isBn ? 'ক–হ / A–Z' : 'A–Z')
          : (isBn ? 'হ–ক / Z–A' : 'Z–A'),
    };
    return '$fieldLabel — $dirLabel';
  }

  String sortFileSlug() {
    final f = switch (sortField) {
      TransactionSortField.date => 'Date',
      TransactionSortField.amount => 'Amount',
      TransactionSortField.type => 'Type',
      TransactionSortField.account => 'Account',
      TransactionSortField.category => 'Category',
      TransactionSortField.description => 'Description',
      TransactionSortField.createdAt => 'Created',
    };
    final d = switch (sortField) {
      TransactionSortField.amount =>
        sortDirection == SortDirection.descending ? 'High_to_Low' : 'Low_to_High',
      TransactionSortField.date || TransactionSortField.createdAt =>
        sortDirection == SortDirection.descending ? 'Newest_First' : 'Oldest_First',
      _ => sortDirection == SortDirection.ascending ? 'A_to_Z' : 'Z_to_A',
    };
    return '${f}_$d';
  }
}

/// Pure, presentation-side filtering & sorting engine.
/// Never alters the underlying SQLite row order.
class TransactionQueryEngine {
  const TransactionQueryEngine();

  List<MoneyTransaction> execute({
    required List<MoneyTransaction> transactions,
    required TransactionQueryState query,
    required List<Account> accounts,
    required List<Category> categories,
    String languageCode = 'en',
    int firstDayOfWeek = DateTime.monday,
  }) {
    final accMap = {for (final a in accounts) a.id: a.name};
    final catMap = {
      for (final c in categories) c.id: c.localizedName(languageCode),
    };
    final period = query.resolvePeriod(firstDayOfWeek: firstDayOfWeek);
    final qLower = query.searchQuery.trim().toLowerCase();

    final filtered = transactions.where((tx) {
      if (period != null && !period.contains(tx.occurredAt)) return false;

      if (query.selectedTypes.isNotEmpty) {
        final matchType = query.selectedTypes.any((t) {
          if (t == TransactionType.transferOut ||
              t == TransactionType.transferIn) {
            return tx.type.isTransfer;
          }
          return tx.type == t;
        });
        if (!matchType) return false;
      }

      if (query.accountId != null && tx.accountId != query.accountId) {
        return false;
      }
      if (query.categoryId != null && tx.categoryId != query.categoryId) {
        return false;
      }
      if (query.subcategoryId != null &&
          tx.subcategoryId != query.subcategoryId) {
        return false;
      }
      if (query.minAmountMinor != null &&
          tx.amountMinor < query.minAmountMinor!) {
        return false;
      }
      if (query.maxAmountMinor != null &&
          tx.amountMinor > query.maxAmountMinor!) {
        return false;
      }

      if (qLower.isNotEmpty) {
        final desc = tx.description.toLowerCase();
        final notes = tx.notes.toLowerCase();
        final acc = (accMap[tx.accountId] ?? '').toLowerCase();
        final cat = (catMap[tx.categoryId] ?? '').toLowerCase();
        if (!desc.contains(qLower) &&
            !notes.contains(qLower) &&
            !acc.contains(qLower) &&
            !cat.contains(qLower)) {
          return false;
        }
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      int cmp;
      switch (query.sortField) {
        case TransactionSortField.date:
          cmp = a.occurredAt.compareTo(b.occurredAt);
          if (cmp == 0) cmp = a.createdAt.compareTo(b.createdAt);
          break;
        case TransactionSortField.amount:
          cmp = a.amountMinor.compareTo(b.amountMinor);
          break;
        case TransactionSortField.type:
          cmp = _typeRank(a.type).compareTo(_typeRank(b.type));
          break;
        case TransactionSortField.account:
          cmp = (accMap[a.accountId] ?? '')
              .toLowerCase()
              .compareTo((accMap[b.accountId] ?? '').toLowerCase());
          break;
        case TransactionSortField.category:
          cmp = (catMap[a.categoryId] ?? '')
              .toLowerCase()
              .compareTo((catMap[b.categoryId] ?? '').toLowerCase());
          break;
        case TransactionSortField.description:
          cmp = a.description
              .toLowerCase()
              .compareTo(b.description.toLowerCase());
          break;
        case TransactionSortField.createdAt:
          cmp = a.createdAt.compareTo(b.createdAt);
          break;
      }
      if (cmp == 0) {
        cmp = a.occurredAt.compareTo(b.occurredAt);
      }
      return query.sortDirection == SortDirection.ascending ? cmp : -cmp;
    });

    return filtered;
  }

  int _typeRank(TransactionType t) => switch (t) {
        TransactionType.income => 0,
        TransactionType.expense => 1,
        TransactionType.transferOut => 2,
        TransactionType.transferIn => 3,
        TransactionType.refund => 4,
      };
}
