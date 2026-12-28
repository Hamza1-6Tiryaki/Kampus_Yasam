import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Telefondaki oturum. Profil e-postası olmayan kullanıcı misafirdir: haritaya
/// bakar, ihbar ve yorum gönderemez.
class Account {
  const Account({this.email, this.isStaff = false, this.adminEmail});

  /// Yönetici girişinde kullanılan adres; üyelik vermez.
  final String? adminEmail;

  final String? email;

  /// Sunucudaki görevli listesinde mi?
  final bool isStaff;

  bool get isMember => email != null;
}

/// Kullanıcıya olduğu gibi gösterilebilecek hesap hatası.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class AuthService {
  /// Önce güncel durumu verir; oturum yoksa null.
  Stream<Account?> watchAccount();

  /// `@ogr.atauni.edu.tr` e-postası ve şifreyle yeni öğrenci hesabı oluşturur.
  Future<void> registerStudent(String email, String password);

  /// `@ogr.atauni.edu.tr` e-postası ve şifreyle öğrenci girişi yapar.
  Future<void> signInAsStudent(String email, String password);

  /// Kurum e-postası (`@atauni.edu.tr`) ve şifreyle görevli kaydı açar; giriş için
  /// yönetici onayı gerekir.
  Future<void> registerStaff(String email, String password);

  /// Kurum e-postası (`@atauni.edu.tr`) ve görevli şifresiyle giriş yapar.
  Future<void> signInAsStaff(String email, String password);

  /// Yönetici hesabı SQL Editor'de oluşturulur; uygulamadan kayıt olunmaz.
  Future<void> signInAsAdmin(String email, String password);

  Future<void> continueAsGuest();

  Future<void> signOut();
}

/// Son bilinen hesabı telefonda saklar.
class AccountStore {
  const AccountStore(this._directory);

  final Future<Directory> Function() _directory;

  Future<File> _file() async =>
      File('${(await _directory()).path}/profil_epostasi.json');

  Future<Account?> read(String userId) async {
    try {
      final json = jsonDecode(await (await _file()).readAsString()) as Map;
      if (json['userId'] != userId) return null;
      return Account(
        email: json['email'] as String?,
        isStaff: json['isStaff'] as bool? ?? false,
      );
    } catch (_) {
      return null; // Dosya yok ya da bozuk; sunucudan okunur.
    }
  }

