import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/db/app_database.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AppDatabase.ensureFfiInitialized();
  runApp(
    const ProviderScope(
      child: SpendlyApp(),
    ),
  );
}
