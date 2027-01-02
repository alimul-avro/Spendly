import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendly/core/local_sync/local_sync.dart';
import 'package:spendly/core/local_sync/local_sync_widgets.dart';
import 'package:spendly/data/db/app_database.dart';
import 'package:spendly/data/db/spendly_sync.dart';
import 'package:spendly/data/repositories/spendly_repository.dart';
import 'package:spendly/domain/models/models.dart';
import 'package:spendly/domain/services/recurring_service.dart';

class Device {
  Device(this.phone, this.port);
  final bool phone;
  final int port;
  final dir = Directory.systemTemp.createTempSync('spendly_sync');
  late final db = AppDatabase(customPath: '${dir.path}/spendly.db');
  late final repo = SpendlyRepository(appDatabase: db);
  late LocalSync sync = make();
  LocalSync make() => spendlySync(
    db,
    directory: () async => dir,
    testNetwork: true,
    isPhone: phone,
    port: port,
  );

  Future<void> close() async {
    sync.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await db.close();
    await _delete(dir);
  }
}

Future<void> until(Future<bool> Function() ok, [int seconds = 10]) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!await ok()) {
    if (DateTime.now().isAfter(end)) fail('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// Windows can keep a file that sync just wrote busy for a moment.
Future<void> _delete(Directory dir) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (true) {
    try {
      return dir.deleteSync(recursive: true);
    } on FileSystemException {
      if (DateTime.now().isAfter(end)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}

/// Free for TCP and UDP. Windows keeps whole ranges of ports for itself, for each of the two apart.
Future<int> _freePort() async {
  for (int wanted = 0;; wanted = 20000 + Random().nextInt(20000)) {
    int port = wanted;
    try {
      final ServerSocket tcp = await ServerSocket.bind('127.0.0.1', wanted);
      port = tcp.port;
      await tcp.close();
      (await RawDatagramSocket.bind('127.0.0.1', port, reuseAddress: false)).close();
      return port;
    } on SocketException catch (e) {
      debugPrint('Port $port is not free: ${e.osError}');
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Device pc, phone;
  setUp(() async {
    final port = await _freePort();
    pc = Device(false, port);
    phone = Device(true, port);
  });
  tearDown(() async {
    await phone.close();
    await pc.close();
  });

  Future<void> connect() async {
    await pc.sync.setOn(true);
    await phone.sync.setOn(true);
    pc.sync.onAsk = (a) => a.allow();
    await pc.sync.setOpen(true);
    await phone.sync.look();
    await phone.sync.connect(phone.sync.nearby.single, (_) async => true);
  }

  Future<Account> account(Device d, String name) => d.repo.createAccount(
    name: name,
    type: AccountType.cash,
    currency: 'BDT',
    openingBalanceMinor: 0,
  );
  Future<MoneyTransaction> spend(Device d, String account, String what) =>
      d.repo.addStandardTransaction(
        type: TransactionType.expense,
        amountMinor: 500,
        accountId: account,
        categoryId: 'cat_food',
        occurredAt: DateTime(2026, 12, 30),
        description: what,
      );

  test('money moves between two devices, and settings stay apart', () async {
    final a = await account(pc, 'Wallet'), b = await account(phone, 'bKash');
    await spend(pc, a.id, 'tea');
    await phone.repo.saveSettings(
      (await phone.repo.getSettings()).copyWith(
        languageCode: 'bn',
        reportingCurrency: 'USD',
      ),
    );
    await pc.repo.saveSettings(await pc.repo.getSettings());
    await connect();
    await until(
      () async =>
          (await phone.repo.getTransactions()).length == 1 &&
          (await pc.repo.getAccounts()).length == 2 &&
          (await phone.repo.getSettings()).reportingCurrency == 'BDT',
    );
    expect((await phone.repo.getSettings()).languageCode, 'bn');
    expect((await pc.repo.getSettings()).languageCode, 'en');
    expect(
      (await phone.repo.getCategories()).length,
      (await pc.repo.getCategories()).length,
    );

    await phone.repo.addTransfer(
      fromAccountId: a.id,
      toAccountId: b.id,
      sourceAmountMinor: 900,
      occurredAt: DateTime(2026, 12, 31),
    );
    await until(() async => (await pc.repo.getTransactions()).length == 3);
    final out = (await pc.repo.getTransactions()).firstWhere(
      (t) => t.type == TransactionType.transferOut,
    );
    await pc.repo.deleteTransaction(out.id);
    await until(() async => (await phone.repo.getTransactions()).length == 1);
  });

  test('a recurring rule is booked once, also when both devices do it', () async {
    final a = await account(pc, 'Wallet');
    await pc.repo.createRecurringRule(
      title: 'Rent',
      type: TransactionType.expense,
      amountMinor: 100,
      currency: 'BDT',
      accountId: a.id,
      frequency: RecurringFrequency.monthly,
      nextRunAt: DateTime(2026, 10, 1),
    );
    await connect();
    await until(
      () async => (await phone.repo.getRecurringRules()).length == 1,
    );
    final day = DateTime(2026, 12, 15);
    await Future.wait([
      RecurringService(pc.repo).processDueRules(asOf: day),
      RecurringService(phone.repo).processDueRules(asOf: day),
    ]);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect((await pc.repo.getTransactions()).length, 3);
    expect((await phone.repo.getTransactions()).length, 3);
  });

  test('off means no port, and sync goes on after a restart', () async {
    Future<bool> answers() async {
      try {
        (await Socket.connect('127.0.0.1', pc.port)).destroy();
        return true;
      } on SocketException {
        return false;
      }
    }

    expect(await answers(), isFalse);
    await connect();
    expect(await answers(), isTrue);
    await pc.sync.setOn(false);
    expect(await answers(), isFalse);
    final a = await account(pc, 'While off');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    pc.sync.dispose();
    pc.sync = pc.make();
    await pc.sync.start();
    expect(pc.sync.on, isFalse);
    expect(await phone.repo.getAccounts(), isEmpty);
    await pc.sync.setOn(true);
    await until(
      () async => (await phone.repo.getAccounts()).any((x) => x.id == a.id),
      25,
    );
    pc.sync.dispose();
    pc.sync = pc.make();
    await pc.sync.start();
    expect(pc.sync.on, isTrue);
    expect(pc.sync.devices.single.isPhone, isTrue);
  });

  test('an older copy of the data stops sync instead of undoing it', () async {
    await connect();
    await account(pc, 'Wallet');
    await until(() async => (await phone.repo.getAccounts()).length == 1);
    await phone.sync.setOn(false);
    await phone.sync.setOn(true);
    phone.sync.dispose();
    await (await phone.db.database).execute('UPDATE sync_state SET v=0');
    phone.sync = phone.make();
    await phone.sync.start();
    expect([phone.sync.on, phone.sync.replaced], [false, true]);
  });

  test('a notice says what arrived and from where', () async {
    await connect();
    final name = pc.sync.deviceName;
    await Future<void>.delayed(const Duration(seconds: 2));
    phone.sync.news.value = null;
    await account(pc, 'Wallet');
    await until(() async => phone.sync.news.value != null);
    expect(phone.sync.news.value, (from: name, count: 1));
  });

  test('a phone stays connected in the background, unless told not to', () async {
    await connect();
    expect(phone.sync.staysConnected, isTrue);
    phone.sync.didChangeAppLifecycleState(AppLifecycleState.paused);
    final a = await account(pc, 'In the background');
    await until(
      () async => (await phone.repo.getAccounts()).any((x) => x.id == a.id),
    );
    await phone.sync.setStaysConnected(false);
    phone.sync.didChangeAppLifecycleState(AppLifecycleState.paused);
    final b = await account(pc, 'Later');
    await Future<void>.delayed(const Duration(seconds: 2));
    expect((await phone.repo.getAccounts()).any((x) => x.id == b.id), isFalse);
    phone.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await until(
      () async => (await phone.repo.getAccounts()).any((x) => x.id == b.id),
    );
    phone.sync.dispose();
    phone.sync = phone.make();
    await phone.sync.start();
    expect(phone.sync.staysConnected, isFalse);
  });

  testWidgets('the notice is shown over the screens', (t) async {
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) => SyncNotice(phone.sync, child: child!),
        home: const Scaffold(),
      ),
    );
    phone.sync.news.value = (from: 'My PC', count: 2);
    await t.pump();
    expect(find.text('Synced from My PC: 2 changes'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 4));
  });
  test('a new database can be opened from two places at once', () async {
    final both = await Future.wait([pc.db.database, pc.db.database]);
    expect(identical(both[0], both[1]), isTrue);
    await pc.sync.setOn(true);
    expect(pc.sync.on, isTrue);
  });
  test('the keys are not readable in the file', () async {
    await connect();
    await pc.sync.setOn(false);
    final bytes = File('${pc.dir.path}/local_sync.dat').readAsBytesSync();
    expect(latin1.decode(bytes).contains('devices'), isFalse);
  }, skip: !Platform.isWindows);

  for (final bengali in [false, true]) {
    testWidgets('the section fits a narrow phone (bengali: $bengali)', (
      t,
    ) async {
      t.view.physicalSize = const Size(340, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: LocalSyncSettings(phone.sync, bengali: bengali),
            ),
          ),
        ),
      );
      expect(t.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(t.takeException(), isNull);
    });
  }
}
