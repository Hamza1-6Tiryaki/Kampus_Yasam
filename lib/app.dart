import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers.dart';
import 'ui/screens/auth_screen.dart';
import 'ui/screens/main_screen.dart';
import 'ui/theme/winter_theme.dart';

class KampusYasamApp extends ConsumerWidget {
  const KampusYasamApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Sunucu ayarlı değilse hesap da yoktur; uygulama yalnız bu telefonda çalışır.
    final hasAccounts = ref.watch(authServiceProvider) != null;
    final account = ref.watch(accountProvider);
    return MaterialApp(
      title: 'Kampüs Yaşam',
      debugShowCheckedModeBanner: false,
      theme: winterTheme(),
      // Takvim ve saat seçici de Türkçe olsun.
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: !hasAccounts || account.valueOrNull != null
          ? const MainScreen()
          : account.isLoading
          ? const Scaffold()
          : const AuthScreen(),
    );
  }
}
