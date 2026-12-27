import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/device/device_services.dart';
import 'core/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final installId = await loadInstallId();
  runApp(
    ProviderScope(
      overrides: [installIdProvider.overrideWithValue(installId)],
      child: const KampusYasamApp(),
    ),
  );
}
