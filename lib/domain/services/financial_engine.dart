import '../../core/money/currency.dart';
import '../../core/utils/date_period.dart';
import '../models/models.dart';

class ConversionResult {
  final int? convertedMinor;
  final int? appliedRateMicros;
  final bool missingRate;

  const ConversionResult({
    this.convertedMinor,
    this.appliedRateMicros,
    this.missingRate = false,
  });
}

class AccountBalanceSnapshot {
  final Account account;
  final int nativeBalanceMinor;
  final int? reportingBalanceMinor;
  final bool missingExchangeRate;

  const AccountBalanceSnapshot({
    required this.account,
    required this.nativeBalanceMinor,
    required this.reportingBalanceMinor,
    this.missingExchangeRate = false,
  });
}

class WealthSummary {
  /// Liquid balance across active (non-archived) accounts in [reportingCurrency].
  final int totalActiveBalanceMinor;

  /// Total net worth across ALL accounts (including archived accounts with residual balance).
  final int netWorthMinor;

  final String reportingCurrency;
  final List<String> unconvertedCurrencies;
  final List<AccountBalanceSnapshot> accountSnapshots;

  const WealthSummary({
    required this.totalActiveBalanceMinor,
    required this.netWorthMinor,
    required this.reportingCurrency,
    required this.unconvertedCurrencies,
    required this.accountSnapshots,
  });
}

class PeriodFinancialSummary {
  final DatePeriod period;
  final String reportingCurrency;
  final int totalIncomeMinor;
  final int grossExpenseMinor;
  final int totalRefundsMinor;
  final int netExpenseMinor;
  final int netSavingsMinor;
  final int savingsRateBasisPoints;
  final Map<String, int> expenseByCategoryMinor;
  final Map<String, int> incomeByCategoryMinor;
  final List<String> unconvertedCurrencies;

  const PeriodFinancialSummary({
    required this.period,
    required this.reportingCurrency,
    required this.totalIncomeMinor,
    required this.grossExpenseMinor,
    required this.totalRefundsMinor,
    required this.netExpenseMinor,
    required this.netSavingsMinor,
    required this.savingsRateBasisPoints,
    required this.expenseByCategoryMinor,
    required this.incomeByCategoryMinor,
    required this.unconvertedCurrencies,
  });
}

class BudgetUtilization {
  final Budget budget;
  final DatePeriod period;
  final int baseLimitMinor;
  final int rolloverMinor;
  final int effectiveLimitMinor;
  final int spentMinor;
  final int remainingMinor;
  final int utilizationBasisPoints;
  final bool isOverBudget;
  final bool isNearLimit; // >= 80% and < 100%

  const BudgetUtilization({
    required this.budget,
    required this.period,
    required this.baseLimitMinor,
    required this.rolloverMinor,
    required this.effectiveLimitMinor,
    required this.spentMinor,
    required this.remainingMinor,
    required this.utilizationBasisPoints,
    required this.isOverBudget,
    required this.isNearLimit,
  });
}

class SavingsGoalProgress {
  final SavingsGoal goal;
  final int contributedMinor;
  final int remainingMinor;
  final int progressBasisPoints;
  final bool isReached;

  const SavingsGoalProgress({
    required this.goal,
    required this.contributedMinor,
    required this.remainingMinor,
    required this.progressBasisPoints,
    required this.isReached,
  });
}

class MonthlyTrendPoint {
  final int year;
  final int month;
  final int incomeMinor;
  final int expenseMinor;
  final int netSavingsMinor;

  const MonthlyTrendPoint({
    required this.year,
    required this.month,
    required this.incomeMinor,
    required this.expenseMinor,
    required this.netSavingsMinor,
  });
}

/// Pure, side-effect-free, integer-exact financial calculation engine for Spendly.
/// Shared across Dashboard, Reports, Budgets, Savings Goals, Windows, and Android.
class FinancialEngine {
  const FinancialEngine();

