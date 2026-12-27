import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../services/services.dart';
import '../theme/winter_theme.dart';

/// Üniversite profil e-postası ekleme ve misafir devam ekranı.
/// Onay kodu/e-postası göndermez; e-posta doğrudan profil tablosuna kaydedilir.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({
    super.key,
    this.startWithRegister = false,
    this.initialEmail,
  });

  final bool startWithRegister;
  final String? initialEmail;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(AuthService auth) action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(ref.read(authServiceProvider)!);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'İşlem tamamlanamadı. Tekrar dene.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Ayrı sayfa olarak açıldıysa başarıyı çağırana bildirerek kapanır.
  void _closeIfPushed() {
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    await _run((auth) async {
      await auth.saveProfileEmail(_email.text);
      _closeIfPushed();
    });
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final isEditing = widget.initialEmail != null;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: canPop ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Kampüs Yaşam', style: text.titleLarge),
                      const SizedBox(height: 8),
                      Text(
                        isEditing
                            ? 'Profilindeki üniversite e-postasını güncelle.'
                            : 'İhbar göndermek, onaylamak ve yorum yazmak için '
                                  'üniversite e-postanı profiline ekle.',
                        style: text.bodyMedium,
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        key: const Key('eposta'),
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        autocorrect: false,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(
                          labelText: 'Üniversite e-postası',
                          hintText: 'ad.soyad@ogr.atauni.edu.tr',
                        ),
                        validator: (value) =>
                            SessionServiceImpl.isValidAtauniEmail(value ?? '')
                            ? null
                            : '@ogr.atauni.edu.tr ya da @atauni.edu.tr '
                                  'adresini yaz',
                      ),
                      if (_error case final message?) ...[
                        const SizedBox(height: 16),
                        Semantics(
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: WinterColors.hazardSoft,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: WinterColors.hazard,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              message,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: WinterColors.ink,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: Text(
                          _busy
                              ? 'Kaydediliyor...'
                              : isEditing
                              ? 'E-postayı güncelle'
                              : 'E-postayı kaydet',
                        ),
                      ),
                      if (!canPop) ...[
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _run((auth) => auth.continueAsGuest()),
                          child: const Text(
                            'Misafir olarak haritaya bak',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Onay kodu gönderilmez; e-postan yalnızca profil '
                        'e-postası olarak kaydedilir ve diğer kullanıcılara '
                        'gösterilmez.',
                        style: text.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
