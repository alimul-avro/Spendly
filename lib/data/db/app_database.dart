import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'migrations.dart';
import 'seed_data.dart';

/// Cross-platform local-first SQLite database manager for Spendly.
/// Uses `sqflite_common_ffi` on Windows desktop and automated tests, and native
/// `sqflite` on Android, with identical schema, foreign keys, and migrations.
class AppDatabase {
  static const String dbFileName = 'spendly.db';

  Database? _db;
  Future<Database>? _opening;
  final String? customPath;
  final bool inMemory;

  AppDatabase({this.customPath, this.inMemory = false});

  static bool _ffiInitialized = false;

  static void ensureFfiInitialized() {
    if (!_ffiInitialized &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      sqfliteFfiInit();
      _ffiInitialized = true;
    }
  }

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    // The screens and local sync ask for it at the same moment when the app starts.
    return _opening ??= _open()
        .then((db) => _db = db)
        .whenComplete(() => _opening = null);
  }

  Future<String> resolveDbPath() async {
    if (inMemory) return inMemoryDatabasePath;
    if (customPath != null) return customPath!;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      final supportDir = await getApplicationSupportDirectory();
      final dbDir = Directory(p.join(supportDir.path, 'data'));
      if (!await dbDir.exists()) {
        await dbDir.create(recursive: true);
      }
      return p.join(dbDir.path, dbFileName);
    } else {
      final dbDir = await sqflite.getDatabasesPath();
      return p.join(dbDir, dbFileName);
    }
  }

  Future<Database> _open() async {
    final path = await resolveDbPath();
    final bool useFfi =
        inMemory || Platform.isWindows || Platform.isLinux || Platform.isMacOS;

    if (useFfi) {
      ensureFfiInitialized();
      final factory = databaseFactoryFfi;
      final db = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: SpendlyMigrations.currentVersion,
          onConfigure: (db) async {
            await db.execute('PRAGMA foreign_keys = ON;');
            if (!inMemory) {
              await db.rawQuery('PRAGMA journal_mode = WAL;');
            }
          },
          onCreate: SpendlyMigrations.onCreate,
          onUpgrade: SpendlyMigrations.onUpgrade,
        ),
      );
      await SpendlySeedData.seedDefaultsIfNeeded(db);
      return db;
    } else {
      final db = await sqflite.openDatabase(
        path,
        version: SpendlyMigrations.currentVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON;');
        },
        onCreate: SpendlyMigrations.onCreate,
        onUpgrade: SpendlyMigrations.onUpgrade,
      );
      await SpendlySeedData.seedDefaultsIfNeeded(db);
      return db;
    }
  }

  /// Runs SQLite PRAGMA integrity_check and returns true only if 'ok'.
  Future<bool> verifyIntegrity() async {
    final db = await database;
    final rows = await db.rawQuery('PRAGMA integrity_check;');
    if (rows.isEmpty) return false;
    final val = rows.first.values.first?.toString().toLowerCase();
    return val == 'ok';
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
    }
    _db = null;
  }
}