  /// Computes an account's exact native balance from its opening balance + ledger rows.
  /// - Opening balance is the starting point (never treated as income).
  /// - Income, TransferIn, and Refund increase balance.
  /// - Expense and TransferOut decrease balance (plus any feeMinor on outgoing transfers).
  int computeAccountNativeBalanceMinor({
    required Account account,
    required List<MoneyTransaction> transactions,
  }) {
    var balance = account.openingBalanceMinor;
    for (final tx in transactions) {
      if (tx.accountId != account.id) continue;
      switch (tx.type) {
        case TransactionType.income:
        case TransactionType.transferIn:
        case TransactionType.refund:
          balance += tx.amountMinor;
          break;
        case TransactionType.expense:
        case TransactionType.transferOut:
          balance -= (tx.amountMinor + tx.feeMinor);
          break;
      }
    }
    return balance;
  }

  /// Resolves an exchange rate (fromCurrency -> toCurrency) effective on or before [asOf].
  /// Supports direct rate lookup and exact inverse fallback if only reverse pair exists.
  int? resolveRateMicros({
    required String fromCurrency,
    required String toCurrency,
    required DateTime asOf,
    required List<ExchangeRateRecord> rates,
  }) {
    final from = fromCurrency.toUpperCase();
    final to = toCurrency.toUpperCase();
    if (from == to) return MoneyMath.rateScale;

    // 1. Direct rate on or before asOf (latest effective date wins)
    ExchangeRateRecord? bestDirect;
    for (final r in rates) {
      if (r.fromCurrency.toUpperCase() == from &&
          r.toCurrency.toUpperCase() == to &&
          !r.effectiveDate.isAfter(asOf)) {
        if (bestDirect == null ||
            r.effectiveDate.isAfter(bestDirect.effectiveDate)) {
          bestDirect = r;
        }
      }
    }
    if (bestDirect != null) return bestDirect.rateMicros;

    // 2. Latest direct rate regardless of date (if user entered rate after tx date)
    for (final r in rates) {
      if (r.fromCurrency.toUpperCase() == from &&
          r.toCurrency.toUpperCase() == to) {
        if (bestDirect == null ||
            r.effectiveDate.isAfter(bestDirect.effectiveDate)) {
          bestDirect = r;
        }
      }
    }
    if (bestDirect != null) return bestDirect.rateMicros;

    // 3. Inverse rate fallback (to -> from)
    ExchangeRateRecord? bestInverse;
    for (final r in rates) {
      if (r.fromCurrency.toUpperCase() == to &&
          r.toCurrency.toUpperCase() == from &&
          !r.effectiveDate.isAfter(asOf)) {
        if (bestInverse == null ||
            r.effectiveDate.isAfter(bestInverse.effectiveDate)) {
          bestInverse = r;
        }
      }
    }
    if (bestInverse != null && bestInverse.rateMicros > 0) {
      // inverseMicros = round(10^12 / rateMicros)
      final scaleSq = BigInt.from(MoneyMath.rateScale) *
          BigInt.from(MoneyMath.rateScale);
      final den = BigInt.from(bestInverse.rateMicros);
      final inv = (scaleSq + (den ~/ BigInt.two)) ~/ den;
      return inv.toInt();
    }

    return null;
  }

  /// Converts a single monetary amount into [targetCurrency] transparently.
  /// Never silently treats foreign currency as 1:1.
  ConversionResult convertAmount({
    required int amountMinor,
    required String fromCurrency,
    required String targetCurrency,
    required DateTime asOf,
    required List<ExchangeRateRecord> rates,
  }) {
    if (fromCurrency.toUpperCase() == targetCurrency.toUpperCase()) {
      return ConversionResult(
        convertedMinor: amountMinor,
        appliedRateMicros: MoneyMath.rateScale,
      );
    }
    final rate = resolveRateMicros(
      fromCurrency: fromCurrency,
      toCurrency: targetCurrency,
      asOf: asOf,
      rates: rates,
    );
    if (rate == null) {
      return const ConversionResult(missingRate: true);
    }
    return ConversionResult(
      convertedMinor: MoneyMath.convertMinor(
        amountMinor: amountMinor,
        rateMicros: rate,
      ),
      appliedRateMicros: rate,
    );
  }

