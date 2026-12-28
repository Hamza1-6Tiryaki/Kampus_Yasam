import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../screens/auth_screen.dart';
import 'common.dart';

/// Üyelik gerektiren işlemden önce çağrılır. Misafiri giriş/kayıt ekranına
/// yönlendirir; işlem yapılabilecekse true döner. Asıl denetim sunucudadır.
Future<bool> ensureMember(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  bool allowed() =>
      container.read(authServiceProvider) == null ||
      (container.read(accountProvider).valueOrNull?.isMember ?? false);
  if (allowed()) return true;

  final wantsToSignIn = await confirmAction(
    context,
    title: 'Giriş gerekli',
    text:
        'Sahte ihbarları önlemek için ihbar, onay ve yorumlar öğrenci '
        'hesabıyla gönderilir. Giriş yapabilir veya hemen kayıt olabilirsin.',
    action: 'Giriş yap',
  );
  if (!wantsToSignIn || !context.mounted) return false;
  final signedIn = await Navigator.of(
    context,
  ).push(MaterialPageRoute<bool>(builder: (_) => const AuthScreen()));
  // Hesap bilgisi geç gelse de yeni giriş sayılır; onay bekleyen görevli ve
  // yönetici sayılmaz.
  return signedIn ?? allowed();
}
