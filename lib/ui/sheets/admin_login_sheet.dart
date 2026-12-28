import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../widgets/community_widgets.dart';

/// Yönetici koduyla giriş; başarılıysa true ile kapanır.
class AdminLoginSheet extends ConsumerStatefulWidget {
  const AdminLoginSheet({super.key});

  @override
  ConsumerState<AdminLoginSheet> createState() => _AdminLoginSheetState();
}

class _AdminLoginSheetState extends ConsumerState<AdminLoginSheet> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'Yönetici kodunu yaz.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      error = await ref.read(adminRepositoryProvider)!.signIn(_code.text);
    } on NotAllowedException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Giriş yapılamadı. İnternetini kontrol et.';
    }
    if (!mounted) return;
    if (error == null) {
      ref.invalidate(isAdminProvider);
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => FormSheet(
    title: 'Yönetici girişi',
    children: [
      TextField(
        key: const Key('yonetici-kodu'),
        controller: _code,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(labelText: 'Yönetici kodu'),
      ),
      const SizedBox(height: 12),
      if (_error case final error?) FormError(error),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_busy ? 'Giriş yapılıyor...' : 'Panele gir'),
      ),
    ],
  );
}
