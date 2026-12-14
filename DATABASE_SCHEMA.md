# Spendly Database Schema (SQLite v1)

Spendly uses a local SQLite relational database (`spendly.db`) with `PRAGMA foreign_keys = ON` enforced at connection open and `PRAGMA journal_mode = WAL` on desktop. All schema changes are managed via sequential, non-destructive migrations in `lib/data/db/migrations.dart`.

## Exact Monetary Storage Convention
- All monetary columns end in `_minor` (`INTEGER`) representing **1/100th of a major currency unit** (e.g., `100 poisha = 1.00 BDT`).
- All exchange rate columns end in `_micros` (`INTEGER`) representing **1/1,000,000th** (`1.000000 = 1,000,000`).
- All timestamps are stored as `INTEGER` Unix epoch milliseconds.

## Core Tables (12)
1. `accounts`: Accounts & wallets (`cash`, `bank`, `mfs`, `savings`, `custom`), `currency`, `opening_balance_minor`, `is_archived`.
2. `categories`: Bilingual (`name_en`, `name_bn`) `income` and `expense` categories, icon/color, `is_archived`.
3. `subcategories`: Child categories referencing `categories(id) ON DELETE RESTRICT`.
4. `recurring_rules`: Scheduled income/expense rules (`daily`, `weekly`, `monthly`, `yearly`), `next_run_at`, `last_run_at`, `end_at`.
5. `transactions`: Full ledger rows (`income`, `expense`, `transfer_out`, `transfer_in`, `refund`), `amount_minor CHECK(> 0)`, `account_id ON DELETE RESTRICT`, `counter_account_id`, `transfer_group_id`, `exchange_rate_micros`, `fee_minor`, locked historical `reporting_amount_minor` & `reporting_currency`.
6. `budgets`: Monthly/weekly category or overall (`category_id IS NULL`) spending limits with `rollover_enabled`.
7. `savings_goals`: Goal target amount, currency, optional `linked_account_id`, status (`active`, `completed`, `archived`).
8. `goal_contributions`: Contributions referencing `savings_goals(id) ON DELETE CASCADE` and optional `account_id`/`transaction_id`.
9. `exchange_rates`: Offline manually maintained rates `(from_currency, to_currency, rate_micros, effective_date)`.
10. `app_settings`: Key-value application preferences (`theme_mode`, `low_gpu_solid_mode`, `reduced_motion`, `language_code`, `numeral_script`, `reporting_currency`, `grouping_style`, `first_day_of_week`, `linked_backup_path`, `linked_backup_auto_update`, `linked_backup_revision`, `linked_backup_updated_at`).
11. `import_history`: Audit trail of local CSV and XLSX imports (total, imported, skipped duplicates, failed rows).
12. `backup_metadata`: Audit trail of created local backups (file name, file path, schema version, size bytes, SHA-256 checksum, `is_encrypted`, `created_at`).

## Indexes
- `idx_tx_occurred_at(occurred_at DESC)`
- `idx_tx_account(account_id, occurred_at DESC)`
- `idx_tx_category(category_id, occurred_at DESC)`
- `idx_tx_transfer_group(transfer_group_id)`
- `idx_rates_pair_date(from_currency, to_currency, effective_date DESC)`
- `idx_goal_contrib_goal(goal_id, contributed_at DESC)`

## Cross-Platform Portability Note
- Every `.spendlybackup` container embeds `schemaVersion` (`PRAGMA user_version`) in its JSON manifest.
- Before replacing the live database, `BackupService` validates `PRAGMA integrity_check`, `PRAGMA foreign_key_check`, schema compatibility (`1 <= schemaVersion <= currentVersion`), and the presence of all 12 core tables inside an isolated temporary SQLite instance.
- Restoring an older schema backup automatically triggers `SpendlyMigrations.onUpgrade`; restoring a newer unsupported schema is refused safely before touching the live database.
