import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../services/services.dart';
import '../screens/auth_screen.dart';

class AccountSheet extends ConsumerStatefulWidget {
  const AccountSheet({super.key});

  @override
  ConsumerState<AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<AccountSheet> {
  String? _error;

  Future<void> _signOut() async {
    try {
      await ref.read(authServiceProvider)!.signOut();
      if (mounted) Navigator.of(context).pop();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _openAuth({required bool register}) {
    final navigator = Navigator.of(context)..pop();
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => AuthScreen(startWithRegister: register),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(accountProvider).valueOrNull?.email;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Hesabım', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (email != null) ...[
            Text(email),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: _signOut, child: const Text('Çıkış yap')),
          ] else ...[
            const Text(
              'Misafirsin: haritaya bakabilir ve rota alabilirsin. İhbar, onay '
              've yorum için üniversite e-postanla giriş yap.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _openAuth(register: true),
              child: const Text('Kayıt ol'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _openAuth(register: false),
              child: const Text('Giriş yap'),
            ),
          ],
          if (_error case final error?) ...[
            const SizedBox(height: 12),
            Text(error),
          ],
        ],
      ),
    );
  }
}
