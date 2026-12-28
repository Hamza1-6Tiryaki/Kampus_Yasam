import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'session_service_impl.dart';

/// Telefondaki oturum. Profil e-postası olmayan kullanıcı misafirdir: haritaya
/// bakar, ihbar ve yorum gönderemez.
class Account {
  const Account({this.email, this.isStaff = false});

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
  final _profileChanges = StreamController<void>.broadcast();

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  Account? get _account {
    final user = _auth.currentUser;
    if (user == null) return null;
    final known = _accounts[user.id] ?? const Account();
    final authEmail = user.email;
    return Account(
      email:
          known.email ??
          (authEmail != null && authEmail.isNotEmpty ? authEmail : null),
      isStaff: known.isStaff,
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

  void _setAccount(String userId, Account account) {
    _accounts[userId] = account;
    if (!_profileChanges.isClosed) _profileChanges.add(null);
  }

  @override
  Stream<Account?> watchAccount() => Stream.multi((out) {
    void emit() {
      final user = _auth.currentUser;
      out.add(_account);
      if (user != null) unawaited(_ensureProfileLoaded(user.id));
    }

    emit();
    final authSub = _auth.onAuthStateChange.listen(
      (_) => emit(),
      onError: (_) {}, // Ağ hatası oturumu kapatmaz.
    );
    final profileSub = _profileChanges.stream.listen((_) => out.add(_account));
    out.onCancel = () {
      authSub.cancel();
      profileSub.cancel();
    };
  });

  @override
  Future<void> registerStudent(String email, String password) {
    final address = _studentEmail(email);
    if (password.length < minPasswordLength) {
      throw const AuthFailure('Şifre en az 6 karakter olmalı.');
    }
    return _run(() async {
      final hadSession = _auth.currentUser != null;
      if (!hadSession) await _auth.signInAnonymously();
      final Object? result;
      try {
        result = await _supabase.rpc<Object?>(
          'student_register',
          params: {'p_email': address, 'p_password': password},
        );
      } on PostgrestException catch (e) {
        if (!hadSession) await _auth.signOut();
        if (e.code != 'PGRST202') rethrow;
        throw const AuthFailure('Kayıt işlemi sunucuda henüz açılmadı.');
      }
      if (result == 'ok') {
        await _remember(_auth.currentUser!.id, Account(email: address));
        return;
      }
      if (!hadSession) await _auth.signOut();
      throw const AuthFailure('Bu e-posta zaten kayıtlı. Giriş yap.');
    });
  }

  @override
  Future<void> signInAsStudent(String email, String password) {
    final address = _studentEmail(email);
    if (password.isEmpty) {
      throw const AuthFailure('Şifreni yaz.');
    }
    return _run(() async {
      final hadSession = _auth.currentUser != null;
      if (!hadSession) await _auth.signInAnonymously();
      final Object? result;
      try {
        result = await _supabase.rpc<Object?>(
          'student_sign_in',
          params: {'p_email': address, 'p_password': password},
        );
      } on PostgrestException catch (e) {
        if (!hadSession) await _auth.signOut();
        if (e.code != 'PGRST202') rethrow;
        throw const AuthFailure('Öğrenci girişi sunucuda henüz açılmadı.');
      }
      if (result == 'ok') {
        await _remember(_auth.currentUser!.id, Account(email: address));
        return;
      }
      if (!hadSession) await _auth.signOut();
      throw AuthFailure(
        result == 'wait'
            ? 'Çok fazla yanlış şifre denendi. 15 dakika sonra tekrar dene.'
            : 'E-posta veya şifre yanlış.',
      );
    });
  }

  Future<void> _remember(String userId, Account account) async {
    _checkedUsers.add(userId);
    _setAccount(userId, account);
    await store?.write(userId, account);
  }

  @override
  Future<void> registerStaff(String email, String password) {
    final address = _staffEmail(email);
    if (password.length < minPasswordLength) {
      throw const AuthFailure('Şifre en az 6 karakter olmalı.');
    }
    return _run(() async {
      final hadSession = _auth.currentUser != null;
      if (!hadSession) await _auth.signInAnonymously();
      final Object? result;
      try {
        result = await _supabase.rpc<Object?>(
          'staff_register',
          params: {'p_email': address, 'p_password': password},
        );
      } on PostgrestException catch (e) {
        if (!hadSession) await _auth.signOut();
        if (e.code != 'PGRST202') rethrow;
        throw const AuthFailure('Görevli kaydı sunucuda henüz açılmadı.');
      }
      if (result == 'ok') {
        await _remember(
          _auth.currentUser!.id,
          Account(email: address, isStaff: true),
        );
        return;
      }
      if (!hadSession) await _auth.signOut();
      throw AuthFailure(
        result == 'pending'
            ? 'Kaydın alındı. Yönetici onaylayınca giriş yapabilirsin.'
            : 'Bu kurum e-postası zaten kayıtlı. Giriş yap.',
      );
    });
  }

  @override
  Future<void> signInAsStaff(String email, String password) {
    final address = _staffEmail(email);
    if (password.trim().isEmpty) {
      throw const AuthFailure('Şifreni yaz.');
    }
    return _run(() async {
      // Yanlış şifrede yeni açılan boş oturum kalmasın.
      final hadSession = _auth.currentUser != null;
      if (!hadSession) await _auth.signInAnonymously();
      final Object? result;
      try {
        result = await _supabase.rpc<Object?>(
          'staff_sign_in',
          params: {'p_email': address, 'p_code': password},
        );
      } on PostgrestException catch (e) {
        if (!hadSession) await _auth.signOut();
        if (e.code != 'PGRST202') rethrow;
        throw const AuthFailure('Görevli girişi sunucuda henüz açılmadı.');
      }
      if (result == 'ok') {
        await _remember(
          _auth.currentUser!.id,
          Account(email: address, isStaff: true),
        );
        return;
      }
      if (!hadSession) await _auth.signOut();
      throw AuthFailure(
        result == 'pending'
            ? 'Kaydın yönetici onayı bekliyor.'
            : result == 'wait'
            ? 'Çok fazla yanlış şifre denendi. 15 dakika sonra tekrar dene.'
            : 'E-posta veya şifre yanlış.',
      );
    });
  }

  /// Görevliler öğrenci adresiyle (@ogr.) giremez.
  static bool isStaffEmail(String email) =>
      SessionServiceImpl.isValidAtauniEmail(email) &&
      !email.trim().toLowerCase().endsWith('@ogr.atauni.edu.tr');

  /// Öğrenciler yalnızca @ogr.atauni.edu.tr adresiyle kayıt olup girebilir.
  static bool isStudentEmail(String email) =>
      SessionServiceImpl.isValidAtauniEmail(email) &&
      email.trim().toLowerCase().endsWith('@ogr.atauni.edu.tr');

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
    if (!_profileChanges.isClosed) _profileChanges.add(null);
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
    } on AuthFailure {
      rethrow;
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
