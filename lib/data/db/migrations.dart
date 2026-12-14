import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Non-destructive, versioned SQLite schema migrations for Spendly.
/// Schema Version 1 creates all 12 core relational tables with strict
/// foreign key constraints, CHECK constraints, and analytical indexes.
class SpendlyMigrations {
  static const int currentVersion = 1;

  static Future<void> onCreate(Database db, int version) async {
    await _migrateToV1(db);
  }

  static Future<void> onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // Sequential non-destructive migrations as future versions are added.
    for (var v = oldVersion + 1; v <= newVersion; v++) {
      if (v == 1) {
        await _migrateToV1(db);
      }
    }
  }

  static Future<void> _migrateToV1(Database db) async {
    final batch = db.batch();

    // 1. Accounts
    batch.execute('''
      CREATE TABLE IF NOT EXISTS accounts (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL CHECK(type IN ('cash','bank','mfs','savings','custom')),
        currency TEXT NOT NULL,
        opening_balance_minor INTEGER NOT NULL DEFAULT 0,
        color_hex TEXT NOT NULL,
        icon_key TEXT NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK(is_archived IN (0,1)),
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
    ''');

    // 2. Categories
    batch.execute('''
      CREATE TABLE IF NOT EXISTS categories (
        id TEXT PRIMARY KEY,
        name_en TEXT NOT NULL,
        name_bn TEXT NOT NULL,
        kind TEXT NOT NULL CHECK(kind IN ('income','expense')),
        color_hex TEXT NOT NULL,
        icon_key TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK(is_archived IN (0,1)),
        created_at INTEGER NOT NULL
      );
    ''');

    // 3. Subcategories
    batch.execute('''
      CREATE TABLE IF NOT EXISTS subcategories (
        id TEXT PRIMARY KEY,
        category_id TEXT NOT NULL,
        name_en TEXT NOT NULL,
        name_bn TEXT NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK(is_archived IN (0,1)),
        created_at INTEGER NOT NULL,
        FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE RESTRICT
      );
    ''');

    // 4. Recurring Rules (created before transactions due to FK reference)
    batch.execute('''
      CREATE TABLE IF NOT EXISTS recurring_rules (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        type TEXT NOT NULL CHECK(type IN ('income','expense')),
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        currency TEXT NOT NULL,
        account_id TEXT NOT NULL,
        category_id TEXT,
        subcategory_id TEXT,
        frequency TEXT NOT NULL CHECK(frequency IN ('daily','weekly','monthly','yearly')),
        interval_count INTEGER NOT NULL DEFAULT 1 CHECK(interval_count > 0),
        next_run_at INTEGER NOT NULL,
        last_run_at INTEGER,
        end_at INTEGER,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK(is_active IN (0,1)),
        notes TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT,
        FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE SET NULL,
        FOREIGN KEY (subcategory_id) REFERENCES subcategories(id) ON DELETE SET NULL
      );
    ''');

    // 5. Transactions
    batch.execute('''
      CREATE TABLE IF NOT EXISTS transactions (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL CHECK(type IN ('income','expense','transfer_out','transfer_in','refund')),
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        currency TEXT NOT NULL,
        account_id TEXT NOT NULL,
        category_id TEXT,
        subcategory_id TEXT,
        occurred_at INTEGER NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        attachment_path TEXT,
        recurring_rule_id TEXT,
        transfer_group_id TEXT,
        counter_account_id TEXT,
        exchange_rate_micros INTEGER CHECK(exchange_rate_micros IS NULL OR exchange_rate_micros > 0),
        fee_minor INTEGER NOT NULL DEFAULT 0 CHECK(fee_minor >= 0),
        reporting_amount_minor INTEGER,
        reporting_currency TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT,
        FOREIGN KEY (counter_account_id) REFERENCES accounts(id) ON DELETE RESTRICT,
        FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE RESTRICT,
        FOREIGN KEY (subcategory_id) REFERENCES subcategories(id) ON DELETE SET NULL,
        FOREIGN KEY (recurring_rule_id) REFERENCES recurring_rules(id) ON DELETE SET NULL
      );
    ''');

    // 6. Budgets
    batch.execute('''
      CREATE TABLE IF NOT EXISTS budgets (
        id TEXT PRIMARY KEY,
        category_id TEXT,
        period_type TEXT NOT NULL CHECK(period_type IN ('monthly','weekly')),
        limit_minor INTEGER NOT NULL CHECK(limit_minor > 0),
        currency TEXT NOT NULL,
        rollover_enabled INTEGER NOT NULL DEFAULT 0 CHECK(rollover_enabled IN (0,1)),
        start_date INTEGER NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK(is_active IN (0,1)),
        created_at INTEGER NOT NULL,
        FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE RESTRICT
      );
    ''');

    // 7. Savings Goals
    batch.execute('''
      CREATE TABLE IF NOT EXISTS savings_goals (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        target_minor INTEGER NOT NULL CHECK(target_minor > 0),
        currency TEXT NOT NULL,
        target_date INTEGER,
        linked_account_id TEXT,
        status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','completed','archived')),
        color_hex TEXT NOT NULL,
        icon_key TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (linked_account_id) REFERENCES accounts(id) ON DELETE SET NULL
      );
    ''');

    // 8. Goal Contributions
    batch.execute('''
      CREATE TABLE IF NOT EXISTS goal_contributions (
        id TEXT PRIMARY KEY,
        goal_id TEXT NOT NULL,
        account_id TEXT,
        transaction_id TEXT,
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        currency TEXT NOT NULL,
        contributed_at INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        FOREIGN KEY (goal_id) REFERENCES savings_goals(id) ON DELETE CASCADE,
        FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE SET NULL,
        FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE SET NULL
      );
    ''');

    // 9. Exchange Rates
    batch.execute('''
      CREATE TABLE IF NOT EXISTS exchange_rates (
        id TEXT PRIMARY KEY,
        from_currency TEXT NOT NULL,
        to_currency TEXT NOT NULL,
        rate_micros INTEGER NOT NULL CHECK(rate_micros > 0),
        effective_date INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      );
    ''');

    // 10. App Settings
    batch.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      );
    ''');

    // 11. Import History
    batch.execute('''
      CREATE TABLE IF NOT EXISTS import_history (
        id TEXT PRIMARY KEY,
        source_type TEXT NOT NULL,
        source_name TEXT NOT NULL,
        total_rows INTEGER NOT NULL DEFAULT 0,
        imported_rows INTEGER NOT NULL DEFAULT 0,
        skipped_duplicates INTEGER NOT NULL DEFAULT 0,
        failed_rows INTEGER NOT NULL DEFAULT 0,
        imported_at INTEGER NOT NULL
      );
    ''');

    // 12. Backup Metadata
    batch.execute('''
      CREATE TABLE IF NOT EXISTS backup_metadata (
        id TEXT PRIMARY KEY,
        file_name TEXT NOT NULL,
        file_path TEXT NOT NULL,
        schema_version INTEGER NOT NULL,
        size_bytes INTEGER NOT NULL,
        checksum_sha256 TEXT NOT NULL,
        is_encrypted INTEGER NOT NULL DEFAULT 0 CHECK(is_encrypted IN (0,1)),
        created_at INTEGER NOT NULL
      );
    ''');

    // Performance Indexes
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_occurred_at ON transactions(occurred_at DESC);',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_account ON transactions(account_id, occurred_at DESC);',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_category ON transactions(category_id, occurred_at DESC);',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_transfer_group ON transactions(transfer_group_id);',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_rates_pair_date ON exchange_rates(from_currency, to_currency, effective_date DESC);',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_goal_contrib_goal ON goal_contributions(goal_id, contributed_at DESC);',
    );

    await batch.commit(noResult: true);
  }
}
