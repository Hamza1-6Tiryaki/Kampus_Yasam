import 'dart:async';

import '../contracts/contracts.dart';

/// Oturum açmış kullanıcı profili.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    this.isDemo = false,
  });

  final String uid;
  final String email;
  final String displayName;
  final UserRole role;
  final bool isDemo;

  bool get isStaff => role == UserRole.staff;

  UserProfile copyWith({
    String? uid,
    String? email,
    String? displayName,
    UserRole? role,
    bool? isDemo,
  }) => UserProfile(
    uid: uid ?? this.uid,
    email: email ?? this.email,
    displayName: displayName ?? this.displayName,
    role: role ?? this.role,
    isDemo: isDemo ?? this.isDemo,
  );

  Map<String, dynamic> toJson() => {
    'uid': uid,
    'email': email,
    'displayName': displayName,
    'role': role.name,
    'isDemo': isDemo,
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    uid: json['uid'] as String,
    email: json['email'] as String,
    displayName: json['displayName'] as String,
    role: json['role'] == UserRole.staff.name
        ? UserRole.staff
        : UserRole.student,
    isDemo: json['isDemo'] as bool? ?? false,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserProfile &&
          runtimeType == other.runtimeType &&
          uid == other.uid &&
          email == other.email &&
          displayName == other.displayName &&
          role == other.role &&
          isDemo == other.isDemo;

  @override
  int get hashCode => Object.hash(uid, email, displayName, role, isDemo);

  @override
  String toString() =>
      'UserProfile(uid: $uid, email: $email, displayName: $displayName, role: ${role.name})';
}

/// [SessionService] uygulaması.
///
/// - `@ogr.atauni.edu.tr` ve `@atauni.edu.tr` e-posta doğrulaması yapar.
/// - Tek-Tık Demo Giriş ([signInDemo]) ve canlı görevli modu geçişi
///   ([toggleStaffMode] / [setRole]) sunar.
/// - [watchRole] ve [watchProfile] her yeni aboneye önce mevcut değeri,
///   ardından her değişikliği yayınlar.
class SessionServiceImpl implements SessionService {
  SessionServiceImpl({
    UserProfile? initialProfile,
    String userId = 'demo_ogrenci_1',
    UserRole role = UserRole.student,
    String? email,
    String? displayName,
    bool isDemo = true,
  }) : _profile =
           initialProfile ??
           UserProfile(
             uid: userId,
             email: email ?? _defaultEmailFor(userId, role),
             displayName:
                 displayName ??
                 (role == UserRole.staff
                     ? 'Kampüs Görevlisi'
                     : 'Atatürk Üni. Öğrencisi'),
             role: role,
             isDemo: isDemo,
           );

  static final RegExp _atauniEmailRegex = RegExp(
    r'^[a-z0-9._%+-]+@(ogr\.)?atauni\.edu\.tr$',
  );

  final StreamController<UserProfile> _profileChanges =
      StreamController<UserProfile>.broadcast(sync: true);

  UserProfile _profile;
  bool _signedIn = true;
  int _demoCounter = 1;

  /// Atatürk Üniversitesi öğrenci (`@ogr.atauni.edu.tr`) veya personel
  /// (`@atauni.edu.tr`) e-posta adresini doğrular.
  static bool isValidAtauniEmail(String email) {
    final normalized = email.trim().toLowerCase();
    return _atauniEmailRegex.hasMatch(normalized);
  }

