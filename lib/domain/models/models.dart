import '../../core/money/money_formatter.dart';

enum AccountType {
  cash('cash'),
  bank('bank'),
  mfs('mfs'),
  savings('savings'),
  custom('custom');

  final String dbValue;
  const AccountType(this.dbValue);

  static AccountType fromDb(String v) => AccountType.values.firstWhere(
        (e) => e.dbValue == v,
        orElse: () => AccountType.custom,
      );
}

enum CategoryKind {
  income('income'),
  expense('expense');

  final String dbValue;
  const CategoryKind(this.dbValue);

  static CategoryKind fromDb(String v) => v == 'income' ? income : expense;
}

enum TransactionType {
  income('income'),
  expense('expense'),
  transferOut('transfer_out'),
  transferIn('transfer_in'),
  refund('refund');

  final String dbValue;
  const TransactionType(this.dbValue);

  static TransactionType fromDb(String v) => TransactionType.values.firstWhere(
        (e) => e.dbValue == v,
        orElse: () => TransactionType.expense,
      );

  bool get isTransfer => this == transferOut || this == transferIn;
}

enum BudgetPeriodType {
  monthly('monthly'),
  weekly('weekly');

  final String dbValue;
  const BudgetPeriodType(this.dbValue);

  static BudgetPeriodType fromDb(String v) => v == 'weekly' ? weekly : monthly;
}

enum GoalStatus {
  active('active'),
  completed('completed'),
  archived('archived');

  final String dbValue;
  const GoalStatus(this.dbValue);

  static GoalStatus fromDb(String v) => GoalStatus.values.firstWhere(
        (e) => e.dbValue == v,
        orElse: () => GoalStatus.active,
      );
}

enum RecurringFrequency {
  daily('daily'),
  weekly('weekly'),
  monthly('monthly'),
  yearly('yearly');

  final String dbValue;
  const RecurringFrequency(this.dbValue);

  static RecurringFrequency fromDb(String v) =>
      RecurringFrequency.values.firstWhere(
        (e) => e.dbValue == v,
        orElse: () => RecurringFrequency.monthly,
      );
}

enum SpendlyThemeMode {
  light('light'),
  dark('dark'),
  system('system');

  final String dbValue;
  const SpendlyThemeMode(this.dbValue);

  static SpendlyThemeMode fromDb(String v) => SpendlyThemeMode.values.firstWhere(
        (e) => e.dbValue == v,
        orElse: () => SpendlyThemeMode.dark,
      );
}

