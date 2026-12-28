import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../services/services.dart';
import '../screens/admin_screen.dart';
import '../screens/auth_screen.dart';
import '../widgets/gamification_card.dart';

class AccountSheet extends ConsumerStatefulWidget {
  const AccountSheet({super.key});

  @override
  ConsumerState<AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<AccountSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await ref.read(authServiceProvider)!.signOut();
    } on AuthFailure catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Çıkış yapılamadı. Tekrar dene.';
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  void _openAuth({AuthMode? initialMode}) {
    final navigator = Navigator.of(context)..pop();
    navigator.push(
      MaterialPageRoute<bool>(
        builder: (_) => AuthScreen(initialMode: initialMode),
      ),
    );
  }

  void _openAdmin() => Navigator.of(context)
    ..pop()
    ..push(MaterialPageRoute<void>(builder: (_) => const AdminScreen()));

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountProvider).valueOrNull;
    final email = account?.email;
    final isStaff = account?.isStaff ?? false;
    final isAdmin = ref.watch(isAdminProvider).valueOrNull ?? false;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Hesabım', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (email != null) ...[
            if (isAdmin) ...[
              FilledButton.icon(
                onPressed: _busy ? null : _openAdmin,
                icon: const Icon(Icons.admin_panel_settings_rounded),
                label: const Text('Yönetim paneli'),
              ),
              const SizedBox(height: 16),
            ],
            if (isStaff) ...[
              const Row(
                children: [
                  Icon(Icons.engineering_rounded),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Görevli hesabı: ihbarları çözebilirsin.'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Text(
              'Profil e-postası',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 2),
            Text(email, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 12),
            const GamificationCard(),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: _busy ? null : _signOut,
              child: const Text('Çıkış yap'),
            ),
          ] else if (isAdmin) ...[
            Row(
              children: [
                Icon(
                  Icons.admin_panel_settings_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Yönetici oturumu',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Yönetici olarak girdin. İhbar ve yorum için ayrıca öğrenci hesabı gerekir.',
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _openAdmin,
              icon: const Icon(Icons.admin_panel_settings_rounded),
              label: const Text('Yönetim paneli'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _openAuth(initialMode: AuthMode.studentLogin),
              child: const Text('Öğrenci girişi'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : _signOut,
              child: const Text('Çıkış yap'),
            ),
          ] else ...[
            if (isStaff) ...[
              const Row(
                children: [
                  Icon(Icons.engineering_rounded),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Görevli hesabı: ihbarları çözebilirsin.'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            const Text(
              'Misafirsin: haritaya bakabilir ve rota alabilirsin. İhbar, onay '
              've yorum için giriş yap veya kayıt ol.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _openAuth(initialMode: AuthMode.studentLogin),
              child: const Text('Giriş yap'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _openAuth(initialMode: AuthMode.studentRegister),
              child: const Text('Kayıt ol'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : _signOut,
              child: const Text('Çıkış yap'),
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