  /// [account] null ise kayıt silinir.
  Future<void> write(String userId, Account? account) async {
    try {
      final file = await _file();
      if (account != null) {
        await file.writeAsString(
          jsonEncode({
            'userId': userId,
            'email': account.email,
            'isStaff': account.isStaff,
          }),
          flush: true,
        );
      } else if (await file.exists()) {
        await file.delete();
      }
    } on Exception {
      // Yalnızca internetsiz açılışı etkiler.
    }
  }
}

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(
    this._auth, {
    SupabaseClient? client,
    this.store,
    this.retryDelay = const Duration(seconds: 20),
  }) : _client = client;

  static const _timeout = Duration(seconds: 12);
  static const int minPasswordLength = 6;

  final GoTrueClient _auth;
  final SupabaseClient? _client;
  final AccountStore? store;
  final Duration retryDelay;
  final _accounts = <String, Account>{};

  /// Hesabı sunucuyla karşılaştırılan kullanıcılar.
  final _checkedUsers = <String>{};
  final _loadingUsers = <String>{};

  /// Giriş sonucu beklenen boş oturum var; henüz hesap sayılmaz.
  bool _entering = false;
  final _profileChanges = StreamController<void>.broadcast();

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  Account? get _account {
    final user = _auth.currentUser;
    if (user == null || _entering) return null;
    final known = _accounts[user.id] ?? const Account();
    final authEmail = user.email;
    return Account(
      email:
          known.email ??
          (authEmail != null && authEmail.isNotEmpty ? authEmail : null),
      isStaff: known.isStaff,
      adminEmail: known.adminEmail,
    );
  }

  Future<void> _ensureProfileLoaded(String userId) async {
    if (_checkedUsers.contains(userId) || !_loadingUsers.add(userId)) return;
    try {
      // İnternetsiz açılışta üye misafir sanılmasın.
      final saved = await store?.read(userId);
      if (saved != null && !_accounts.containsKey(userId)) {
        _setAccount(userId, saved);
      }
      final isStaff = await _supabase
          .rpc<Object?>('is_staff')
          .timeout(_timeout);
      final row = await _supabase
          .from('profiles')
          .select('email')
          .eq('user_id', userId)
          .maybeSingle()
          .timeout(_timeout);
      // Beklerken kullanıcı giriş yapmış olabilir; onu ezme.
      if (!_checkedUsers.add(userId)) return;
      final email = row?['email'] as String?;
      final account = Account(
        email: email != null && email.isNotEmpty ? email : null,
        isStaff: isStaff == true,
        adminEmail: _accounts[userId]?.adminEmail,
      );
      _setAccount(userId, account);
      await store?.write(userId, account);
    } catch (_) {
      // Ağ hatasında mevcut oturum bozulmaz.
      Timer(retryDelay, () {
        if (_auth.currentUser?.id == userId) _ensureProfileLoaded(userId);
      });
    } finally {
      _loadingUsers.remove(userId);
    }
  }

  /// Görevlilik ya da profil sunucuda değişmiş olabilir: oturumdaki hesabı
  /// yeniden sorgular. Ağ yoksa mevcut hesap korunur, kendiliğinden yeniden denenir.
  Future<void> refreshProfile() async {
    final userId = _auth.currentUser?.id;
    if (userId == null) return;
    _checkedUsers.remove(userId);
    await _ensureProfileLoaded(userId);
  }

  void _setAccount(String userId, Account account) {
    _accounts[userId] = account;
    _profileChanges.add(null);
  }

  @override
  Stream<Account?> watchAccount() => Stream.multi((out) {
    void emit() {
      final user = _auth.currentUser;
      out.add(_account);
      if (user != null && !_entering) unawaited(_ensureProfileLoaded(user.id));
    }

    emit();
    final authSub = _auth.onAuthStateChange.listen(
      (_) => emit(),
      onError: (_) {}, // Ağ hatası oturumu kapatmaz.
    );
    final profileSub = _profileChanges.stream.listen((_) => emit());
    out.onCancel = () {
      authSub.cancel();
      profileSub.cancel();
    };
  });

  /// Sunucudaki giriş ya da kayıt fonksiyonunu çağırır; 'ok' dönerse
  /// [account] hatırlanır. Oturum yoksa önce boş bir oturum açılır: sonuç belli
  /// olana kadar gizlenir ki giriş ekranı kapanıp hata mesajı kaybolmasın,
  /// başarısızsa kapatılır.
  Future<Object?> _enter(
    String function,
    Map<String, Object?> params, {
    Account? account,
  }) => _run(() async {
    final hadSession = _auth.currentUser != null;
    _entering = !hadSession;
    Object? result;
    try {
      if (!hadSession) await _auth.signInAnonymously();
      result = await _supabase.rpc<Object?>(function, params: params);
      if (result == 'ok' && account != null) {
        await _remember(_auth.currentUser!.id, account);
      }
      return result;
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202') rethrow;
      throw const AuthFailure('Bu işlem sunucuda henüz açılmadı.');
    } finally {
      if (!hadSession) {
        try {
          if (result != 'ok' && _auth.currentUser != null) {
            await _auth.signOut(scope: SignOutScope.local);
          }
        } finally {
          _entering = false;
          _profileChanges.add(null);
        }
      }
    }
  });

  static const _wrong = AuthFailure('E-posta veya şifre yanlış.');
  static const _wait = AuthFailure(
    'Çok fazla yanlış şifre denendi. 15 dakika sonra tekrar dene.',
  );

  static void _checkNewPassword(String password) {
    if (password.length < minPasswordLength) {
      throw const AuthFailure('Şifre en az 6 karakter olmalı.');
    }
  }

  static void _checkPassword(String password) {
    if (password.trim().isEmpty) throw const AuthFailure('Şifreni yaz.');
  }

  @override
  Future<void> registerStudent(String email, String password) async {
    final address = _studentEmail(email);
    _checkNewPassword(password);
    final result = await _enter('student_register', {
      'p_email': address,
      'p_password': password,
    }, account: Account(email: address));
    if (result != 'ok') {
      throw const AuthFailure('Bu e-posta zaten kayıtlı. Giriş yap.');
    }
  }

  @override
  Future<void> signInAsStudent(String email, String password) async {
    final address = _studentEmail(email);
    _checkPassword(password);
    final result = await _enter('student_sign_in', {
      'p_email': address,
      'p_password': password,
    }, account: Account(email: address));
    if (result != 'ok') throw result == 'wait' ? _wait : _wrong;
  }

  Future<void> _remember(String userId, Account account) async {
    _checkedUsers.add(userId);
    _setAccount(userId, account);
    await store?.write(userId, account);
  }

  @override
  Future<void> registerStaff(String email, String password) async {
    final address = _staffEmail(email);
    _checkNewPassword(password);
    final result = await _enter('staff_register', {
      'p_email': address,
      'p_password': password,
    });
    throw AuthFailure(
      result == 'pending'
          ? 'Kaydın alındı. Yönetici onaylayınca giriş yapabilirsin.'
          : 'Bu kurum e-postası zaten kayıtlı. Giriş yap.',
    );
  }

  @override
  Future<void> signInAsStaff(String email, String password) async {
    final address = _staffEmail(email);
    _checkPassword(password);
    final result = await _enter('staff_sign_in', {
      'p_email': address,
      'p_code': password,
    }, account: Account(email: address, isStaff: true));
    if (result == 'pending') {
      throw const AuthFailure('Kaydın yönetici onayı bekliyor.');
    }
    if (result != 'ok') throw result == 'wait' ? _wait : _wrong;
  }

  @override
  Future<void> signInAsAdmin(String email, String password) async {
    _checkPassword(password);
    final result = await _enter('admin_sign_in', {
      'p_email': email.trim().toLowerCase(),
      'p_password': password,
    }, account: Account(adminEmail: email.trim().toLowerCase()));
    if (result != 'ok') throw result == 'wait' ? _wait : _wrong;
  }

  /// Görevliler öğrenci adresiyle (@ogr.) giremez.
  static bool isStaffEmail(String email) =>
      _staffAddress.hasMatch(email.trim());

  static bool isStudentEmail(String email) =>
      _studentAddress.hasMatch(email.trim());

  static final _staffAddress = RegExp(
    r'^[a-z0-9._%+-]+@atauni\.edu\.tr$',
    caseSensitive: false,
  );
  static final _studentAddress = RegExp(
    r'^[a-z0-9._%+-]+@ogr\.atauni\.edu\.tr$',
    caseSensitive: false,
  );

  @override
  Future<void> continueAsGuest() => _run(_auth.signInAnonymously);

  @override
  Future<void> signOut() => _run(() async {
    final uid = _auth.currentUser?.id;
    await _auth.signOut();
    if (uid != null) {
      _accounts.remove(uid);
      _checkedUsers.remove(uid);
      await store?.write(uid, null);
    }
    _profileChanges.add(null);
  });

  static String _studentEmail(String input) {
    final email = input.trim().toLowerCase();
    if (!isStudentEmail(email)) {
      throw const AuthFailure('Öğrenci e-postanı yaz: @ogr.atauni.edu.tr');
    }
    return email;
  }

  static String _staffEmail(String input) {
    final email = input.trim().toLowerCase();
    if (!isStaffEmail(email)) {
      throw const AuthFailure('Kurum e-postanı yaz: @atauni.edu.tr');
    }
    return email;
  }

  Future<T> _run<T>(Future<T> Function() request) async {
    try {
      return await request().timeout(_timeout);
    } on AuthRetryableFetchException {
      throw const AuthFailure('Bağlantı yok. İnternetini kontrol et.');
    } on TimeoutException {
      throw const AuthFailure('Sunucu cevap vermedi. Tekrar dene.');
    } on PostgrestException catch (e) {
      if (e.code == '22023' || e.code == '42501') {
        throw AuthFailure(e.message);
      }
      throw const AuthFailure('İşlem tamamlanamadı. Tekrar dene.');
    } on AuthException catch (e) {
      throw AuthFailure(switch (e.code) {
        'over_request_rate_limit' =>
          'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.',
        _ => 'İşlem tamamlanamadı. Tekrar dene.',
      });
    }
  }
}
