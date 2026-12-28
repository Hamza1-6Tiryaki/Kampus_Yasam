import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../services/services.dart';
import '../screens/admin_screen.dart';
import '../screens/auth_screen.dart';
import '../widgets/gamification_card.dart';
import 'admin_login_sheet.dart';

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

  Future<void> _openAdmin({required bool isAdmin}) async {
    final navigator = Navigator.of(context);
    if (!isAdmin) {
      final signedIn = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => const AdminLoginSheet(),
      );
      if (signedIn != true || !mounted) return;
    }
    navigator
      ..pop()
      ..push(MaterialPageRoute<void>(builder: (_) => const AdminScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountProvider).valueOrNull;
    final email = account?.email;
    final isStaff = account?.isStaff ?? false;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Hesabım', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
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
          if (email != null) ...[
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
          ] else ...[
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
          if (ref.watch(adminRepositoryProvider) != null) ...[
            const SizedBox(height: 8),
            if (ref.watch(isAdminProvider).valueOrNull ?? false)
              FilledButton.icon(
                onPressed: () => _openAdmin(isAdmin: true),
                icon: const Icon(Icons.admin_panel_settings_rounded),
                label: const Text('Yönetim paneli'),
              )
            else
              TextButton(
                onPressed: () => _openAdmin(isAdmin: false),
                child: const Text('Yönetici girişi'),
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
