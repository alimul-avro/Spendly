import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/local_sync/sync_background.dart';
import 'core/services/app_updater.dart';
import 'data/db/app_database.dart';
import 'providers/spendly_providers.dart';

/// Android starts it with `--background` after a restart of the phone, when only local sync
/// is needed. Then the screens wait for a window.
Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  AppDatabase.ensureFfiInitialized();
  final container = ProviderContainer();
  if (arguments.contains('--background')) {
    final window = firstWindow();
    container.read(localSyncProvider);
    await window;
  }
  _updateInTray();
  runApp(
    UncontrolledProviderScope(container: container, child: const SpendlyApp()),
  );
}

/// An update also installs by itself while the window is closed and sync goes on in the tray.
void _updateInTray() {
  final updater = AppUpdater.instance, background = SyncBackground.instance;
  Future<void> look() async {
    if (updater.step == UpdateStep.ready && await background.isHidden()) {
      await updater.installHidden();
    }
  }

  updater.addListener(look);
  background.onHidden = look;
}