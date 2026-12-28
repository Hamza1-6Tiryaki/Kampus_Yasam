import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../screens/auth_screen.dart';

/// Üyelik gerektiren işlemden önce çağrılır. Misafiri giriş/kayıt ekranına
/// yönlendirir; işlem yapılabilecekse true döner. Asıl denetim sunucudadır.
Future<bool> ensureMember(BuildContext context, WidgetRef ref) async {
  final container = ProviderScope.containerOf(context, listen: false);
  bool allowed() =>
      container.read(authServiceProvider) == null ||
      (container.read(accountProvider).valueOrNull?.isMember ?? false);
  if (allowed()) return true;

  final wantsToSignIn = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Giriş gerekli'),
      content: const Text(
        'Sahte ihbarları önlemek için ihbar, onay ve yorumlar öğrenci '
        'hesabıyla gönderilir. Giriş yapabilir veya hemen kayıt olabilirsin.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Giriş yap'),
        ),
      ],
    ),
  );
  if (wantsToSignIn != true || !context.mounted) return false;
  final signedIn = await Navigator.of(
    context,
  ).push(MaterialPageRoute<bool>(builder: (_) => const AuthScreen()));
  return signedIn ?? allowed();
}
