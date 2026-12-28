import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../services/services.dart';
import '../theme/winter_theme.dart';

enum _Entry { student, staff }

/// Öğrenci ve görevli girişi ile misafir devam ekranı.
/// Onay kodu/e-postası göndermez; e-posta doğrudan profil tablosuna kaydedilir.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  final _code = TextEditingController();

  /// Null iken hangi girişin kullanılacağı sorulur.
  _Entry? _entry;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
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
      if (_entry == _Entry.staff) {
        await auth.signInAsStaff(_email.text, _code.text);
      } else {
        await auth.saveProfileEmail(_email.text);
      }
      _closeIfPushed();
    });
  }

  void _choose(_Entry? entry) => setState(() {
    _entry = entry;
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final entry =
        _entry ??
        (canPop || widget.initialEmail != null ? _Entry.student : null);
    return entry == null ? _buildChoice(context) : _buildForm(context, entry);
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
                    detail: 'İhbar gönder, onayla, yorum yaz.',
                    onTap: () => _choose(_Entry.student),
                  ),
                  const SizedBox(height: 12),
                  _EntryCard(
                    icon: Icons.engineering_rounded,
                    title: 'Görevli girişi',
                    detail: 'İhbarları çöz, yolu yeniden aç.',
                    onTap: () => _choose(_Entry.staff),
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

  Widget _buildForm(BuildContext context, _Entry entry) {
    final canPop = Navigator.of(context).canPop();
    final isStaff = entry == _Entry.staff;
    final isEditing = widget.initialEmail != null;
    final editingStaff =
        isEditing && (ref.watch(accountProvider).valueOrNull?.isStaff ?? false);
    final requireStaffEmail = isStaff || editingStaff;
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
                      Text(
                        isEditing
                            ? 'E-postayı değiştir'
                            : isStaff
                            ? 'Görevli girişi'
                            : 'Öğrenci girişi',
                        style: text.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isEditing
                            ? editingStaff
                                  ? 'Profilindeki kurum e-postasını güncelle.'
                                  : 'Profilindeki öğrenci e-postasını güncelle.'
                            : isStaff
                            ? 'Kurum e-postanı ve sana verilen görevli kodunu yaz.'
                            : 'İhbar göndermek, onaylamak ve yorum yazmak için '
                                  '@ogr.atauni.edu.tr öğrenci e-postanı profiline ekle.',
                        style: text.bodyMedium,
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        key: const Key('eposta'),
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: isStaff
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onFieldSubmitted: isStaff ? null : (_) => _submit(),
                        autocorrect: false,
                        autofillHints: const [AutofillHints.email],
                        decoration: InputDecoration(
                          labelText: requireStaffEmail
                              ? 'Kurum e-postası'
                              : 'Öğrenci e-postası',
                          hintText: requireStaffEmail
                              ? 'ad.soyad@atauni.edu.tr'
                              : 'ad.soyad@ogr.atauni.edu.tr',
                        ),
                        validator: (value) => requireStaffEmail
                            ? SupabaseAuthService.isStaffEmail(value ?? '')
                                  ? null
                                  : '@atauni.edu.tr adresini yaz'
                            : SupabaseAuthService.isStudentEmail(value ?? '')
                            ? null
                            : '@ogr.atauni.edu.tr adresini yaz',
                      ),
                      if (isStaff) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const Key('gorevli-kodu'),
                          controller: _code,
                          enabled: !_busy,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                          autocorrect: false,
                          enableSuggestions: false,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Görevli kodu',
                          ),
                          validator: (value) => (value ?? '').trim().isEmpty
                              ? 'Görevli kodunu yaz'
                              : null,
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
                        onPressed: _busy ? null : _submit,
                        child: Text(
                          _busy
                              ? 'Kaydediliyor...'
                              : isEditing
                              ? 'E-postayı güncelle'
                              : isStaff
                              ? 'Görevli olarak gir'
                              : 'E-postayı kaydet',
                        ),
                      ),
                      if (canPop && !isEditing) ...[
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _choose(
                                  isStaff ? _Entry.student : _Entry.staff,
                                ),
                          child: Text(
                            isStaff ? 'Öğrenci girişi' : 'Görevli girişi',
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        isStaff
                            ? 'Kodun yoksa uygulamayı yöneten birimden iste.'
                            : 'Onay kodu gönderilmez; e-postan yalnızca profil '
                                  'e-postası olarak kaydedilir ve diğer '
                                  'kullanıcılara gösterilmez.',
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
