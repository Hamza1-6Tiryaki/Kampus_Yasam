import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers.dart';
import 'ui/screens/auth_screen.dart';
import 'ui/screens/home_screen.dart';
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
      home: !hasAccounts || account.valueOrNull != null
          ? const HomeScreen()
          : account.isLoading
          ? const Scaffold()
          : const AuthScreen(),
    );
  }
}
