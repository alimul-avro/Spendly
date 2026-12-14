# Spendly — Transaction Sorting & Multi-Filter Engine

Spendly's Transactions screen (`lib/presentation/screens/transactions/transactions_screen.dart`) is backed by a pure, presentation-side query engine (`lib/domain/services/transaction_query_engine.dart`) that filters and sorts transactions instantaneously without ever altering SQLite storage order.

---

## 1. Supported Sort Criteria (All 7 Fields × Ascending / Descending)

| Sort Field (`TransactionSortField`) | Descending Label | Ascending Label | Tie-Breaker |
|---|---|---|---|
| **Date** (`date`, default) | Newest First | Oldest First | `createdAt` |
| **Amount** (`amount`) | Highest to Lowest | Lowest to Highest | `occurredAt` |
| **Type** (`type`) | Refund → Transfer → Expense → Income | Income → Expense → Transfer → Refund | `occurredAt` |
| **Account** (`account`) | Z–A | A–Z | `occurredAt` |
| **Category** (`category`) | Z–A | A–Z (uses active EN/BN category name) | `occurredAt` |
| **Description** (`description`) | Z–A | A–Z | `occurredAt` |
| **Creation Date** (`createdAt`) | Newest First | Oldest First | `occurredAt` |

---

## 2. Supported Combinable Filters

All filters can be stacked freely and combined with any sort field:

1. **Period Preset**: `All`, `Daily`, `Weekly` (respecting user's `firstDayOfWeek` in Settings), `Monthly`, `Yearly`, or `Custom Date Range` (with inline date-range picker).
2. **Transaction Types (Multi-Select)**: `Income`, `Expense`, `Transfer` (matches both transfer legs), and `Refund`.
3. **Account Filter**: Filter to a specific active or archived account.
4. **Category & Subcategory Filters**: Filter by parent category and optionally narrow to one of its subcategories.
5. **Amount Range**: Minimum and/or maximum transaction amount (parsed via integer minor units; supports both English and Bengali digits).
6. **Live Search**: Case-insensitive text search across description, notes, account name, and localized category name.

---

## 3. UI Indicators, Reset & Export Integration

- **Active Sort Indicator**: Always visible above the transaction list (e.g., `Sorted by: Amount — Highest to Lowest` / `সাজানো: পরিমাণ — সর্বোচ্চ থেকে সর্বনিম্ন`).
- **Active Filter Chips**: Removable chips summarize every active filter alongside a one-tap **Clear All Filters** button.
- **Export Current View as PDF**:
  - Reads the exact `TransactionQueryState` and resulting sorted/filtered list from `TransactionQueryEngine.execute(...)`.
  - Opens a preview confirmation showing the exact matching row count, active sort summary, active filters, and suggested dynamic filename (e.g. `Spendly_Transactions_Amount_High_to_Low.pdf`).
  - Exports **every matching transaction in the exact displayed order** into a multi-page branded PDF.
