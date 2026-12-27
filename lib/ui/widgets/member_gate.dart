import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../screens/auth_screen.dart';

/// Üniversite profil e-postası gerektiren işlemden önce çağrılır. Misafiri
/// e-posta ekleme ekranına yönlendirir; işlem yapılabilecekse true döner.
/// Asıl denetim sunucudadır.
Future<bool> ensureMember(BuildContext context, WidgetRef ref) async {
  final container = ProviderScope.containerOf(context, listen: false);
  bool allowed() =>
      container.read(authServiceProvider) == null ||
      (container.read(accountProvider).valueOrNull?.isMember ?? false);
  if (allowed()) return true;

  final wantsToAddEmail = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Üniversite e-postası gerekli'),
      content: const Text(
        'Sahte ihbarları önlemek için ihbar, onay ve yorumlar üniversite '
        'e-postasıyla gönderilir. Onay kodu gerekmeden profiline '
        'ekleyebilirsin.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('E-posta ekle'),
        ),
      ],
    ),
  );
  if (wantsToAddEmail != true || !context.mounted) return false;
  final saved = await Navigator.of(
    context,
  ).push(MaterialPageRoute<bool>(builder: (_) => const AuthScreen()));
  return saved ?? allowed();
}
