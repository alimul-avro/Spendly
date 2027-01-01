import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/local_sync/local_sync_widgets.dart';
import 'core/theme/spendly_theme.dart';
import 'core/services/update_widgets.dart';
import 'domain/models/models.dart';
import 'presentation/widgets/app_shell.dart';
import 'providers/spendly_providers.dart';

class SpendlyApp extends ConsumerWidget {
  const SpendlyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final sync = ref.watch(localSyncProvider);

    final themeMode = switch (settings.themeMode) {
      SpendlyThemeMode.light => ThemeMode.light,
      SpendlyThemeMode.dark => ThemeMode.dark,
      SpendlyThemeMode.system => ThemeMode.system,
    };

    return MaterialApp(
      title: 'Spendly',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: SpendlyTheme.build(
        isDark: false,
        languageCode: settings.languageCode,
      ),
      darkTheme: SpendlyTheme.build(
        isDark: true,
        languageCode: settings.languageCode,
      ),
      locale: Locale(settings.languageCode),
      supportedLocales: const [
        Locale('en'),
        Locale('bn'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const SpendlyAppShell(),
      builder: (context, child) => UpdateGate(
        bengali: settings.languageCode == 'bn',
        child: SyncNotice(
          sync,
          bengali: settings.languageCode == 'bn',
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