  /// Converts a transaction into [reportingCurrency], honoring locked historical
  /// reporting amounts if recorded at transaction creation time.
  ConversionResult convertTransactionToReporting({
    required MoneyTransaction tx,
    required String reportingCurrency,
    required List<ExchangeRateRecord> rates,
  }) {
    if (tx.currency.toUpperCase() == reportingCurrency.toUpperCase()) {
      return ConversionResult(
        convertedMinor: tx.amountMinor,
        appliedRateMicros: MoneyMath.rateScale,
      );
    }
    if (tx.reportingAmountMinor != null &&
        tx.reportingCurrency?.toUpperCase() ==
            reportingCurrency.toUpperCase()) {
      return ConversionResult(
        convertedMinor: tx.reportingAmountMinor!,
        appliedRateMicros: tx.exchangeRateMicros,
      );
    }
    return convertAmount(
      amountMinor: tx.amountMinor,
      fromCurrency: tx.currency,
      targetCurrency: reportingCurrency,
      asOf: tx.occurredAt,
      rates: rates,
    );
  }

  /// Computes total active balance vs. total net worth in [reportingCurrency].
  /// Never adds balances of different currencies without explicit conversion.
  WealthSummary computeWealthSummary({
    required List<Account> accounts,
    required List<MoneyTransaction> transactions,
    required List<ExchangeRateRecord> rates,
    required String reportingCurrency,
    DateTime? asOf,
  }) {
    final now = asOf ?? DateTime.now();
    var totalActive = 0;
    var netWorth = 0;
    final unconverted = <String>{};
    final snapshots = <AccountBalanceSnapshot>[];

    for (final acc in accounts) {
      final nativeBal = computeAccountNativeBalanceMinor(
        account: acc,
        transactions: transactions,
      );
      final conv = convertAmount(
        amountMinor: nativeBal,
        fromCurrency: acc.currency,
        targetCurrency: reportingCurrency,
        asOf: now,
        rates: rates,
      );

      if (conv.missingRate) {
        if (nativeBal != 0) unconverted.add(acc.currency.toUpperCase());
        snapshots.add(
          AccountBalanceSnapshot(
            account: acc,
            nativeBalanceMinor: nativeBal,
            reportingBalanceMinor: null,
            missingExchangeRate: true,
          ),
        );
      } else {
        final repBal = conv.convertedMinor!;
        netWorth += repBal;
        if (!acc.isArchived) {
          totalActive += repBal;
        }
        snapshots.add(
          AccountBalanceSnapshot(
            account: acc,
            nativeBalanceMinor: nativeBal,
            reportingBalanceMinor: repBal,
          ),
        );
      }
    }

    return WealthSummary(
      totalActiveBalanceMinor: totalActive,
      netWorthMinor: netWorth,
      reportingCurrency: reportingCurrency,
      unconvertedCurrencies: unconverted.toList()..sort(),
      accountSnapshots: snapshots,
    );
  }

