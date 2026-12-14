import 'package:flutter_test/flutter_test.dart';
import 'package:spendly/core/money/currency.dart';
import 'package:spendly/core/money/money_formatter.dart';
import 'package:spendly/core/utils/date_period.dart';
import 'package:spendly/domain/models/models.dart';
import 'package:spendly/domain/services/financial_engine.dart';

void main() {
  const engine = FinancialEngine();
  final baseDate = DateTime(2026, 11, 15, 10, 0);

  Account makeAccount({
    required String id,
    required String name,
    String currency = 'BDT',
    int opening = 0,
    bool archived = false,
  }) =>
      Account(
        id: id,
        name: name,
        type: AccountType.bank,
        currency: currency,
        openingBalanceMinor: opening,
        colorHex: '#10B981',
        iconKey: 'account_balance',
        isArchived: archived,
        createdAt: baseDate,
        updatedAt: baseDate,
      );

  MoneyTransaction makeTx({
    required String id,
    required TransactionType type,
    required int amount,
    required String accountId,
    String currency = 'BDT',
    String? categoryId,
    DateTime? at,
    int feeMinor = 0,
    int? reportingAmount,
    String? reportingCurrency,
    String? transferGroupId,
    String? counterAccountId,
  }) =>
      MoneyTransaction(
        id: id,
        type: type,
        amountMinor: amount,
        currency: currency,
        accountId: accountId,
        categoryId: categoryId,
        occurredAt: at ?? baseDate,
        description: id,
        feeMinor: feeMinor,
        reportingAmountMinor: reportingAmount,
        reportingCurrency: reportingCurrency,
        transferGroupId: transferGroupId,
        counterAccountId: counterAccountId,
        createdAt: baseDate,
        updatedAt: baseDate,
      );

  group('MoneyMath & MoneyFormatter (Bangladeshi Lakh/Crore & EN/BN numerals)', () {
    test('formats BDT Lakh/Crore in English and Bengali numerals independently', () {
      expect(
        MoneyFormatter.format(
          amountMinor: 48250000,
          currencyCode: 'BDT',
          grouping: NumberGroupingStyle.lakhCrore,
          script: NumeralScript.english,
        ),
        '৳\u00A04,82,500.00',
      );
      expect(
        MoneyFormatter.format(
          amountMinor: 12345678950,
          currencyCode: 'BDT',
          grouping: NumberGroupingStyle.lakhCrore,
          script: NumeralScript.bengali,
        ),
        '৳\u00A0১২,৩৪,৫৬,৭৮৯.৫০',
      );
      expect(
        MoneyFormatter.format(
          amountMinor: 48250000,
          currencyCode: 'BDT',
          grouping: NumberGroupingStyle.international,
          script: NumeralScript.english,
        ),
        '৳\u00A0482,500.00',
      );
    });

    test('parses English, Bengali, and inline arithmetic expressions safely without float drift', () {
      expect(MoneyFormatter.parseToMinorUnits('৳ 1,25,450.50'), 12545050);
      expect(MoneyFormatter.parseToMinorUnits('৳ ১,২৫,৪৫০.৫০'), 12545050);
      expect(MoneyFormatter.parseToMinorUnits('1200 + 450.25 - 50.25'), 160000);
      expect(MoneyFormatter.parseToMinorUnits('-500'), isNull);
      expect(MoneyFormatter.parseToMinorUnits('-500', allowNegative: true), -50000);
      expect(MoneyFormatter.parseToMinorUnits('abc'), isNull);
    });

    test('exact integer currency conversion avoids IEEE-754 precision errors', () {
      // $100.00 at 120.50 BDT/USD = 12,050.00 BDT (1205000 minor)
      final rate = MoneyMath.parseRateToMicros('120.50')!;
      expect(rate, 120500000);
      expect(MoneyMath.convertMinor(amountMinor: 10000, rateMicros: rate), 1205000);
      // 0.1 + 0.2 check in integer minor units: 10 + 20 == 30 exactly
      expect(MoneyFormatter.parseToMinorUnits('0.10 + 0.20'), 30);
    });
  });

  group('FinancialEngine Core Calculations', () {
    test('opening balances affect account balance but are NEVER treated as income', () {
      final acc = makeAccount(id: 'a1', name: 'BRAC Bank', opening: 10000000); // 1,00,000 BDT
      final period = DatePeriod.forMonth(2026, 11);

      final wealth = engine.computeWealthSummary(
        accounts: [acc],
        transactions: const [],
        rates: const [],
        reportingCurrency: 'BDT',
      );
      final summary = engine.computePeriodSummary(
        period: period,
        transactions: const [],
        rates: const [],
        reportingCurrency: 'BDT',
      );

      expect(wealth.totalActiveBalanceMinor, 10000000);
      expect(wealth.netWorthMinor, 10000000);
      expect(summary.totalIncomeMinor, 0);
      expect(summary.netExpenseMinor, 0);
    });

    test('income, expenses, and transfers maintain wealth invariance', () {
      final bank = makeAccount(id: 'bank', name: 'Bank', opening: 5000000); // 50,000
      final bkash = makeAccount(id: 'bkash', name: 'bKash', opening: 1000000); // 10,000
      final txs = [
        makeTx(id: 't1', type: TransactionType.income, amount: 9500000, accountId: 'bank', categoryId: 'salary'),
        makeTx(id: 't2', type: TransactionType.expense, amount: 2450000, accountId: 'bank', categoryId: 'rent'),
        // Transfer 15,000 from Bank to bKash
        makeTx(id: 't3', type: TransactionType.transferOut, amount: 1500000, accountId: 'bank', counterAccountId: 'bkash', transferGroupId: 'g1'),
        makeTx(id: 't4', type: TransactionType.transferIn, amount: 1500000, accountId: 'bkash', counterAccountId: 'bank', transferGroupId: 'g1'),
      ];

      expect(engine.computeAccountNativeBalanceMinor(account: bank, transactions: txs), 10550000);
      expect(engine.computeAccountNativeBalanceMinor(account: bkash, transactions: txs), 2500000);

      final wealth = engine.computeWealthSummary(
        accounts: [bank, bkash],
        transactions: txs,
        rates: const [],
        reportingCurrency: 'BDT',
      );
      // Opening 60k + Income 95k - Expense 24.5k = 130.5k (transfer does NOT inflate wealth!)
      expect(wealth.totalActiveBalanceMinor, 13050000);

      final summary = engine.computePeriodSummary(
        period: DatePeriod.forMonth(2026, 11),
        transactions: txs,
        rates: const [],
        reportingCurrency: 'BDT',
      );
      expect(summary.totalIncomeMinor, 9500000);
      expect(summary.netExpenseMinor, 2450000);
      expect(summary.netSavingsMinor, 7050000);
      // 70.5k / 95k = 74.21% -> 7421 bp
      expect(summary.savingsRateBasisPoints, 7421);
    });

    test('refunds increase account balance, do NOT count as income, and offset expenses & budgets', () {
      final acc = makeAccount(id: 'a1', name: 'bKash', opening: 1000000); // 10,000
      final txs = [
        makeTx(id: 'e1', type: TransactionType.expense, amount: 500000, accountId: 'a1', categoryId: 'shopping'),
        makeTx(id: 'r1', type: TransactionType.refund, amount: 200000, accountId: 'a1', categoryId: 'shopping'),
      ];

      expect(engine.computeAccountNativeBalanceMinor(account: acc, transactions: txs), 700000);

      final summary = engine.computePeriodSummary(
        period: DatePeriod.forMonth(2026, 11),
        transactions: txs,
        rates: const [],
        reportingCurrency: 'BDT',
      );
      expect(summary.totalIncomeMinor, 0);
      expect(summary.grossExpenseMinor, 500000);
      expect(summary.totalRefundsMinor, 200000);
      expect(summary.netExpenseMinor, 300000);
      expect(summary.expenseByCategoryMinor['shopping'], 300000);

      final budget = Budget(
        id: 'b1',
        categoryId: 'shopping',
        periodType: BudgetPeriodType.monthly,
        limitMinor: 400000,
        currency: 'BDT',
        startDate: DateTime(2026, 11, 1),
        createdAt: baseDate,
      );
      final util = engine.computeBudgetUtilization(
        budget: budget,
        period: DatePeriod.forMonth(2026, 11),
        transactions: txs,
        rates: const [],
      );
      expect(util.spentMinor, 300000);
      expect(util.remainingMinor, 100000);
      expect(util.isOverBudget, isFalse);
    });

    test('budget rollover carries positive surplus from previous month explicitly', () {
      final budget = Budget(
        id: 'b_groc',
        categoryId: 'groceries',
        periodType: BudgetPeriodType.monthly,
        limitMinor: 2000000, // 20,000 BDT/month
        currency: 'BDT',
        rolloverEnabled: true,
        startDate: DateTime(2026, 10, 1),
        createdAt: DateTime(2026, 10, 1),
      );
      final txs = [
        // Oct spent 15,000 -> 5,000 surplus rolls over to Nov!
        makeTx(id: 'oct1', type: TransactionType.expense, amount: 1500000, accountId: 'a1', categoryId: 'groceries', at: DateTime(2026, 10, 12)),
        // Nov spent 22,000 -> within 25,000 effective limit!
        makeTx(id: 'nov1', type: TransactionType.expense, amount: 2200000, accountId: 'a1', categoryId: 'groceries', at: DateTime(2026, 11, 10)),
      ];

      final util = engine.computeBudgetUtilization(
        budget: budget,
        period: DatePeriod.forMonth(2026, 11),
        transactions: txs,
        rates: const [],
      );
      expect(util.baseLimitMinor, 2000000);
      expect(util.rolloverMinor, 500000);
      expect(util.effectiveLimitMinor, 2500000);
      expect(util.remainingMinor, 300000);
      expect(util.isOverBudget, isFalse);
      expect(util.isNearLimit, isTrue); // 22k/25k = 88%
    });

    test('archived accounts separate Active Balance from Net Worth', () {
      final active = makeAccount(id: 'a1', name: 'Active', opening: 3000000);
      final archived = makeAccount(id: 'a2', name: 'Old FD', opening: 7000000, archived: true);
      final wealth = engine.computeWealthSummary(
        accounts: [active, archived],
        transactions: const [],
        rates: const [],
        reportingCurrency: 'BDT',
      );
      expect(wealth.totalActiveBalanceMinor, 3000000);
      expect(wealth.netWorthMinor, 10000000);
    });

    test('changing exchange rates never alters historical transaction reporting amounts', () {
      final oldRate = ExchangeRateRecord(
        id: 'r1',
        fromCurrency: 'USD',
        toCurrency: 'BDT',
        rateMicros: 115000000, // 115 BDT
        effectiveDate: DateTime(2026, 10, 1),
        createdAt: DateTime(2026, 10, 1),
      );
      final newRate = ExchangeRateRecord(
        id: 'r2',
        fromCurrency: 'USD',
        toCurrency: 'BDT',
        rateMicros: 125000000, // 125 BDT
        effectiveDate: DateTime(2026, 11, 10),
        createdAt: DateTime(2026, 11, 10),
      );
      // Historical tx locked at 115 BDT when created ($100 -> 11,500 BDT)
      final tx = makeTx(
        id: 'usd_inc',
        type: TransactionType.income,
        amount: 10000,
        currency: 'USD',
        accountId: 'usd_acc',
        at: DateTime(2026, 10, 15),
        reportingAmount: 1150000,
        reportingCurrency: 'BDT',
      );

      final summary = engine.computePeriodSummary(
        period: DatePeriod.forMonth(2026, 10),
        transactions: [tx],
        rates: [oldRate, newRate],
        reportingCurrency: 'BDT',
      );
      expect(summary.totalIncomeMinor, 1150000);
    });

    test('never adds unconverted currencies silently when exchange rate is missing', () {
      final bdt = makeAccount(id: 'bdt', name: 'BDT', currency: 'BDT', opening: 100000);
      final eur = makeAccount(id: 'eur', name: 'EUR', currency: 'EUR', opening: 50000);
      final wealth = engine.computeWealthSummary(
        accounts: [bdt, eur],
        transactions: const [],
        rates: const [],
        reportingCurrency: 'BDT',
      );
      expect(wealth.totalActiveBalanceMinor, 100000);
      expect(wealth.unconvertedCurrencies, ['EUR']);
    });

    test('savings goals track progress independently without inflating income or net worth', () {
      final goal = SavingsGoal(
        id: 'g1',
        name: 'Emergency Fund',
        targetMinor: 30000000,
        currency: 'BDT',
        colorHex: '#10B981',
        iconKey: 'shield',
        createdAt: baseDate,
      );
      final contribs = [
        GoalContribution(
          id: 'c1',
          goalId: 'g1',
          amountMinor: 15000000,
          currency: 'BDT',
          contributedAt: baseDate,
          createdAt: baseDate,
        ),
        GoalContribution(
          id: 'c2',
          goalId: 'g1',
          amountMinor: 7500000,
          currency: 'BDT',
          contributedAt: baseDate,
          createdAt: baseDate,
        ),
      ];
      final prog = engine.computeGoalProgress(
        goal: goal,
        contributions: contribs,
        rates: const [],
      );
      expect(prog.contributedMinor, 22500000);
      expect(prog.remainingMinor, 7500000);
      expect(prog.progressBasisPoints, 7500);
      expect(prog.isReached, isFalse);
    });
  });
}
