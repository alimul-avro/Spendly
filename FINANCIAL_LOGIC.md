# Spendly Financial Logic Specification

All financial metrics are computed exclusively in `lib/domain/services/financial_engine.dart` using exact 64-bit integer arithmetic (`BigInt` intermediates for currency conversions and basis-point percentages).

## Core Accounting Rules
1. **Opening Balances**: Included in Account Native Balance, Active Balance, and Net Worth. **Never** counted as Income.
2. **Account Balance Formula**:
   $$\text{Balance} = \text{OpeningBalance} + \sum(\text{Income} + \text{TransferIn} + \text{Refund}) - \sum(\text{Expense} + \text{TransferOut} + \text{Fee})$$
3. **Transfers**:
   - Stored as an atomic pair `(transfer_out, transfer_in)` sharing a `transfer_group_id`.
   - Excluded from Income and Expense totals so wealth is never inflated.
   - Explicit transfer fees (`fee_minor`) reduce source account balance and are accounted for in period expenses.
   - Cross-currency transfers permanently store source amount, destination amount, `exchange_rate_micros`, and `fee_minor`.
   - Deleting either leg deletes both legs atomically.
4. **Refunds**:
   - Increase the account balance, are explicitly **excluded** from normal Income, and **offset** Expenses in period summaries, category breakdowns, and budget utilization (`netExpense = max(0, grossExpense - refunds)`).
5. **Total Active Balance vs. Total Net Worth**:
   - **Total Active Balance**: Sum of converted balances of all non-archived accounts.
   - **Total Net Worth**: Sum of converted balances of all accounts (including archived accounts retaining non-zero balances).
6. **Multi-Currency Transparency**:
   - Different currencies are **never** summed raw. Missing exchange rates are flagged explicitly in `unconvertedCurrencies`.
   - Transactions lock their `reporting_amount_minor` at creation time so updating an exchange rate later never silently mutates historical reports.
7. **Budgets & Rollover**:
   - Supports monthly/weekly limits, overall (`categoryId == null`) or category-specific.
   - When `rolloverEnabled` is true, positive unspent surplus from the prior period is added explicitly to `effectiveLimitMinor`.
8. **Savings Goals**:
   - Contributions track goal progress without creating income. Optional linked-account transfers move funds cleanly without double-counting wealth.