  static String _defaultEmailFor(String uid, UserRole role) {
    final sanitized = uid.trim().toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9._-]'),
      '_',
    );
    final localPart = sanitized.isEmpty ? 'demo' : sanitized;
    return role == UserRole.staff
        ? '$localPart@atauni.edu.tr'
        : '$localPart@ogr.atauni.edu.tr';
  }

  @override
  String get userId => _profile.uid;

  UserRole get currentRole => _profile.role;

  UserProfile get currentProfile => _profile;

  bool get isSignedIn => _signedIn;

  bool get isDemoSession => _profile.isDemo;

  @override
  Stream<UserRole> watchRole() => Stream.multi((out) {
    out.add(_profile.role);
    if (_profileChanges.isClosed) {
      out.close();
      return;
    }
    final sub = _profileChanges.stream.listen(
      (profile) => out.add(profile.role),
      onDone: out.close,
    );
    out.onCancel = sub.cancel;
  });

  /// Mevcut [UserProfile] değerini ve sonraki değişiklikleri yayınlar.
  Stream<UserProfile> watchProfile() => Stream.multi((out) {
    out.add(_profile);
    if (_profileChanges.isClosed) {
      out.close();
      return;
    }
    final sub = _profileChanges.stream.listen(out.add, onDone: out.close);
    out.onCancel = sub.cancel;
  });

  /// Kurumsal e-posta ile oturum açar. Geçersiz alan adı için
  /// [NotAllowedException] fırlatır.
  UserProfile signInWithEmail(
    String email, {
    String? displayName,
    UserRole? role,
    String? customUserId,
  }) {
    final normalized = email.trim().toLowerCase();
    if (!isValidAtauniEmail(normalized)) {
      throw const NotAllowedException(
        'Yalnızca @ogr.atauni.edu.tr veya @atauni.edu.tr e-posta adresleri kabul edilir.',
      );
    }

    final inferredRole =
        role ??
        (normalized.endsWith('@ogr.atauni.edu.tr')
            ? UserRole.student
            : UserRole.staff);
    final localPart = normalized.split('@').first;
    final uid = (customUserId != null && customUserId.trim().isNotEmpty)
        ? customUserId.trim()
        : 'atauni_$localPart';
    final resolvedName = (displayName != null && displayName.trim().isNotEmpty)
        ? displayName.trim()
        : localPart;

    _signedIn = true;
    _updateProfile(
      UserProfile(
        uid: uid,
        email: normalized,
        displayName: resolvedName,
        role: inferredRole,
        isDemo: false,
      ),
    );
    return _profile;
  }

  /// Hackathon sunumu ve hızlı testler için Tek-Tık Demo Giriş.
  UserProfile signInDemo({
    UserRole role = UserRole.student,
    String? customUserId,
    String? displayName,
  }) {
    final uid = (customUserId != null && customUserId.trim().isNotEmpty)
        ? customUserId.trim()
        : (role == UserRole.staff
              ? 'demo_gorevli_${_demoCounter++}'
              : 'demo_ogrenci_${_demoCounter++}');
    final resolvedName =
        displayName ??
        (role == UserRole.staff ? 'Demo Kampüs Görevlisi' : 'Demo Öğrenci');

    _signedIn = true;
    _updateProfile(
      UserProfile(
        uid: uid,
        email: _defaultEmailFor(uid, role),
        displayName: resolvedName,
        role: role,
        isDemo: true,
      ),
    );
    return _profile;
  }

  /// Öğrenci ve görevli rolleri arasında canlı geçiş yapar.
  UserRole toggleStaffMode() {
    final nextRole = _profile.role == UserRole.staff
        ? UserRole.student
        : UserRole.staff;
    setRole(nextRole);
    return nextRole;
  }

  /// Aktif kullanıcının rolünü canlı olarak günceller ve dinleyicilere bildirir.
  void setRole(UserRole role) {
    if (_profile.role == role) return;
    _updateProfile(_profile.copyWith(role: role));
  }

  /// Oturumu kapatır ve varsayılan misafir öğrenci profiline döner.
  void signOut() {
    _signedIn = false;
    _updateProfile(_profile.copyWith(role: UserRole.student));
  }

  void _updateProfile(UserProfile next) {
    _profile = next;
    if (!_profileChanges.isClosed) {
      _profileChanges.add(_profile);
    }
  }

  void dispose() {
    if (!_profileChanges.isClosed) {
      _profileChanges.close();
    }
  }
}
