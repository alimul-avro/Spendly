import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../../core/money/currency.dart';
import '../../core/money/money_formatter.dart';
import '../../data/db/app_database.dart';
import '../../domain/models/models.dart';
import '../../domain/services/financial_engine.dart';

/// Unified, transactional SQLite repository layer for Spendly.
/// All presentation widgets access data exclusively through Riverpod providers
/// backed by this repository—never executing raw SQL from UI code.
class SpendlyRepository {
  final AppDatabase appDatabase;
  final FinancialEngine engine;
  final Uuid _uuid;

  SpendlyRepository({
    required this.appDatabase,
    this.engine = const FinancialEngine(),
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  Future<Database> get _db => appDatabase.database;

  // ---------------------------------------------------------------------------
  // ACCOUNTS
  // ---------------------------------------------------------------------------

  Future<List<Account>> getAccounts({bool includeArchived = true}) async {
    final db = await _db;
    final rows = await db.query(
      'accounts',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'is_archived ASC, created_at ASC',
    );
    return rows.map(Account.fromMap).toList();
  }

  Future<Account> createAccount({
    required String name,
    required AccountType type,
    required String currency,
    required int openingBalanceMinor,
    String colorHex = '#10B981',
    String iconKey = 'account_balance_wallet',
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Account name cannot be empty.');
    }
    final now = DateTime.now();
    final acc = Account(
      id: _uuid.v4(),
      name: trimmed,
      type: type,
      currency: currency.toUpperCase(),
      openingBalanceMinor: openingBalanceMinor,
      colorHex: colorHex,
      iconKey: iconKey,
      isArchived: false,
      createdAt: now,
      updatedAt: now,
    );
    final db = await _db;
    await db.insert('accounts', acc.toMap());
    return acc;
  }

  Future<void> updateAccount(Account account) async {
    if (account.name.trim().isEmpty) {
      throw ArgumentError('Account name cannot be empty.');
    }
    final db = await _db;
    final updated = account.copyWith(updatedAt: DateTime.now());
    await db.update(
      'accounts',
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [account.id],
    );
  }

  Future<void> setAccountArchived(String accountId, bool archived) async {
    final db = await _db;
    await db.update(
      'accounts',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [accountId],
    );
  }

  /// Safely deletes an account ONLY if it has zero transactions.
  /// Otherwise throws [StateError] directing caller to archive the account so
  /// historical transaction data is never silently destroyed.
  Future<void> deleteAccountSafely(String accountId) async {
    final db = await _db;
    final count = (await db.rawQuery(
      'SELECT COUNT(*) as c FROM transactions WHERE account_id = ? OR counter_account_id = ?',
      [accountId, accountId],
    ))
        .first['c'] as int;
    if (count > 0) {
      throw StateError(
        'Cannot delete an account with $count existing transactions. Archive it instead to preserve history.',
      );
    }
    await db.delete('accounts', where: 'id = ?', whereArgs: [accountId]);
  }

  // ---------------------------------------------------------------------------
  // CATEGORIES & SUBCATEGORIES
  // ---------------------------------------------------------------------------

  Future<List<Category>> getCategories({
    CategoryKind? kind,
    bool includeArchived = true,
  }) async {
    final db = await _db;
    final whereParts = <String>[];
    final args = <Object?>[];
    if (kind != null) {
      whereParts.add('kind = ?');
      args.add(kind.dbValue);
    }
    if (!includeArchived) {
      whereParts.add('is_archived = 0');
    }
    final rows = await db.query(
      'categories',
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'kind ASC, sort_order ASC, name_en ASC',
    );
    return rows.map(Category.fromMap).toList();
  }

  Future<Category> createCategory({
    required String nameEn,
    required String nameBn,
    required CategoryKind kind,
    required String colorHex,
    required String iconKey,
  }) async {
    if (nameEn.trim().isEmpty) {
      throw ArgumentError('Category English name is required.');
    }
    final db = await _db;
    final cat = Category(
      id: _uuid.v4(),
      nameEn: nameEn.trim(),
      nameBn: nameBn.trim().isEmpty ? nameEn.trim() : nameBn.trim(),
      kind: kind,
      colorHex: colorHex,
      iconKey: iconKey,
      sortOrder: 99,
      createdAt: DateTime.now(),
    );
    await db.insert('categories', cat.toMap());
    return cat;
  }

  Future<void> updateCategory(Category category) async {
    final db = await _db;
    await db.update(
      'categories',
      category.toMap(),
      where: 'id = ?',
      whereArgs: [category.id],
    );
  }

  Future<void> setCategoryArchived(String categoryId, bool archived) async {
    final db = await _db;
    await db.update(
      'categories',
      {'is_archived': archived ? 1 : 0},
      where: 'id = ?',
      whereArgs: [categoryId],
    );
  }

  Future<List<Subcategory>> getSubcategories({String? categoryId}) async {
    final db = await _db;
    final rows = await db.query(
      'subcategories',
      where: categoryId != null ? 'category_id = ?' : null,
      whereArgs: categoryId != null ? [categoryId] : null,
      orderBy: 'name_en ASC',
    );
    return rows.map(Subcategory.fromMap).toList();
  }

  Future<Subcategory> createSubcategory({
    required String categoryId,
    required String nameEn,
    required String nameBn,
  }) async {
    if (nameEn.trim().isEmpty) {
      throw ArgumentError('Subcategory name is required.');
    }
    final db = await _db;
    final sub = Subcategory(
      id: _uuid.v4(),
      categoryId: categoryId,
      nameEn: nameEn.trim(),
      nameBn: nameBn.trim().isEmpty ? nameEn.trim() : nameBn.trim(),
      createdAt: DateTime.now(),
    );
    await db.insert('subcategories', sub.toMap());
    return sub;
  }

  // ---------------------------------------------------------------------------
  // TRANSACTIONS (INCOME, EXPENSE, REFUND, TRANSFER, CROSS-CURRENCY TRANSFER)
  // ---------------------------------------------------------------------------

  Future<List<MoneyTransaction>> getTransactions() async {
    final db = await _db;
    final rows = await db.query(
      'transactions',
      orderBy: 'occurred_at DESC, created_at DESC',
    );
    return rows.map(MoneyTransaction.fromMap).toList();
  }

  /// Adds an Income, Expense, or Refund transaction with locked historical
  /// reporting-currency conversion when applicable.
  Future<MoneyTransaction> addStandardTransaction({
    String? id,
    required TransactionType type,
    required int amountMinor,
    required String accountId,
    String? categoryId,
    String? subcategoryId,
    required DateTime occurredAt,
    required String description,
    String notes = '',
    String? attachmentPath,
    String? recurringRuleId,
    String? reportingCurrency,
  }) async {
    if (type.isTransfer) {
      throw ArgumentError('Use addTransfer() for account transfers.');
    }
    if (amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be greater than zero.');
    }

    final db = await _db;
    final accRows =
        await db.query('accounts', where: 'id = ?', whereArgs: [accountId]);
    if (accRows.isEmpty) {
      throw ArgumentError('Selected account does not exist.');
    }
    final account = Account.fromMap(accRows.first);
    final settings = await getSettings();
    final repCurrency =
        (reportingCurrency ?? settings.reportingCurrency).toUpperCase();

    int? repAmountMinor;
    int? appliedRate;
    if (account.currency.toUpperCase() == repCurrency) {
      repAmountMinor = amountMinor;
      appliedRate = MoneyMath.rateScale;
    } else {
      final rates = await getExchangeRates();
      final conv = engine.convertAmount(
        amountMinor: amountMinor,
        fromCurrency: account.currency,
        targetCurrency: repCurrency,
        asOf: occurredAt,
        rates: rates,
      );
      if (!conv.missingRate) {
        repAmountMinor = conv.convertedMinor;
        appliedRate = conv.appliedRateMicros;
      }
    }

    final now = DateTime.now();
    final tx = MoneyTransaction(
      id: id ?? _uuid.v4(),
      type: type,
      amountMinor: amountMinor,
      currency: account.currency,
      accountId: accountId,
      categoryId: categoryId,
      subcategoryId: subcategoryId,
      occurredAt: occurredAt,
      description: description.trim(),
      notes: notes.trim(),
      attachmentPath: attachmentPath,
      recurringRuleId: recurringRuleId,
      exchangeRateMicros: appliedRate,
      reportingAmountMinor: repAmountMinor,
      reportingCurrency: repAmountMinor != null ? repCurrency : null,
      createdAt: now,
      updatedAt: now,
    );

    await db.insert('transactions', tx.toMap());
    return tx;
  }

  /// Creates an atomic linked transfer between [fromAccountId] and [toAccountId].
  /// Supports both same-currency and cross-currency transfers with permanent
  /// source amount, destination amount, exchange rate, and optional fee storage.
  Future<(MoneyTransaction outTx, MoneyTransaction inTx)> addTransfer({
    required String fromAccountId,
    required String toAccountId,
    required int sourceAmountMinor,
    int? destinationAmountMinor,
    int? exchangeRateMicros,
    int feeMinor = 0,
    required DateTime occurredAt,
    String description = 'Account Transfer',
    String notes = '',
  }) async {
    if (fromAccountId == toAccountId) {
      throw ArgumentError('Source and destination accounts must be different.');
    }
    if (sourceAmountMinor <= 0) {
      throw ArgumentError('Transfer amount must be greater than zero.');
    }
    if (feeMinor < 0) {
      throw ArgumentError('Transfer fee cannot be negative.');
    }

    final db = await _db;
    final fromRows = await db
        .query('accounts', where: 'id = ?', whereArgs: [fromAccountId]);
    final toRows =
        await db.query('accounts', where: 'id = ?', whereArgs: [toAccountId]);
    if (fromRows.isEmpty || toRows.isEmpty) {
      throw ArgumentError('Both source and destination accounts must exist.');
    }
    final fromAcc = Account.fromMap(fromRows.first);
    final toAcc = Account.fromMap(toRows.first);

    final sameCurrency =
        fromAcc.currency.toUpperCase() == toAcc.currency.toUpperCase();

    late final int destMinor;
    late final int rateMicros;
    if (sameCurrency) {
      destMinor = sourceAmountMinor;
      rateMicros = MoneyMath.rateScale;
    } else {
      if (destinationAmountMinor != null && destinationAmountMinor > 0) {
        destMinor = destinationAmountMinor;
        if (exchangeRateMicros != null && exchangeRateMicros > 0) {
          rateMicros = exchangeRateMicros;
        } else {
          // Derive exact effective rate: round(dest * 10^6 / source)
          final num = BigInt.from(destMinor) * BigInt.from(MoneyMath.rateScale);
          final den = BigInt.from(sourceAmountMinor);
          rateMicros = ((num + (den ~/ BigInt.two)) ~/ den).toInt();
        }
      } else if (exchangeRateMicros != null && exchangeRateMicros > 0) {
        rateMicros = exchangeRateMicros;
        destMinor = MoneyMath.convertMinor(
          amountMinor: sourceAmountMinor,
          rateMicros: rateMicros,
        );
      } else {
        throw ArgumentError(
          'Cross-currency transfers require either a destination amount or exchange rate.',
        );
      }
    }

    final groupId = _uuid.v4();
    final now = DateTime.now();
    final cleanDesc =
        description.trim().isEmpty ? 'Transfer: ${fromAcc.name} → ${toAcc.name}' : description.trim();

    final outTx = MoneyTransaction(
      id: _uuid.v4(),
      type: TransactionType.transferOut,
      amountMinor: sourceAmountMinor,
      currency: fromAcc.currency,
      accountId: fromAccountId,
      counterAccountId: toAccountId,
      transferGroupId: groupId,
      exchangeRateMicros: rateMicros,
      feeMinor: feeMinor,
      occurredAt: occurredAt,
      description: cleanDesc,
      notes: notes.trim(),
      createdAt: now,
      updatedAt: now,
    );

    final inTx = MoneyTransaction(
      id: _uuid.v4(),
      type: TransactionType.transferIn,
      amountMinor: destMinor,
      currency: toAcc.currency,
      accountId: toAccountId,
      counterAccountId: fromAccountId,
      transferGroupId: groupId,
      exchangeRateMicros: rateMicros,
      feeMinor: 0,
      occurredAt: occurredAt,
      description: cleanDesc,
      notes: notes.trim(),
      createdAt: now,
      updatedAt: now,
    );

    await db.transaction((txn) async {
      await txn.insert('transactions', outTx.toMap());
      await txn.insert('transactions', inTx.toMap());
    });

    return (outTx, inTx);
  }

  Future<void> updateTransaction(MoneyTransaction tx) async {
    if (tx.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be greater than zero.');
    }
    final db = await _db;
    final updated = tx.copyWith(updatedAt: DateTime.now());
    await db.update(
      'transactions',
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [tx.id],
    );
  }

  /// Atomically deletes a transaction. If it belongs to a transfer pair,
  /// deletes both legs together to prevent corrupted balances.
  Future<void> deleteTransaction(String transactionId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [transactionId],
      );
      if (rows.isEmpty) return;
      final groupId = rows.first['transfer_group_id'] as String?;
      if (groupId != null && groupId.isNotEmpty) {
        await txn.delete(
          'transactions',
          where: 'transfer_group_id = ?',
          whereArgs: [groupId],
        );
      } else {
        await txn.delete(
          'transactions',
          where: 'id = ?',
          whereArgs: [transactionId],
        );
      }
    });
  }

  Future<MoneyTransaction> duplicateTransaction(MoneyTransaction source) async {
    if (source.type.isTransfer && source.counterAccountId != null) {
      final pair = await addTransfer(
        fromAccountId: source.type == TransactionType.transferOut
            ? source.accountId
            : source.counterAccountId!,
        toAccountId: source.type == TransactionType.transferOut
            ? source.counterAccountId!
            : source.accountId,
        sourceAmountMinor: source.amountMinor,
        exchangeRateMicros: source.exchangeRateMicros,
        feeMinor: source.feeMinor,
        occurredAt: DateTime.now(),
        description: '${source.description} (Copy)',
        notes: source.notes,
      );
      return pair.$1;
    }
    return addStandardTransaction(
      type: source.type,
      amountMinor: source.amountMinor,
      accountId: source.accountId,
      categoryId: source.categoryId,
      subcategoryId: source.subcategoryId,
      occurredAt: DateTime.now(),
      description: '${source.description} (Copy)',
      notes: source.notes,
    );
  }

  // ---------------------------------------------------------------------------
  // BUDGETS
  // ---------------------------------------------------------------------------

  Future<List<Budget>> getBudgets({bool activeOnly = false}) async {
    final db = await _db;
    final rows = await db.query(
      'budgets',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: 'created_at DESC',
    );
    return rows.map(Budget.fromMap).toList();
  }

  Future<Budget> createBudget({
    String? categoryId,
    required BudgetPeriodType periodType,
    required int limitMinor,
    required String currency,
    bool rolloverEnabled = false,
    DateTime? startDate,
  }) async {
    if (limitMinor <= 0) {
      throw ArgumentError('Budget limit must be greater than zero.');
    }
    final now = DateTime.now();
    final budget = Budget(
      id: _uuid.v4(),
      categoryId: categoryId,
      periodType: periodType,
      limitMinor: limitMinor,
      currency: currency.toUpperCase(),
      rolloverEnabled: rolloverEnabled,
      startDate: startDate ?? DateTime(now.year, now.month, 1),
      isActive: true,
      createdAt: now,
    );
    final db = await _db;
    await db.insert('budgets', budget.toMap());
    return budget;
  }

  Future<void> updateBudget(Budget budget) async {
    final db = await _db;
    await db.update(
      'budgets',
      budget.toMap(),
      where: 'id = ?',
      whereArgs: [budget.id],
    );
  }

  Future<void> deleteBudget(String budgetId) async {
    final db = await _db;
    await db.delete('budgets', where: 'id = ?', whereArgs: [budgetId]);
  }

  // ---------------------------------------------------------------------------
  // SAVINGS GOALS & CONTRIBUTIONS
  // ---------------------------------------------------------------------------

  Future<List<SavingsGoal>> getSavingsGoals() async {
    final db = await _db;
    final rows = await db.query('savings_goals', orderBy: 'created_at DESC');
    return rows.map(SavingsGoal.fromMap).toList();
  }

  Future<List<GoalContribution>> getGoalContributions({String? goalId}) async {
    final db = await _db;
    final rows = await db.query(
      'goal_contributions',
      where: goalId != null ? 'goal_id = ?' : null,
      whereArgs: goalId != null ? [goalId] : null,
      orderBy: 'contributed_at DESC',
    );
    return rows.map(GoalContribution.fromMap).toList();
  }

  Future<SavingsGoal> createSavingsGoal({
    required String name,
    required int targetMinor,
    required String currency,
    DateTime? targetDate,
    String? linkedAccountId,
    String colorHex = '#10B981',
    String iconKey = 'savings',
  }) async {
    if (name.trim().isEmpty) {
      throw ArgumentError('Goal name cannot be empty.');
    }
    if (targetMinor <= 0) {
      throw ArgumentError('Goal target must be greater than zero.');
    }
    final goal = SavingsGoal(
      id: _uuid.v4(),
      name: name.trim(),
      targetMinor: targetMinor,
      currency: currency.toUpperCase(),
      targetDate: targetDate,
      linkedAccountId: linkedAccountId,
      status: GoalStatus.active,
      colorHex: colorHex,
      iconKey: iconKey,
      createdAt: DateTime.now(),
    );
    final db = await _db;
    await db.insert('savings_goals', goal.toMap());
    return goal;
  }

  /// Records a contribution toward a savings goal.
  /// - Does NOT create artificial income.
  /// - If [fromAccountId] and the goal's [linkedAccountId] are different accounts,
  ///   optionally performs a real transfer between them so money is moved cleanly
  ///   without double-counting wealth.
  Future<GoalContribution> addGoalContribution({
    required String goalId,
    required int amountMinor,
    required String currency,
    String? fromAccountId,
    bool transferToLinkedAccount = false,
    DateTime? contributedAt,
    String note = '',
  }) async {
    if (amountMinor <= 0) {
      throw ArgumentError('Contribution amount must be greater than zero.');
    }
    final db = await _db;
    final goalRows =
        await db.query('savings_goals', where: 'id = ?', whereArgs: [goalId]);
    if (goalRows.isEmpty) {
      throw ArgumentError('Savings goal not found.');
    }
    final goal = SavingsGoal.fromMap(goalRows.first);
    final when = contributedAt ?? DateTime.now();

    String? linkedTxId;
    if (transferToLinkedAccount &&
        fromAccountId != null &&
        goal.linkedAccountId != null &&
        fromAccountId != goal.linkedAccountId) {
      final pair = await addTransfer(
        fromAccountId: fromAccountId,
        toAccountId: goal.linkedAccountId!,
        sourceAmountMinor: amountMinor,
        occurredAt: when,
        description: 'Goal Contribution: ${goal.name}',
        notes: note,
      );
      linkedTxId = pair.$1.id;
    }

    final contrib = GoalContribution(
      id: _uuid.v4(),
      goalId: goalId,
      accountId: fromAccountId ?? goal.linkedAccountId,
      transactionId: linkedTxId,
      amountMinor: amountMinor,
      currency: currency.toUpperCase(),
      contributedAt: when,
      note: note.trim(),
      createdAt: DateTime.now(),
    );
    await db.insert('goal_contributions', contrib.toMap());

    // Auto-mark goal completed when target reached
    final allContribs = await getGoalContributions(goalId: goalId);
    final rates = await getExchangeRates();
    final progress = engine.computeGoalProgress(
      goal: goal,
      contributions: allContribs,
      rates: rates,
    );
    if (progress.isReached && goal.status == GoalStatus.active) {
      await db.update(
        'savings_goals',
        {'status': GoalStatus.completed.dbValue},
        where: 'id = ?',
        whereArgs: [goalId],
      );
    }

    return contrib;
  }

  Future<void> deleteSavingsGoal(String goalId) async {
    final db = await _db;
    await db.delete('savings_goals', where: 'id = ?', whereArgs: [goalId]);
  }

  // ---------------------------------------------------------------------------
  // RECURRING RULES
  // ---------------------------------------------------------------------------

  Future<List<RecurringRule>> getRecurringRules() async {
    final db = await _db;
    final rows = await db.query('recurring_rules', orderBy: 'next_run_at ASC');
    return rows.map(RecurringRule.fromMap).toList();
  }

  Future<RecurringRule> createRecurringRule({
    required String title,
    required TransactionType type,
    required int amountMinor,
    required String currency,
    required String accountId,
    String? categoryId,
    String? subcategoryId,
    required RecurringFrequency frequency,
    int intervalCount = 1,
    required DateTime nextRunAt,
    DateTime? endAt,
    String notes = '',
  }) async {
    if (type != TransactionType.income && type != TransactionType.expense) {
      throw ArgumentError('Recurring rules support income or expense only.');
    }
    if (amountMinor <= 0) {
      throw ArgumentError('Amount must be positive.');
    }
    final rule = RecurringRule(
      id: _uuid.v4(),
      title: title.trim(),
      type: type,
      amountMinor: amountMinor,
      currency: currency.toUpperCase(),
      accountId: accountId,
      categoryId: categoryId,
      subcategoryId: subcategoryId,
      frequency: frequency,
      intervalCount: intervalCount,
      nextRunAt: nextRunAt,
      endAt: endAt,
      isActive: true,
      notes: notes.trim(),
      createdAt: DateTime.now(),
    );
    final db = await _db;
    await db.insert('recurring_rules', rule.toMap());
    return rule;
  }

  Future<void> updateRecurringRuleStatus(String ruleId, bool isActive) async {
    final db = await _db;
    await db.update(
      'recurring_rules',
      {'is_active': isActive ? 1 : 0},
      where: 'id = ?',
      whereArgs: [ruleId],
    );
  }

  Future<void> deleteRecurringRule(String ruleId) async {
    final db = await _db;
    await db.delete('recurring_rules', where: 'id = ?', whereArgs: [ruleId]);
  }

  // ---------------------------------------------------------------------------
  // EXCHANGE RATES
  // ---------------------------------------------------------------------------

  Future<List<ExchangeRateRecord>> getExchangeRates() async {
    final db = await _db;
    final rows = await db.query(
      'exchange_rates',
      orderBy: 'effective_date DESC, created_at DESC',
    );
    return rows.map(ExchangeRateRecord.fromMap).toList();
  }

  Future<ExchangeRateRecord> addExchangeRate({
    required String fromCurrency,
    required String toCurrency,
    required int rateMicros,
    DateTime? effectiveDate,
    String note = '',
  }) async {
    if (rateMicros <= 0) {
      throw ArgumentError('Exchange rate must be positive.');
    }
    final record = ExchangeRateRecord(
      id: _uuid.v4(),
      fromCurrency: fromCurrency.toUpperCase(),
      toCurrency: toCurrency.toUpperCase(),
      rateMicros: rateMicros,
      effectiveDate: effectiveDate ?? DateTime.now(),
      note: note.trim(),
      createdAt: DateTime.now(),
    );
    final db = await _db;
    await db.insert('exchange_rates', record.toMap());
    return record;
  }

  // ---------------------------------------------------------------------------
  // SETTINGS, IMPORT HISTORY & BACKUP METADATA
  // ---------------------------------------------------------------------------

  Future<AppSettingsState> getSettings() async {
    final db = await _db;
    final rows = await db.query('app_settings');
    final map = <String, String>{
      for (final r in rows) r['key'] as String: r['value'] as String,
    };
    final firstDay = int.tryParse(map['first_day_of_week'] ?? '') ?? DateTime.monday;
    final linkedPath = map['linked_backup_path'];
    final linkedRev = int.tryParse(map['linked_backup_revision'] ?? '') ?? 0;
    final linkedUpdatedMs = int.tryParse(map['linked_backup_updated_at'] ?? '');

    return AppSettingsState(
      themeMode: SpendlyThemeMode.fromDb(map['theme_mode'] ?? 'dark'),
      lowGpuSolidMode: map['low_gpu_solid_mode'] == '1',
      reducedMotion: map['reduced_motion'] == '1',
      languageCode: map['language_code'] == 'bn' ? 'bn' : 'en',
      numeralScript: map['numeral_script'] == 'bn'
          ? NumeralScript.bengali
          : NumeralScript.english,
      reportingCurrency: (map['reporting_currency'] ?? 'BDT').toUpperCase(),
      groupingStyle: map['grouping_style'] == 'international'
          ? NumberGroupingStyle.international
          : NumberGroupingStyle.lakhCrore,
      firstDayOfWeek: (firstDay >= 1 && firstDay <= 7) ? firstDay : DateTime.monday,
      linkedBackupPath:
          (linkedPath != null && linkedPath.trim().isNotEmpty) ? linkedPath : null,
      linkedBackupAutoUpdate: map['linked_backup_auto_update'] != '0',
      linkedBackupRevision: linkedRev,
      linkedBackupUpdatedAt: linkedUpdatedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(linkedUpdatedMs)
          : null,
    );
  }

  Future<void> saveSettings(AppSettingsState state) async {
    final db = await _db;
    final now = DateTime.now().millisecondsSinceEpoch;
    final entries = <String, String>{
      'theme_mode': state.themeMode.dbValue,
      'low_gpu_solid_mode': state.lowGpuSolidMode ? '1' : '0',
      'reduced_motion': state.reducedMotion ? '1' : '0',
      'language_code': state.languageCode,
      'numeral_script':
          state.numeralScript == NumeralScript.bengali ? 'bn' : 'en',
      'reporting_currency': state.reportingCurrency.toUpperCase(),
      'grouping_style':
          state.groupingStyle == NumberGroupingStyle.international
              ? 'international'
              : 'lakh_crore',
      'first_day_of_week': '${state.firstDayOfWeek}',
      'linked_backup_path': state.linkedBackupPath ?? '',
      'linked_backup_auto_update': state.linkedBackupAutoUpdate ? '1' : '0',
      'linked_backup_revision': '${state.linkedBackupRevision}',
      'linked_backup_updated_at':
          state.linkedBackupUpdatedAt?.millisecondsSinceEpoch.toString() ?? '',
    };
    await db.transaction((txn) async {
      final before = {
        for (final r in await txn.query('app_settings')) r['key']: r['value'],
      };
      for (final e in entries.entries) {
        // An unchanged value must not look newer than a change on another device.
        if (before[e.key] == e.value) continue;
        await txn.insert(
          'app_settings',
          {'key': e.key, 'value': e.value, 'updated_at': now},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> recordImportHistory(ImportHistoryRecord record) async {
    final db = await _db;
    await db.insert('import_history', record.toMap());
  }

  Future<List<ImportHistoryRecord>> getImportHistory() async {
    final db = await _db;
    final rows = await db.query('import_history', orderBy: 'imported_at DESC');
    return rows.map(ImportHistoryRecord.fromMap).toList();
  }

  Future<void> recordBackupMetadata(BackupMetadataRecord record) async {
    final db = await _db;
    await db.insert('backup_metadata', record.toMap());
  }

  Future<List<BackupMetadataRecord>> getBackupMetadata() async {
    final db = await _db;
    final rows = await db.query('backup_metadata', orderBy: 'created_at DESC');
    return rows.map(BackupMetadataRecord.fromMap).toList();
  }
}
