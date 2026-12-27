import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'app.dart';
import 'config/app_config.dart';
import 'core/device/device_services.dart';
import 'core/providers.dart';
import 'services/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final installId = await loadInstallId();
  SupabaseBackend? backend;
  AuthService? auth;
  if (AppConfig.isSupabaseConfigured) {
    final supabase = await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );
    backend = SupabaseBackend(supabase.client);
    auth = SupabaseAuthService(
      supabase.client.auth,
      emailStore: const ProfileEmailStore(getApplicationSupportDirectory),
    );
  }
  runApp(
    ProviderScope(
      overrides: [
        installIdProvider.overrideWithValue(installId),
        liveBackendProvider.overrideWithValue(backend),
        authServiceProvider.overrideWithValue(auth),
      ],
      child: const KampusYasamApp(),
    ),
  );
}
