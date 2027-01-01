import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../core/local_sync/db_sync.dart';
import '../../core/local_sync/lan_transport.dart';
import '../../core/local_sync/local_sync.dart';
import 'app_database.dart';
import 'migrations.dart';

/// What Spendly shares between a person's devices. The looks of the app, the language, the
/// linked backup, and the lists of imports and backups stay on each device.
const spendlySyncTables = [
  SyncTable('accounts'),
  // Both devices start with the same ones, so the edited ones of the joined device count.
  SyncTable('categories', hubWins: true),
  SyncTable('subcategories'),
  SyncTable('recurring_rules'),
  SyncTable('transactions', files: {'attachment_path'}),
  SyncTable('budgets'),
  SyncTable('savings_goals'),
  SyncTable('goal_contributions'),
  SyncTable('exchange_rates', hubWins: true),
  SyncTable(
    'app_settings',
    onlyKeys: {'reporting_currency', 'grouping_style', 'first_day_of_week'},
    local: {'updated_at'},
    hubWins: true,
  ),
];

const spendlyLanApp = LanApp(
  id: 'spendly',
  name: 'Spendly',
  port: 47831,
  schema: SpendlyMigrations.currentVersion,
);

LocalSync spendlySync(
  AppDatabase database, {
  void Function()? onApplied,
  Future<Directory> Function()? directory,
  bool testNetwork = false,
  bool? isPhone,
  int? port,
}) => LocalSync(
  app: spendlyLanApp,
  tables: spendlySyncTables,
  db: () async => SqfliteSyncDb(await database.database),
  directory:
      directory ??
      () async => Directory(
        p.join((await getApplicationSupportDirectory()).path, 'local_sync'),
      ),
  onApplied: onApplied,
  testNetwork: testNetwork,
  isPhone: isPhone,
  port: port,
);

/// Lets sync use the app's own sqflite connection.
class SqfliteSyncDb implements SyncDb {
  SqfliteSyncDb(this._db);
  final DatabaseExecutor _db;

  @override
  Future<List<Row>> select(String sql, [List<Object?> args = const []]) =>
      _db.rawQuery(sql, args);

  @override
  Future<void> execute(String sql, [List<Object?> args = const []]) =>
      _db.execute(sql, args);

  @override
  Future<T> transaction<T>(Future<T> Function(SyncDb tx) work) {
    final db = _db;
    return db is Database
        ? db.transaction((t) => work(SqfliteSyncDb(t)))
        : work(this);
  }
}
