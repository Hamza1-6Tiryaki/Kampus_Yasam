import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../services/services.dart';
import '../theme/winter_theme.dart';
import 'admin_screen.dart';

enum AuthMode { studentLogin, studentRegister, staffLogin, staffRegister }

enum _Role { student, staff, admin }

/// Giriş yap / Kayıt ol sekmeleri ve hesap türü seçimi ile kimlik ekranı.
/// Yönetici yalnızca giriş yapar; kaydı yoktur.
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

  late bool _isRegister = switch (widget.initialMode) {
    AuthMode.studentRegister || AuthMode.staffRegister => true,
    _ => false,
  };
  late _Role _role = switch (widget.initialMode) {
    AuthMode.staffLogin || AuthMode.staffRegister => _Role.staff,
    _ => _Role.student,
  };
  bool get _isStaff => _role == _Role.staff;
  bool get _isAdmin => _role == _Role.admin;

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

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    // Giriş başarılı olunca bu ekran kapanır.
    final navigator = Navigator.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    await _run((auth) async {
      if (_isRegister) {
        if (_isStaff) {
          await auth.registerStaff(_email.text, _password.text);
        } else {
          await auth.registerStudent(_email.text, _password.text);
        }
      } else {
        if (_isAdmin) {
          await auth.signInAsAdmin(_email.text, _password.text);
          container.invalidate(isAdminProvider);
          // Üye girişi sayılmaz: bekleyen ihbar varsa açılmasın.
          if (navigator.canPop()) navigator.pop();
          unawaited(
            navigator.push(
              MaterialPageRoute<void>(builder: (_) => const AdminScreen()),
            ),
          );
          return;
        }
        if (_isStaff) {
          await auth.signInAsStaff(_email.text, _password.text);
        } else {
          await auth.signInAsStudent(_email.text, _password.text);
        }
      }
      _closeIfPushed();
    });
  }

  void _setTab({required bool isRegister}) {
    if (_isRegister == isRegister || _busy) return;
    setState(() {
      _isRegister = isRegister;
      if (isRegister && _isAdmin) _role = _Role.student;
      _error = null;
      _password.clear();
      _passwordConfirm.clear();
    });
  }

  void _setRole(_Role role) {
    if (_role == role || _busy) return;
    setState(() {
      _role = role;
      _error = null;
    });
  }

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
                      const SizedBox(height: 6),
                      Text(
                        _isRegister
                            ? _isStaff
                                  ? 'Kurum e-postan (@atauni.edu.tr) ve şifrenle kayıt ol. Yönetici onaylayınca giriş yapabilirsin.'
                                  : 'Öğrenci e-postan (@ogr.atauni.edu.tr) ve şifrenle hesap oluştur.'
                            : _isAdmin
                            ? 'Yönetici e-postan ve şifrenle yönetim paneline gir.'
                            : _isStaff
                            ? 'Kurum e-postan (@atauni.edu.tr) ve şifrenle görevli girişi yap.'
                            : 'Öğrenci e-postan (@ogr.atauni.edu.tr) ve şifrenle giriş yap.',
                        style: text.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _SelectButton(
                              key: const Key('sekme-giris'),
                              label: 'Giriş yap',
                              selected: !_isRegister,
                              onTap: () => _setTab(isRegister: false),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _SelectButton(
                              key: const Key('sekme-kayit'),
                              label: 'Kayıt ol',
                              selected: _isRegister,
                              onTap: () => _setTab(isRegister: true),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text('Hesap türü', style: text.labelLarge),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _SelectButton(
                              key: const Key('rol-ogrenci'),
                              label: 'Öğrenci',
                              icon: Icons.school_rounded,
                              selected: _role == _Role.student,
                              onTap: () => _setRole(_Role.student),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _SelectButton(
                              key: const Key('rol-gorevli'),
                              label: 'Görevli',
                              icon: Icons.engineering_rounded,
                              selected: _isStaff,
                              onTap: () => _setRole(_Role.staff),
                            ),
                          ),
                          if (!_isRegister) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: _SelectButton(
                                key: const Key('rol-yonetici'),
                                label: 'Yönetici',
                                icon: Icons.admin_panel_settings_rounded,
                                selected: _isAdmin,
                                onTap: () => _setRole(_Role.admin),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        key: const Key('eposta'),
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.email],
                        decoration: InputDecoration(
                          labelText: _isAdmin
                              ? 'Yönetici e-postası'
                              : _isStaff
                              ? 'Kurum e-postası'
                              : 'Öğrenci e-postası',
                          hintText: _isAdmin
                              ? null
                              : _isStaff
                              ? 'ad.soyad@atauni.edu.tr'
                              : 'ad.soyad@ogr.atauni.edu.tr',
                        ),
                        validator: (value) => _isAdmin
                            ? (value ?? '').contains('@')
                                  ? null
                                  : 'E-postanı yaz'
                            : _isStaff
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
                        textInputAction: _isRegister
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onFieldSubmitted: _isRegister ? null : (_) => _submit(),
                        autocorrect: false,
                        enableSuggestions: false,
                        obscureText: _obscurePassword,
                        autofillHints: [
                          _isRegister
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
                          if (_isRegister &&
                              v.length <
                                  SupabaseAuthService.minPasswordLength) {
                            return 'Şifre en az 6 karakter olmalı';
                          }
                          return null;
                        },
                      ),
                      if (_isRegister) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const Key('sifre-tekrar'),
                          controller: _passwordConfirm,
                          enabled: !_busy,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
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
                        key: const Key('gonder'),
                        onPressed: _busy ? null : _submit,
                        child: Text(
                          _busy
                              ? _isRegister
                                    ? 'Kayıt oluşturuluyor...'
                                    : 'Giriş yapılıyor...'
                              : _isRegister
                              ? 'Kayıt ol'
                              : 'Giriş yap',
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
                        'Onay kodu gönderilmez; şifren sunucuda özetlenerek '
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

class _SelectButton extends StatelessWidget {
  const _SelectButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: Material(
      color: selected ? WinterColors.primary : WinterColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? WinterColors.primary : WinterColors.border,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: 18,
                      color: selected ? Colors.white : WinterColors.ink,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : WinterColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
