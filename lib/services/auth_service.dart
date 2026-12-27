import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'session_service_impl.dart';

/// Telefondaki oturum. E-postası olmayan kullanıcı misafirdir: haritaya bakar,
/// ihbar ve yorum gönderemez.
class Account {
  const Account({this.email});

  final String? email;

  bool get isMember => email != null;
}

/// Kullanıcıya olduğu gibi gösterilebilecek giriş hatası.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class AuthService {
  /// Önce güncel durumu verir; oturum yoksa null.
  Stream<Account?> watchAccount();

  Future<void> signIn({required String email, required String password});

  /// Kayıt için e-postadaki bağlantıya dokunmak gerekiyorsa true.
  Future<bool> register({required String email, required String password});

  Future<void> continueAsGuest();

  Future<void> signOut();
}

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this._auth);

  static const _timeout = Duration(seconds: 12);

  final GoTrueClient _auth;

  Account? get _account {
    final user = _auth.currentUser;
    if (user == null) return null;
    final email = user.email;
    return Account(email: email == null || email.isEmpty ? null : email);
  }

  @override
  Stream<Account?> watchAccount() => Stream.multi((out) {
    out.add(_account);
    final sub = _auth.onAuthStateChange.listen(
      (_) => out.add(_account),
      onError: (_) {}, // Ağ hatası oturumu kapatmaz.
    );
    out.onCancel = () {
      sub.cancel();
    };
  });

  @override
  Future<void> signIn({required String email, required String password}) =>
      _run(
        () => _auth.signInWithPassword(
          email: _universityEmail(email),
          password: password,
        ),
      );

  @override
  Future<bool> register({required String email, required String password}) {
    final address = _universityEmail(email);
    return _run(() async {
      if (_auth.currentUser?.isAnonymous ?? false) {
        // Misafirin kimliği korunur; önceki ihbarları ve yetkisi kaybolmaz.
        await _auth.updateUser(
          UserAttributes(email: address, password: password),
        );
        await _auth.refreshSession();
        return _account?.isMember != true;
      }
      final response = await _auth.signUp(email: address, password: password);
      return response.session == null;
    });
  }

  @override
  Future<void> continueAsGuest() => _run(_auth.signInAnonymously);

  @override
  Future<void> signOut() => _run(_auth.signOut);

  static String _universityEmail(String input) {
    final email = input.trim().toLowerCase();
    if (!SessionServiceImpl.isValidAtauniEmail(email)) {
      throw const AuthFailure(
        'Üniversite e-postanı yaz: @ogr.atauni.edu.tr ya da @atauni.edu.tr',
      );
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
    } on AuthException catch (e) {
      throw AuthFailure(switch (e.code) {
        'invalid_credentials' => 'E-posta ya da şifre yanlış.',
        'email_not_confirmed' =>
          'Önce e-postana gelen onay bağlantısına dokun.',
        'user_already_exists' ||
        'email_exists' => 'Bu e-posta zaten kayıtlı. Giriş yapmayı dene.',
        'weak_password' => 'Daha güçlü bir şifre seç.',
        'same_password' => 'Bu şifre zaten kullanılıyor.',
        'over_email_send_rate_limit' || 'over_request_rate_limit' =>
          'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.',
        _ => 'İşlem tamamlanamadı. Tekrar dene.',
      });
    }
  }
}