  /// Computes income, expenses, refunds, net savings, savings rate, and category
  /// breakdowns for [period].
  /// - Transfers (`transferOut`, `transferIn`) are excluded from income/expense.
  /// - Opening balances are excluded from income.
  /// - Refunds are distinguished from income and offset gross expenses consistently.
  PeriodFinancialSummary computePeriodSummary({
    required DatePeriod period,
    required List<MoneyTransaction> transactions,
    required List<ExchangeRateRecord> rates,
    required String reportingCurrency,
  }) {
    var totalIncome = 0;
    var grossExpense = 0;
    var totalRefunds = 0;
    final expenseByCat = <String, int>{};
    final incomeByCat = <String, int>{};
    final unconverted = <String>{};

    for (final tx in transactions) {
      if (!period.contains(tx.occurredAt)) continue;
      if (tx.type.isTransfer) {
        // Transfers never count as income or expense; only explicit transfer fees
        // count as an expense cost if present.
        if (tx.type == TransactionType.transferOut && tx.feeMinor > 0) {
          final feeConv = convertAmount(
            amountMinor: tx.feeMinor,
            fromCurrency: tx.currency,
            targetCurrency: reportingCurrency,
            asOf: tx.occurredAt,
            rates: rates,
          );
          if (feeConv.missingRate) {
            unconverted.add(tx.currency.toUpperCase());
          } else {
            grossExpense += feeConv.convertedMinor!;
          }
        }
        continue;
      }

      final conv = convertTransactionToReporting(
        tx: tx,
        reportingCurrency: reportingCurrency,
        rates: rates,
      );
      if (conv.missingRate) {
        unconverted.add(tx.currency.toUpperCase());
        continue;
      }
      final amt = conv.convertedMinor!;
      final catKey = tx.categoryId ?? 'uncategorized';

      switch (tx.type) {
        case TransactionType.income:
          totalIncome += amt;
          incomeByCat[catKey] = (incomeByCat[catKey] ?? 0) + amt;
          break;
        case TransactionType.expense:
          grossExpense += amt;
          expenseByCat[catKey] = (expenseByCat[catKey] ?? 0) + amt;
          break;
        case TransactionType.refund:
          totalRefunds += amt;
          // Offset the category's expense consistently without going below 0.
          final cur = expenseByCat[catKey] ?? 0;
          expenseByCat[catKey] = (cur - amt) < 0 ? 0 : (cur - amt);
          break;
        case TransactionType.transferOut:
        case TransactionType.transferIn:
          break;
      }
    }

    final netExpense =
        (grossExpense - totalRefunds) < 0 ? 0 : (grossExpense - totalRefunds);
    final netSavings = totalIncome - netExpense;
    final savingsRateBp = MoneyMath.percentBasisPoints(
      numerator: netSavings,
      denominator: totalIncome,
    );

    return PeriodFinancialSummary(
      period: period,
      reportingCurrency: reportingCurrency,
      totalIncomeMinor: totalIncome,
      grossExpenseMinor: grossExpense,
      totalRefundsMinor: totalRefunds,
      netExpenseMinor: netExpense,
      netSavingsMinor: netSavings,
      savingsRateBasisPoints: savingsRateBp,
      expenseByCategoryMinor: expenseByCat,
      incomeByCategoryMinor: incomeByCat,
      unconvertedCurrencies: unconverted.toList()..sort(),
    );
  }

  /// Computes budget utilization for [budget] in [period].
  /// - Transfers never count as spending.
  /// - Refunds in the budget's scope reduce spending consistently.
  /// - When [budget.rolloverEnabled] is true, positive unspent surplus from the
  ///   immediately preceding period is added explicitly to [effectiveLimitMinor].
  BudgetUtilization computeBudgetUtilization({
    required Budget budget,
    required DatePeriod period,
    required List<MoneyTransaction> transactions,
    required List<ExchangeRateRecord> rates,
  }) {
    final spent = _computeBudgetSpentMinor(
      budget: budget,
      period: period,
      transactions: transactions,
      rates: rates,
    );

    var rollover = 0;
    if (budget.rolloverEnabled) {
      final prevPeriod = budget.periodType == BudgetPeriodType.monthly
          ? period.previousMonth()
          : period.previousWeek();
      if (!prevPeriod.endExclusive.isBefore(budget.startDate)) {
        final prevSpent = _computeBudgetSpentMinor(
          budget: budget,
          period: prevPeriod,
          transactions: transactions,
          rates: rates,
        );
        final prevRemaining = budget.limitMinor - prevSpent;
        if (prevRemaining > 0) {
          rollover = prevRemaining;
        }
      }
    }

    final effectiveLimit = budget.limitMinor + rollover;
    final remaining = effectiveLimit - spent;
    final utilBp = MoneyMath.percentBasisPoints(
      numerator: spent,
      denominator: effectiveLimit,
    );

    return BudgetUtilization(
      budget: budget,
      period: period,
      baseLimitMinor: budget.limitMinor,
      rolloverMinor: rollover,
      effectiveLimitMinor: effectiveLimit,
      spentMinor: spent,
      remainingMinor: remaining,
      utilizationBasisPoints: utilBp,
      isOverBudget: spent > effectiveLimit,
      isNearLimit: utilBp >= 8000 && spent <= effectiveLimit,
    );
  }

