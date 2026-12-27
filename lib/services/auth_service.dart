import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

/// Son bilinen profil e-postasını telefonda saklar.
class ProfileEmailStore {
  const ProfileEmailStore(this._directory);

  final Future<Directory> Function() _directory;

  Future<File> _file() async =>
      File('${(await _directory()).path}/profil_epostasi.json');

  Future<String?> read(String userId) async {
    try {
      final json = jsonDecode(await (await _file()).readAsString()) as Map;
      return json['userId'] == userId ? json['email'] as String? : null;
    } catch (_) {
      return null; // Dosya yok ya da bozuk; sunucudan okunur.
    }
  }

  /// [email] null ise kayıt silinir.
  Future<void> write(String userId, String? email) async {
    try {
      final file = await _file();
      if (email != null) {
        await file.writeAsString(
          jsonEncode({'userId': userId, 'email': email}),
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
    this.emailStore,
    this.retryDelay = const Duration(seconds: 20),
  }) : _client = client;

  static const _timeout = Duration(seconds: 12);

  final GoTrueClient _auth;
  final SupabaseClient? _client;
  final ProfileEmailStore? emailStore;
  final Duration retryDelay;
  final _profileEmails = <String, String?>{};

  /// E-postası sunucuyla karşılaştırılan kullanıcılar.
  final _checkedUsers = <String>{};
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
    if (_checkedUsers.contains(userId) || !_loadingUsers.add(userId)) return;
    try {
      // İnternetsiz açılışta üye misafir sanılmasın.
      final saved = await emailStore?.read(userId);
      if (saved != null && !_profileEmails.containsKey(userId)) {
        _setProfileEmail(userId, saved);
      }
      final row = await _supabase
          .from('profiles')
          .select('email')
          .eq('user_id', userId)
          .maybeSingle()
          .timeout(_timeout);
      // Beklerken kullanıcı e-postasını kaydetmiş olabilir; onu ezme.
      if (!_checkedUsers.add(userId)) return;
      final email = row?['email'] as String?;
      _setProfileEmail(
        userId,
        email != null && email.isNotEmpty ? email : null,
      );
      await emailStore?.write(userId, _profileEmails[userId]);
    } catch (_) {
      // Ağ hatasında mevcut oturum bozulmaz.
      Timer(retryDelay, () {
        if (_auth.currentUser?.id == userId) _ensureProfileLoaded(userId);
      });
    } finally {
      _loadingUsers.remove(userId);
    }
  }

  void _setProfileEmail(String userId, String? email) {
    _profileEmails[userId] = email;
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
        _checkedUsers.add(uid);
        _setProfileEmail(uid, saved);
        await emailStore?.write(uid, saved);
      }
    });
  }

  @override
  Future<void> continueAsGuest() => _run(_auth.signInAnonymously);

  @override
  Future<void> signOut() => _run(() async {
    final uid = _auth.currentUser?.id;
    await _auth.signOut();
    if (uid != null) {
      _profileEmails.remove(uid);
      _checkedUsers.remove(uid);
      await emailStore?.write(uid, null);
    }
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