class Account {
  final String id;
  final String name;
  final AccountType type;
  final String currency;
  final int openingBalanceMinor;
  final String colorHex;
  final String iconKey;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Account({
    required this.id,
    required this.name,
    required this.type,
    required this.currency,
    required this.openingBalanceMinor,
    required this.colorHex,
    required this.iconKey,
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  Account copyWith({
    String? name,
    AccountType? type,
    String? currency,
    int? openingBalanceMinor,
    String? colorHex,
    String? iconKey,
    bool? isArchived,
    DateTime? updatedAt,
  }) {
    return Account(
      id: id,
      name: name ?? this.name,
      type: type ?? this.type,
      currency: currency ?? this.currency,
      openingBalanceMinor: openingBalanceMinor ?? this.openingBalanceMinor,
      colorHex: colorHex ?? this.colorHex,
      iconKey: iconKey ?? this.iconKey,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'type': type.dbValue,
        'currency': currency,
        'opening_balance_minor': openingBalanceMinor,
        'color_hex': colorHex,
        'icon_key': iconKey,
        'is_archived': isArchived ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory Account.fromMap(Map<String, Object?> map) => Account(
        id: map['id'] as String,
        name: map['name'] as String,
        type: AccountType.fromDb(map['type'] as String),
        currency: map['currency'] as String,
        openingBalanceMinor: map['opening_balance_minor'] as int,
        colorHex: map['color_hex'] as String,
        iconKey: map['icon_key'] as String,
        isArchived: (map['is_archived'] as int) == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      );
}

class Category {
  final String id;
  final String nameEn;
  final String nameBn;
  final CategoryKind kind;
  final String colorHex;
  final String iconKey;
  final int sortOrder;
  final bool isArchived;
  final DateTime createdAt;

  const Category({
    required this.id,
    required this.nameEn,
    required this.nameBn,
    required this.kind,
    required this.colorHex,
    required this.iconKey,
    this.sortOrder = 0,
    this.isArchived = false,
    required this.createdAt,
  });

  String localizedName(String langCode) =>
      langCode == 'bn' && nameBn.trim().isNotEmpty ? nameBn : nameEn;

  Category copyWith({
    String? nameEn,
    String? nameBn,
    CategoryKind? kind,
    String? colorHex,
    String? iconKey,
    int? sortOrder,
    bool? isArchived,
  }) =>
      Category(
        id: id,
        nameEn: nameEn ?? this.nameEn,
        nameBn: nameBn ?? this.nameBn,
        kind: kind ?? this.kind,
        colorHex: colorHex ?? this.colorHex,
        iconKey: iconKey ?? this.iconKey,
        sortOrder: sortOrder ?? this.sortOrder,
        isArchived: isArchived ?? this.isArchived,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name_en': nameEn,
        'name_bn': nameBn,
        'kind': kind.dbValue,
        'color_hex': colorHex,
        'icon_key': iconKey,
        'sort_order': sortOrder,
        'is_archived': isArchived ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory Category.fromMap(Map<String, Object?> map) => Category(
        id: map['id'] as String,
        nameEn: map['name_en'] as String,
        nameBn: map['name_bn'] as String,
        kind: CategoryKind.fromDb(map['kind'] as String),
        colorHex: map['color_hex'] as String,
        iconKey: map['icon_key'] as String,
        sortOrder: map['sort_order'] as int,
        isArchived: (map['is_archived'] as int) == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );
}

class Subcategory {
  final String id;
  final String categoryId;
  final String nameEn;
  final String nameBn;
  final bool isArchived;
  final DateTime createdAt;

  const Subcategory({
    required this.id,
    required this.categoryId,
    required this.nameEn,
    required this.nameBn,
    this.isArchived = false,
    required this.createdAt,
  });

  String localizedName(String langCode) =>
      langCode == 'bn' && nameBn.trim().isNotEmpty ? nameBn : nameEn;

  Map<String, Object?> toMap() => {
        'id': id,
        'category_id': categoryId,
        'name_en': nameEn,
        'name_bn': nameBn,
        'is_archived': isArchived ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory Subcategory.fromMap(Map<String, Object?> map) => Subcategory(
        id: map['id'] as String,
        categoryId: map['category_id'] as String,
        nameEn: map['name_en'] as String,
        nameBn: map['name_bn'] as String,
        isArchived: (map['is_archived'] as int) == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );
}

class MoneyTransaction {
  final String id;
  final TransactionType type;
  final int amountMinor; // Always > 0
  final String currency;
  final String accountId;
  final String? categoryId;
  final String? subcategoryId;
  final DateTime occurredAt;
  final String description;
  final String notes;
  final String? attachmentPath;
  final String? recurringRuleId;
  final String? transferGroupId;
  final String? counterAccountId;
  final int? exchangeRateMicros;
  final int feeMinor;
  final int? reportingAmountMinor;
  final String? reportingCurrency;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MoneyTransaction({
    required this.id,
    required this.type,
    required this.amountMinor,
    required this.currency,
    required this.accountId,
    this.categoryId,
    this.subcategoryId,
    required this.occurredAt,
    required this.description,
    this.notes = '',
    this.attachmentPath,
    this.recurringRuleId,
    this.transferGroupId,
    this.counterAccountId,
    this.exchangeRateMicros,
    this.feeMinor = 0,
    this.reportingAmountMinor,
    this.reportingCurrency,
    required this.createdAt,
    required this.updatedAt,
  });

  MoneyTransaction copyWith({
    TransactionType? type,
    int? amountMinor,
    String? currency,
    String? accountId,
    String? categoryId,
    String? subcategoryId,
    DateTime? occurredAt,
    String? description,
    String? notes,
    String? attachmentPath,
    String? recurringRuleId,
    String? transferGroupId,
    String? counterAccountId,
    int? exchangeRateMicros,
    int? feeMinor,
    int? reportingAmountMinor,
    String? reportingCurrency,
    DateTime? updatedAt,
  }) =>
      MoneyTransaction(
        id: id,
        type: type ?? this.type,
        amountMinor: amountMinor ?? this.amountMinor,
        currency: currency ?? this.currency,
        accountId: accountId ?? this.accountId,
        categoryId: categoryId ?? this.categoryId,
        subcategoryId: subcategoryId ?? this.subcategoryId,
        occurredAt: occurredAt ?? this.occurredAt,
        description: description ?? this.description,
        notes: notes ?? this.notes,
        attachmentPath: attachmentPath ?? this.attachmentPath,
        recurringRuleId: recurringRuleId ?? this.recurringRuleId,
        transferGroupId: transferGroupId ?? this.transferGroupId,
        counterAccountId: counterAccountId ?? this.counterAccountId,
        exchangeRateMicros: exchangeRateMicros ?? this.exchangeRateMicros,
        feeMinor: feeMinor ?? this.feeMinor,
        reportingAmountMinor: reportingAmountMinor ?? this.reportingAmountMinor,
        reportingCurrency: reportingCurrency ?? this.reportingCurrency,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.dbValue,
        'amount_minor': amountMinor,
        'currency': currency,
        'account_id': accountId,
        'category_id': categoryId,
        'subcategory_id': subcategoryId,
        'occurred_at': occurredAt.millisecondsSinceEpoch,
        'description': description,
        'notes': notes,
        'attachment_path': attachmentPath,
        'recurring_rule_id': recurringRuleId,
        'transfer_group_id': transferGroupId,
        'counter_account_id': counterAccountId,
        'exchange_rate_micros': exchangeRateMicros,
        'fee_minor': feeMinor,
        'reporting_amount_minor': reportingAmountMinor,
        'reporting_currency': reportingCurrency,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory MoneyTransaction.fromMap(Map<String, Object?> map) =>
      MoneyTransaction(
        id: map['id'] as String,
        type: TransactionType.fromDb(map['type'] as String),
        amountMinor: map['amount_minor'] as int,
        currency: map['currency'] as String,
        accountId: map['account_id'] as String,
        categoryId: map['category_id'] as String?,
        subcategoryId: map['subcategory_id'] as String?,
        occurredAt:
            DateTime.fromMillisecondsSinceEpoch(map['occurred_at'] as int),
        description: (map['description'] as String?) ?? '',
        notes: (map['notes'] as String?) ?? '',
        attachmentPath: map['attachment_path'] as String?,
        recurringRuleId: map['recurring_rule_id'] as String?,
        transferGroupId: map['transfer_group_id'] as String?,
        counterAccountId: map['counter_account_id'] as String?,
        exchangeRateMicros: map['exchange_rate_micros'] as int?,
        feeMinor: (map['fee_minor'] as int?) ?? 0,
        reportingAmountMinor: map['reporting_amount_minor'] as int?,
        reportingCurrency: map['reporting_currency'] as String?,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      );
}

class Budget {
  final String id;
  final String? categoryId; // null = overall spending limit
  final BudgetPeriodType periodType;
  final int limitMinor;
  final String currency;
  final bool rolloverEnabled;
  final DateTime startDate;
  final bool isActive;
  final DateTime createdAt;

  const Budget({
    required this.id,
    this.categoryId,
    required this.periodType,
    required this.limitMinor,
    required this.currency,
    this.rolloverEnabled = false,
    required this.startDate,
    this.isActive = true,
    required this.createdAt,
  });

  Budget copyWith({
    String? categoryId,
    BudgetPeriodType? periodType,
    int? limitMinor,
    String? currency,
    bool? rolloverEnabled,
    DateTime? startDate,
    bool? isActive,
  }) =>
      Budget(
        id: id,
        categoryId: categoryId ?? this.categoryId,
        periodType: periodType ?? this.periodType,
        limitMinor: limitMinor ?? this.limitMinor,
        currency: currency ?? this.currency,
        rolloverEnabled: rolloverEnabled ?? this.rolloverEnabled,
        startDate: startDate ?? this.startDate,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'category_id': categoryId,
        'period_type': periodType.dbValue,
        'limit_minor': limitMinor,
        'currency': currency,
        'rollover_enabled': rolloverEnabled ? 1 : 0,
        'start_date': startDate.millisecondsSinceEpoch,
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory Budget.fromMap(Map<String, Object?> map) => Budget(
        id: map['id'] as String,
        categoryId: map['category_id'] as String?,
        periodType: BudgetPeriodType.fromDb(map['period_type'] as String),
        limitMinor: map['limit_minor'] as int,
        currency: map['currency'] as String,
        rolloverEnabled: (map['rollover_enabled'] as int) == 1,
        startDate:
            DateTime.fromMillisecondsSinceEpoch(map['start_date'] as int),
        isActive: (map['is_active'] as int) == 1,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );
}

class SavingsGoal {
  final String id;
  final String name;
  final int targetMinor;
  final String currency;
  final DateTime? targetDate;
  final String? linkedAccountId;
  final GoalStatus status;
  final String colorHex;
  final String iconKey;
  final DateTime createdAt;

  const SavingsGoal({
    required this.id,
    required this.name,
    required this.targetMinor,
    required this.currency,
    this.targetDate,
    this.linkedAccountId,
    this.status = GoalStatus.active,
    required this.colorHex,
    required this.iconKey,
    required this.createdAt,
  });

  SavingsGoal copyWith({
    String? name,
    int? targetMinor,
    String? currency,
    DateTime? targetDate,
    String? linkedAccountId,
    GoalStatus? status,
    String? colorHex,
    String? iconKey,
  }) =>
      SavingsGoal(
        id: id,
        name: name ?? this.name,
        targetMinor: targetMinor ?? this.targetMinor,
        currency: currency ?? this.currency,
        targetDate: targetDate ?? this.targetDate,
        linkedAccountId: linkedAccountId ?? this.linkedAccountId,
        status: status ?? this.status,
        colorHex: colorHex ?? this.colorHex,
        iconKey: iconKey ?? this.iconKey,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'target_minor': targetMinor,
        'currency': currency,
        'target_date': targetDate?.millisecondsSinceEpoch,
        'linked_account_id': linkedAccountId,
        'status': status.dbValue,
        'color_hex': colorHex,
        'icon_key': iconKey,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory SavingsGoal.fromMap(Map<String, Object?> map) => SavingsGoal(
        id: map['id'] as String,
        name: map['name'] as String,
        targetMinor: map['target_minor'] as int,
        currency: map['currency'] as String,
        targetDate: map['target_date'] != null
            ? DateTime.fromMillisecondsSinceEpoch(map['target_date'] as int)
            : null,
        linkedAccountId: map['linked_account_id'] as String?,
        status: GoalStatus.fromDb(map['status'] as String),
        colorHex: map['color_hex'] as String,
        iconKey: map['icon_key'] as String,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );
}

class GoalContribution {
  final String id;
  final String goalId;
  final String? accountId;
  final String? transactionId;
  final int amountMinor;
  final String currency;
  final DateTime contributedAt;
  final String note;
  final DateTime createdAt;

  const GoalContribution({
    required this.id,
    required this.goalId,
    this.accountId,
    this.transactionId,
    required this.amountMinor,
    required this.currency,
    required this.contributedAt,
    this.note = '',
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'goal_id': goalId,
        'account_id': accountId,
        'transaction_id': transactionId,
        'amount_minor': amountMinor,
        'currency': currency,
        'contributed_at': contributedAt.millisecondsSinceEpoch,
        'note': note,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory GoalContribution.fromMap(Map<String, Object?> map) =>
      GoalContribution(
        id: map['id'] as String,
        goalId: map['goal_id'] as String,
        accountId: map['account_id'] as String?,
        transactionId: map['transaction_id'] as String?,
        amountMinor: map['amount_minor'] as int,
        currency: map['currency'] as String,
        contributedAt:
            DateTime.fromMillisecondsSinceEpoch(map['contributed_at'] as int),
        note: (map['note'] as String?) ?? '',
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );
}

class RecurringRule {
  final String id;
  final String title;
  final TransactionType type; // income or expense
  final int amountMinor;
  final String currency;
  final String accountId;
  final String? categoryId;
  final String? subcategoryId;
  final RecurringFrequency frequency;
  final int intervalCount;
  final DateTime nextRunAt;
  final DateTime? lastRunAt;
  final DateTime? endAt;
  final bool isActive;
  final String notes;
  final DateTime createdAt;

  const RecurringRule({
    required this.id,
    required this.title,
    required this.type,
    required this.amountMinor,
    required this.currency,
    required this.accountId,
    this.categoryId,
    this.subcategoryId,
    required this.frequency,
    this.intervalCount = 1,
    required this.nextRunAt,
    this.lastRunAt,
    this.endAt,
    this.isActive = true,
    this.notes = '',
    required this.createdAt,
  });

  DateTime computeNextOccurrence(DateTime from) {
    switch (frequency) {
      case RecurringFrequency.daily:
        return DateTime(
            from.year, from.month, from.day + intervalCount, from.hour, from.minute);
      case RecurringFrequency.weekly:
        return DateTime(
            from.year, from.month, from.day + (7 * intervalCount), from.hour, from.minute);
      case RecurringFrequency.monthly:
        return DateTime(
            from.year, from.month + intervalCount, from.day, from.hour, from.minute);
      case RecurringFrequency.yearly:
        return DateTime(
            from.year + intervalCount, from.month, from.day, from.hour, from.minute);
    }
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'type': type.dbValue,
        'amount_minor': amountMinor,
        'currency': currency,
        'account_id': accountId,
        'category_id': categoryId,
        'subcategory_id': subcategoryId,
        'frequency': frequency.dbValue,
        'interval_count': intervalCount,
        'next_run_at': nextRunAt.millisecondsSinceEpoch,
        'last_run_at': lastRunAt?.millisecondsSinceEpoch,
        'end_at': endAt?.millisecondsSinceEpoch,
        'is_active': isActive ? 1 : 0,
        'notes': notes,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory RecurringRule.fromMap(Map<String, Object?> map) => RecurringRule(
        id: map['id'] as String,
        title: map['title'] as String,
        type: TransactionType.fromDb(map['type'] as String),
        amountMinor: map['amount_minor'] as int,
        currency: map['currency'] as String,
        accountId: map['account_id'] as String,
        categoryId: map['category_id'] as String?,
        subcategoryId: map['subcategory_id'] as String?,
        frequency: RecurringFrequency.fromDb(map['frequency'] as String),
        intervalCount: map['interval_count'] as int,
        nextRunAt:
            DateTime.fromMillisecondsSinceEpoch(map['next_run_at'] as int),
        lastRunAt: map['last_run_at'] != null
            ? DateTime.fromMillisecondsSinceEpoch(map['last_run_at'] as int)
            : null,
        endAt: map['end_at'] != null
            ? DateTime.fromMillisecondsSinceEpoch(map['end_at'] as int)
            : null,
        isActive: (map['is_active'] as int) == 1,
        notes: (map['notes'] as String?) ?? '',
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );
}

class ExchangeRateRecord {
  final String id;
  final String fromCurrency;
  final String toCurrency;
  final int rateMicros;
  final DateTime effectiveDate;
  final String note;
  final DateTime createdAt;

  const ExchangeRateRecord({
    required this.id,
    required this.fromCurrency,
    required this.toCurrency,
    required this.rateMicros,
    required this.effectiveDate,
    this.note = '',
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'from_currency': fromCurrency,
        'to_currency': toCurrency,
        'rate_micros': rateMicros,
        'effective_date': effectiveDate.millisecondsSinceEpoch,
        'note': note,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory ExchangeRateRecord.fromMap(Map<String, Object?> map) =>
      ExchangeRateRecord(
        id: map['id'] as String,
        fromCurrency: map['from_currency'] as String,
        toCurrency: map['to_currency'] as String,
        rateMicros: map['rate_micros'] as int,
        effectiveDate:
            DateTime.fromMillisecondsSinceEpoch(map['effective_date'] as int),
        note: (map['note'] as String?) ?? '',
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );
}

class AppSettingsState {
  final SpendlyThemeMode themeMode;
  final bool lowGpuSolidMode;
  final bool reducedMotion;
  final String languageCode; // 'en' or 'bn'
  final NumeralScript numeralScript;
  final String reportingCurrency; // default 'BDT'
  final NumberGroupingStyle groupingStyle;
  final int firstDayOfWeek; // DateTime.monday (1) .. DateTime.sunday (7)
  final String? linkedBackupPath;
  final bool linkedBackupAutoUpdate;
  final int linkedBackupRevision;
  final DateTime? linkedBackupUpdatedAt;

  const AppSettingsState({
    this.themeMode = SpendlyThemeMode.dark,
    this.lowGpuSolidMode = false,
    this.reducedMotion = false,
    this.languageCode = 'en',
    this.numeralScript = NumeralScript.english,
    this.reportingCurrency = 'BDT',
    this.groupingStyle = NumberGroupingStyle.lakhCrore,
    this.firstDayOfWeek = DateTime.monday,
    this.linkedBackupPath,
    this.linkedBackupAutoUpdate = true,
    this.linkedBackupRevision = 0,
    this.linkedBackupUpdatedAt,
  });

  AppSettingsState copyWith({
    SpendlyThemeMode? themeMode,
    bool? lowGpuSolidMode,
    bool? reducedMotion,
    String? languageCode,
    NumeralScript? numeralScript,
    String? reportingCurrency,
    NumberGroupingStyle? groupingStyle,
    int? firstDayOfWeek,
    String? linkedBackupPath,
    bool clearLinkedBackupPath = false,
    bool? linkedBackupAutoUpdate,
    int? linkedBackupRevision,
    DateTime? linkedBackupUpdatedAt,
    bool clearLinkedBackupUpdatedAt = false,
  }) =>
      AppSettingsState(
        themeMode: themeMode ?? this.themeMode,
        lowGpuSolidMode: lowGpuSolidMode ?? this.lowGpuSolidMode,
        reducedMotion: reducedMotion ?? this.reducedMotion,
        languageCode: languageCode ?? this.languageCode,
        numeralScript: numeralScript ?? this.numeralScript,
        reportingCurrency: reportingCurrency ?? this.reportingCurrency,
        groupingStyle: groupingStyle ?? this.groupingStyle,
        firstDayOfWeek: firstDayOfWeek ?? this.firstDayOfWeek,
        linkedBackupPath: clearLinkedBackupPath
            ? null
            : (linkedBackupPath ?? this.linkedBackupPath),
        linkedBackupAutoUpdate:
            linkedBackupAutoUpdate ?? this.linkedBackupAutoUpdate,
        linkedBackupRevision: linkedBackupRevision ?? this.linkedBackupRevision,
        linkedBackupUpdatedAt: clearLinkedBackupUpdatedAt
            ? null
            : (linkedBackupUpdatedAt ?? this.linkedBackupUpdatedAt),
      );
}

class ImportHistoryRecord {
  final String id;
  final String sourceType;
  final String sourceName;
  final int totalRows;
  final int importedRows;
  final int skippedDuplicates;
  final int failedRows;
  final DateTime importedAt;

  const ImportHistoryRecord({
    required this.id,
    required this.sourceType,
    required this.sourceName,
    required this.totalRows,
    required this.importedRows,
    required this.skippedDuplicates,
    required this.failedRows,
    required this.importedAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'source_type': sourceType,
        'source_name': sourceName,
        'total_rows': totalRows,
        'imported_rows': importedRows,
        'skipped_duplicates': skippedDuplicates,
        'failed_rows': failedRows,
        'imported_at': importedAt.millisecondsSinceEpoch,
      };

  factory ImportHistoryRecord.fromMap(Map<String, Object?> map) =>
      ImportHistoryRecord(
        id: map['id'] as String,
        sourceType: map['source_type'] as String,
        sourceName: map['source_name'] as String,
        totalRows: map['total_rows'] as int,
        importedRows: map['imported_rows'] as int,
        skippedDuplicates: map['skipped_duplicates'] as int,
        failedRows: map['failed_rows'] as int,
        importedAt:
            DateTime.fromMillisecondsSinceEpoch(map['imported_at'] as int),
      );
}

class BackupMetadataRecord {
  final String id;
  final String fileName;
  final String filePath;
  final int schemaVersion;
  final int sizeBytes;
  final String checksumSha256;
  final bool isEncrypted;
  final DateTime createdAt;

  const BackupMetadataRecord({
    required this.id,
    required this.fileName,
    required this.filePath,
    required this.schemaVersion,
    required this.sizeBytes,
    required this.checksumSha256,
    required this.isEncrypted,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'file_name': fileName,
        'file_path': filePath,
        'schema_version': schemaVersion,
        'size_bytes': sizeBytes,
        'checksum_sha256': checksumSha256,
        'is_encrypted': isEncrypted ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory BackupMetadataRecord.fromMap(Map<String, Object?> map) =>
      BackupMetadataRecord(
        id: map['id'] as String,
        fileName: map['file_name'] as String,
        filePath: map['file_path'] as String,
        schemaVersion: map['schema_version'] as int,
        sizeBytes: map['size_bytes'] as int,
        checksumSha256: map['checksum_sha256'] as String,
        isEncrypted: (map['is_encrypted'] as int) == 1,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );
}