  int _computeBudgetSpentMinor({
    required Budget budget,
    required DatePeriod period,
    required List<MoneyTransaction> transactions,
    required List<ExchangeRateRecord> rates,
  }) {
    var gross = 0;
    var refunds = 0;
    for (final tx in transactions) {
      if (!period.contains(tx.occurredAt)) continue;
      if (tx.type != TransactionType.expense &&
          tx.type != TransactionType.refund) {
        continue;
      }
      if (budget.categoryId != null && tx.categoryId != budget.categoryId) {
        continue;
      }
      final conv = convertTransactionToReporting(
        tx: tx,
        reportingCurrency: budget.currency,
        rates: rates,
      );
      if (conv.missingRate) continue;
      if (tx.type == TransactionType.expense) {
        gross += conv.convertedMinor!;
      } else {
        refunds += conv.convertedMinor!;
      }
    }
    return (gross - refunds) < 0 ? 0 : (gross - refunds);
  }

  /// Computes progress for a [SavingsGoal] from its [contributions].
  /// Goal progress is explicitly distinct from income and net worth.
  SavingsGoalProgress computeGoalProgress({
    required SavingsGoal goal,
    required List<GoalContribution> contributions,
    required List<ExchangeRateRecord> rates,
  }) {
    var total = 0;
    for (final c in contributions) {
      if (c.goalId != goal.id) continue;
      final conv = convertAmount(
        amountMinor: c.amountMinor,
        fromCurrency: c.currency,
        targetCurrency: goal.currency,
        asOf: c.contributedAt,
        rates: rates,
      );
      if (!conv.missingRate) {
        total += conv.convertedMinor!;
      }
    }
    final remaining = (goal.targetMinor - total) < 0 ? 0 : (goal.targetMinor - total);
    final bp = MoneyMath.percentBasisPoints(
      numerator: total,
      denominator: goal.targetMinor,
    );
    return SavingsGoalProgress(
      goal: goal,
      contributedMinor: total,
      remainingMinor: remaining,
      progressBasisPoints: bp,
      isReached: total >= goal.targetMinor,
    );
  }

  /// Computes a series of monthly trend points ending at ([endYear], [endMonth]).
  List<MonthlyTrendPoint> computeMonthlyTrends({
    required int endYear,
    required int endMonth,
    required int monthCount,
    required List<MoneyTransaction> transactions,
    required List<ExchangeRateRecord> rates,
    required String reportingCurrency,
  }) {
    final points = <MonthlyTrendPoint>[];
    for (var i = monthCount - 1; i >= 0; i--) {
      final dt = DateTime(endYear, endMonth - i, 1);
      final summary = computePeriodSummary(
        period: DatePeriod.forMonth(dt.year, dt.month),
        transactions: transactions,
        rates: rates,
        reportingCurrency: reportingCurrency,
      );
      points.add(
        MonthlyTrendPoint(
          year: dt.year,
          month: dt.month,
          incomeMinor: summary.totalIncomeMinor,
          expenseMinor: summary.netExpenseMinor,
          netSavingsMinor: summary.netSavingsMinor,
        ),
      );
    }
    return points;
  }
}
