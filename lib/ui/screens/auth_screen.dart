import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../services/services.dart';
import '../theme/winter_theme.dart';

enum AuthMode { studentLogin, studentRegister, staff }

/// Öğrenci girişi, öğrenci kayıt, görevli girişi ve misafir devam ekranı.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.initialMode});

  final AuthMode? initialMode;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordConfirm = TextEditingController();

  /// Null iken hangi girişin kullanılacağı sorulur.
  late AuthMode? _mode = widget.initialMode;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordConfirm.dispose();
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

  Future<void> _submit(AuthMode mode) async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    await _run((auth) async {
      switch (mode) {
        case AuthMode.studentLogin:
          await auth.signInAsStudent(_email.text, _password.text);
        case AuthMode.studentRegister:
          await auth.registerStudent(_email.text, _password.text);
        case AuthMode.staff:
          await auth.signInAsStaff(_email.text, _password.text);
      }
      _closeIfPushed();
    });
  }

  void _choose(AuthMode? mode) => setState(() {
    _mode = mode;
    _error = null;
    _password.clear();
    _passwordConfirm.clear();
  });

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final mode = _mode ?? (canPop ? AuthMode.studentLogin : null);
    return mode == null ? _buildChoice(context) : _buildForm(context, mode);
  }

  Widget _buildChoice(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Kampüs Yaşam', style: text.titleLarge),
                  const SizedBox(height: 8),
                  Text('Nasıl giriş yapacaksın?', style: text.bodyMedium),
                  const SizedBox(height: 24),
                  _EntryCard(
                    icon: Icons.school_rounded,
                    title: 'Öğrenci girişi',
                    detail: 'E-posta ve şifrenle giriş yap.',
                    onTap: () => _choose(AuthMode.studentLogin),
                  ),
                  const SizedBox(height: 12),
                  _EntryCard(
                    icon: Icons.person_add_alt_1_rounded,
                    title: 'Kayıt ol',
                    detail: 'Yeni @ogr.atauni.edu.tr hesabı oluştur.',
                    onTap: () => _choose(AuthMode.studentRegister),
                  ),
                  const SizedBox(height: 12),
                  _EntryCard(
                    icon: Icons.engineering_rounded,
                    title: 'Görevli girişi',
                    detail: 'İhbarları çöz, yolu yeniden aç.',
                    onTap: () => _choose(AuthMode.staff),
                  ),
                  if (_error case final message?) ...[
                    const SizedBox(height: 16),
                    Text(message, style: text.bodyMedium),
                  ],
                  const SizedBox(height: 20),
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
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, AuthMode mode) {
    final canPop = Navigator.of(context).canPop();
    final isStaff = mode == AuthMode.staff;
    final isRegister = mode == AuthMode.studentRegister;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: canPop
          ? AppBar()
          : AppBar(
              leading: BackButton(
                onPressed: _busy ? null : () => _choose(null),
              ),
            ),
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
                      Text(switch (mode) {
                        AuthMode.studentLogin => 'Öğrenci girişi',
                        AuthMode.studentRegister => 'Kayıt ol',
                        AuthMode.staff => 'Görevli girişi',
                      }, style: text.titleLarge),
                      const SizedBox(height: 8),
                      Text(switch (mode) {
                        AuthMode.studentLogin =>
                          'İhbar göndermek, onaylamak ve yorum yazmak için '
                              '@ogr.atauni.edu.tr e-postan ve şifrenle giriş yap.',
                        AuthMode.studentRegister =>
                          '@ogr.atauni.edu.tr öğrenci e-postan ve şifrenle '
                              'yeni hesap oluştur.',
                        AuthMode.staff =>
                          'Kurum e-postanı ve sana verilen şifreyi yaz.',
                      }, style: text.bodyMedium),
                      const SizedBox(height: 24),
                      TextFormField(
                        key: const Key('eposta'),
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.email],
                        decoration: InputDecoration(
                          labelText: isStaff
                              ? 'Kurum e-postası'
                              : 'Öğrenci e-postası',
                          hintText: isStaff
                              ? 'ad.soyad@atauni.edu.tr'
                              : 'ad.soyad@ogr.atauni.edu.tr',
                        ),
                        validator: (value) => isStaff
                            ? SupabaseAuthService.isStaffEmail(value ?? '')
                                  ? null
                                  : '@atauni.edu.tr adresini yaz'
                            : SupabaseAuthService.isStudentEmail(value ?? '')
                            ? null
                            : '@ogr.atauni.edu.tr adresini yaz',
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('sifre'),
                        controller: _password,
                        enabled: !_busy,
                        textInputAction: isRegister
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onFieldSubmitted: isRegister
                            ? null
                            : (_) => _submit(mode),
                        autocorrect: false,
                        enableSuggestions: false,
                        obscureText: _obscurePassword,
                        autofillHints: [
                          isRegister
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        decoration: InputDecoration(
                          labelText: 'Şifre',
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Şifreyi göster'
                                : 'Şifreyi gizle',
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          final v = value ?? '';
                          if (v.trim().isEmpty) return 'Şifreni yaz';
                          if (isRegister &&
                              v.length <
                                  SupabaseAuthService.minPasswordLength) {
                            return 'Şifre en az 6 karakter olmalı';
                          }
                          return null;
                        },
                      ),
                      if (isRegister) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const Key('sifre-tekrar'),
                          controller: _passwordConfirm,
                          enabled: !_busy,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(mode),
                          autocorrect: false,
                          enableSuggestions: false,
                          obscureText: _obscureConfirm,
                          autofillHints: const [AutofillHints.newPassword],
                          decoration: InputDecoration(
                            labelText: 'Şifre (tekrar)',
                            suffixIcon: IconButton(
                              tooltip: _obscureConfirm
                                  ? 'Şifreyi göster'
                                  : 'Şifreyi gizle',
                              onPressed: () => setState(
                                () => _obscureConfirm = !_obscureConfirm,
                              ),
                              icon: Icon(
                                _obscureConfirm
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (value) {
                            if ((value ?? '').isEmpty) {
                              return 'Şifreni tekrar yaz';
                            }
                            if (value != _password.text) {
                              return 'Şifreler eşleşmiyor';
                            }
                            return null;
                          },
                        ),
                      ],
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
                        onPressed: _busy ? null : () => _submit(mode),
                        child: Text(
                          _busy
                              ? isRegister
                                    ? 'Kayıt oluşturuluyor...'
                                    : 'Giriş yapılıyor...'
                              : isRegister
                              ? 'Kayıt ol'
                              : 'Giriş yap',
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (mode == AuthMode.studentLogin)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _choose(AuthMode.studentRegister),
                          child: const Text('Hesabın yok mu? Kayıt ol'),
                        )
                      else if (mode == AuthMode.studentRegister)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _choose(AuthMode.studentLogin),
                          child: const Text('Zaten hesabın var mı? Giriş yap'),
                        ),
                      if (canPop) ...[
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _choose(
                                  isStaff
                                      ? AuthMode.studentLogin
                                      : AuthMode.staff,
                                ),
                          child: Text(
                            isStaff ? 'Öğrenci girişi' : 'Görevli girişi',
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        isStaff
                            ? 'Görevli şifren yoksa uygulamayı yöneten birimden iste.'
                            : 'Onay kodu gönderilmez; şifren sunucuda özetlenerek '
                                  'saklanır ve e-postan diğer kullanıcılara gösterilmez.',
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

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, size: 32, color: WinterColors.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: text.titleMedium),
                    const SizedBox(height: 2),
                    Text(detail, style: text.bodySmall),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
