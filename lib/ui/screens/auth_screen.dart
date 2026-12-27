import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../services/services.dart';
import '../theme/winter_theme.dart';

/// Giriş ve kayıt. Uygulama açılışında ya da misafir bir işlem yapmak
/// istediğinde ayrı sayfa olarak gösterilir.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.startWithRegister = false});

  final bool startWithRegister;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  static const _minPasswordLength = 8;

  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _registering = widget.startWithRegister;
  bool _showPassword = false;
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(AuthService auth) action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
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

  void _closeIfPushed() {
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    await _run((auth) async {
      final email = _email.text, password = _password.text;
      if (!_registering) {
        await auth.signIn(email: email, password: password);
      } else if (await auth.register(email: email, password: password)) {
        if (!mounted) return;
        setState(() {
          _registering = false;
          _info =
              'E-postana bir onay bağlantısı gönderildi. Ona dokunduktan '
              'sonra buradan giriş yap.';
        });
        return;
      }
      _closeIfPushed();
    });
  }

  void _setMode(bool registering) => setState(() {
    _registering = registering;
    _error = null;
    _info = null;
  });

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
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
                        _registering
                            ? 'Üniversite e-postanla hesap aç, buzlanmayı '
                                  'bildir ve arkadaşlarının yolunu aç.'
                            : 'İhbar göndermek ve onaylamak için üniversite '
                                  'e-postanla giriş yap.',
                        style: text.bodyMedium,
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        key: const Key('eposta'),
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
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
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('sifre'),
                        controller: _password,
                        enabled: !_busy,
                        obscureText: !_showPassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        autofillHints: [
                          _registering
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        decoration: InputDecoration(
                          labelText: 'Şifre',
                          helperText: _registering
                              ? 'En az $_minPasswordLength karakter'
                              : null,
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _showPassword = !_showPassword),
                            tooltip: _showPassword
                                ? 'Şifreyi gizle'
                                : 'Şifreyi göster',
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off_rounded
                                  : Icons.visibility_rounded,
                            ),
                          ),
                        ),
                        validator: (value) {
                          final length = value?.length ?? 0;
                          if (length == 0) return 'Şifreni yaz';
                          return _registering && length < _minPasswordLength
                              ? 'En az $_minPasswordLength karakter olmalı'
                              : null;
                        },
                      ),
                      if (_error ?? _info case final message?) ...[
                        const SizedBox(height: 16),
                        Semantics(
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _error != null
                                  ? WinterColors.hazardSoft
                                  : WinterColors.primarySoft,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _error != null
                                    ? WinterColors.hazard
                                    : WinterColors.primary,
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
                              ? 'Bekle...'
                              : _registering
                              ? 'Kayıt ol'
                              : 'Giriş yap',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _busy ? null : () => _setMode(!_registering),
                        child: Text(
                          _registering
                              ? 'Hesabın var mı? Giriş yap'
                              : 'Hesabın yok mu? Kayıt ol',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (!canPop) ...[
                        const SizedBox(height: 8),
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
                        'E-postan diğer kullanıcılara gösterilmez; yalnızca proje '
                        'ekibi görebilir.',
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
