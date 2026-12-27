import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'session_service_impl.dart';

/// Telefondaki oturum. Profil e-postası olmayan kullanıcı misafirdir: haritaya
/// bakar, ihbar ve yorum gönderemez.
class Account {
  const Account({this.email});

  final String? email;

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

  /// Onay kodu göndermeden üniversite e-postasını profil tablosuna kaydeder.
  /// Oturum yoksa anonim oturum açar; misafirse mevcut kimliği korur.
  Future<void> saveProfileEmail(String email);

  Future<void> continueAsGuest();

  Future<void> signOut();
}

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this._auth, {SupabaseClient? client}) : _client = client;

  static const _timeout = Duration(seconds: 12);

  final GoTrueClient _auth;
  final SupabaseClient? _client;
  final _profileEmails = <String, String?>{};
  final _loadingUsers = <String>{};
  final _profileChanges = StreamController<void>.broadcast();

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  Account? get _account {
    final user = _auth.currentUser;
    if (user == null) return null;
    final profileEmail = _profileEmails[user.id];
    final authEmail = user.email;
    final resolved = (profileEmail != null && profileEmail.isNotEmpty)
        ? profileEmail
        : (authEmail != null && authEmail.isNotEmpty ? authEmail : null);
    return Account(email: resolved);
  }

  Future<void> _ensureProfileLoaded(String userId) async {
    if (_profileEmails.containsKey(userId) || _loadingUsers.contains(userId)) {
      return;
    }
    _loadingUsers.add(userId);
    try {
      final row = await _supabase
          .from('profiles')
          .select('email')
          .eq('user_id', userId)
          .maybeSingle()
          .timeout(_timeout);
      // Beklerken kullanıcı e-postasını kaydetmiş olabilir; onu ezme.
      if (_profileEmails.containsKey(userId)) return;
      final email = row?['email'] as String?;
      _profileEmails[userId] = (email != null && email.isNotEmpty)
          ? email
          : null;
      if (!_profileChanges.isClosed) _profileChanges.add(null);
    } catch (_) {
      // Ağ hatasında mevcut oturum bozulmaz; bir sonraki denemede tekrar okunur.
    } finally {
      _loadingUsers.remove(userId);
    }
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
  Future<void> saveProfileEmail(String email) {
    final address = _universityEmail(email);
    return _run(() async {
      // Onay e-postası/kodu gönderilmez: oturum yoksa anonim oturum açılır,
      // misafirin mevcut kimliği korunur ve e-posta public.profiles tablosuna yazılır.
      if (_auth.currentUser == null) {
        await _auth.signInAnonymously();
      }
      final result = await _supabase.rpc<Object?>(
        'set_profile_email',
        params: {'p_email': address},
      );
      final saved = result is String && result.isNotEmpty ? result : address;
      final uid = _auth.currentUser?.id;
      if (uid != null) {
        _profileEmails[uid] = saved;
        if (!_profileChanges.isClosed) _profileChanges.add(null);
      }
    });
  }

  @override
  Future<void> continueAsGuest() => _run(_auth.signInAnonymously);

  @override
  Future<void> signOut() => _run(() async {
    final uid = _auth.currentUser?.id;
    await _auth.signOut();
    if (uid != null) _profileEmails.remove(uid);
    if (!_profileChanges.isClosed) _profileChanges.add(null);
  });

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
    } on PostgrestException catch (e) {
      if (e.code == '22023' || e.code == '42501') {
        throw AuthFailure(e.message);
      }
      throw const AuthFailure('Profil e-postası kaydedilemedi. Tekrar dene.');
    } on AuthException catch (e) {
      throw AuthFailure(switch (e.code) {
        'over_request_rate_limit' =>
          'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.',
        _ => 'İşlem tamamlanamadı. Tekrar dene.',
      });
    }
  }
}
