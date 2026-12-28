import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:kampus_yasam/ui/widgets/ui_labels.dart';

import '../support/sample_campus.dart';

class _FakeAuth implements AuthService {
  _FakeAuth({this.account, Map<String, String>? initialStudents}) {
    if (initialStudents != null) _students.addAll(initialStudents);
  }

  Account? account;
  final _students = <String, String>{};
  final calls = <String>[];
  AuthFailure? failure;
  final _changes = StreamController<void>.broadcast();

  void _set(String call, Account? next) {
    calls.add(call);
    if (failure case final f?) throw f;
    account = next;
    _changes.add(null);
  }

  @override
  Stream<Account?> watchAccount() => Stream.multi((out) {
    out.add(account);
    final sub = _changes.stream.listen((_) => out.add(account));
    out.onCancel = () {
      sub.cancel();
    };
  });

  @override
  Future<void> registerStudent(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    if (failure case final f?) throw f;
    if (_students.containsKey(normalized)) {
      throw const AuthFailure('Bu e-posta zaten kayıtlı. Giriş yap.');
    }
    _students[normalized] = password;
    _set('kayit $normalized', Account(email: normalized));
  }

  @override
  Future<void> signInAsStudent(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    if (failure case final f?) throw f;
    if (_students[normalized] != password) {
      throw const AuthFailure('E-posta veya şifre yanlış.');
    }
    _set('giris $normalized', Account(email: normalized));
  }

  @override
  Future<void> signInAsStaff(String email, String password) async {
    if (password != 'DOGR-UKOD') throw const AuthFailure('Şifre yanlış.');
    _set('gorevli $email', Account(email: email, isStaff: true));
  }

  @override
  Future<void> continueAsGuest() async => _set('misafir', const Account());

  @override
  Future<void> signOut() async => _set('cikis', null);
}

/// Hesap değişikliğini ve çıkışı geç bildiren yavaş bağlantı.
class _SlowAuth extends _FakeAuth {
  _SlowAuth({super.account, super.initialStudents});

  static const _delay = Duration(milliseconds: 300);

  @override
  Stream<Account?> watchAccount() => super.watchAccount().asyncMap((a) async {
    if (a?.isMember ?? false) await Future<void>.delayed(_delay);
    return a;
  });

  @override
  Future<void> signOut() async {
    await Future<void>.delayed(_delay);
    await super.signOut();
  }
}

const _mail = 'ayse@ogr.atauni.edu.tr';
const _pass = 'Sifre123';
const _staffMail = 'mehmet@atauni.edu.tr';

Future<void> _open(WidgetTester tester, _FakeAuth auth) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        authServiceProvider.overrideWithValue(auth),
      ],
      child: const KampusYasamApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

final _button = find.byType(FilledButton);
final _reportButton = find.text('İhbar et');
final _emailField = find.byKey(const Key('eposta'));
final _passwordField = find.byKey(const Key('sifre'));
final _confirmField = find.byKey(const Key('sifre-tekrar'));

void main() {
  setUp(rootBundle.clear);

  testWidgets(
    'öğrenci şifreyle kayıt olur, çıkış yapar ve yeniden giriş yapar',
    (tester) async {
      final auth = _FakeAuth();
      await _open(tester, auth);
      expect(_reportButton, findsNothing);

      // Kayıt ol ekranı yalnızca @ogr.atauni.edu.tr kabul eder.
      await _tap(tester, find.text('Kayıt ol'));
      await tester.enterText(_emailField, 'ayse@gmail.com');
      await tester.enterText(_passwordField, '123');
      await tester.enterText(_confirmField, '456');
      await _tap(tester, _button);
      expect(find.text('@ogr.atauni.edu.tr adresini yaz'), findsOneWidget);
      expect(find.text('Şifre en az 6 karakter olmalı'), findsOneWidget);
      expect(find.text('Şifreler eşleşmiyor'), findsOneWidget);
      expect(auth.calls, isEmpty);

      // Kurum e-postası (@ogr. olmayan) öğrenci kaydında kabul edilmez.
      await tester.enterText(_emailField, _staffMail);
      await tester.enterText(_passwordField, _pass);
      await tester.enterText(_confirmField, _pass);
      await _tap(tester, _button);
      expect(find.text('@ogr.atauni.edu.tr adresini yaz'), findsOneWidget);
      expect(auth.calls, isEmpty);

      // Geçerli öğrenci kaydı.
      await tester.enterText(_emailField, _mail);
      await _tap(tester, _button);
      expect(auth.calls, ['kayit $_mail']);
      expect(_reportButton, findsOneWidget);

      // Hesabım'dan çıkış yap.
      await _tap(tester, find.byTooltip('Hesabım'));
      expect(find.text('Profil e-postası'), findsOneWidget);
      expect(find.text(_mail), findsOneWidget);
      await _tap(tester, find.text('Çıkış yap'));
      expect(find.text('Misafir olarak haritaya bak'), findsOneWidget);
      expect(_reportButton, findsNothing);

      // Öğrenci girişi ekranında yanlış şifre reddedilir, doğru şifre girer.
      await _tap(tester, find.text('Öğrenci girişi'));
      expect(find.text('Giriş yap'), findsOneWidget);
      expect(find.text('E-postayı kaydet'), findsNothing);
      await tester.enterText(_emailField, _mail);
      await tester.enterText(_passwordField, 'yanlis');
      await _tap(tester, _button);
      expect(find.text('E-posta veya şifre yanlış.'), findsOneWidget);

      await tester.enterText(_passwordField, _pass);
      await _tap(tester, _button);
      expect(auth.calls, ['kayit $_mail', 'cikis', 'giris $_mail']);
      expect(_reportButton, findsOneWidget);
    },
  );

  testWidgets('hata gösterilir, yazılan e-posta silinmez', (tester) async {
    final auth = _FakeAuth()
      ..failure = const AuthFailure('Bağlantı yok. İnternetini kontrol et.');
    await _open(tester, auth);
    await _tap(tester, find.text('Öğrenci girişi'));
    await tester.enterText(_emailField, _mail);
    await tester.enterText(_passwordField, _pass);
    await _tap(tester, _button);
    expect(find.text('Bağlantı yok. İnternetini kontrol et.'), findsOneWidget);
    expect(find.text(_mail), findsOneWidget);
  });

  testWidgets(
    'misafir çıkış yapıp giriş ekranına dönebilir veya ihbar için giriş yapar',
    (tester) async {
      final auth = _FakeAuth(initialStudents: {_mail: _pass});
      await _open(tester, auth);
      await _tap(tester, find.text('Misafir olarak haritaya bak'));
      expect(_reportButton, findsOneWidget);

      // Misafir Hesabım üzerinden çıkış yapıp başlangıç ekranına dönebilir.
      await _tap(tester, find.byTooltip('Hesabım'));
      expect(find.text('Giriş yap'), findsOneWidget);
      expect(find.text('Kayıt ol'), findsOneWidget);
      expect(find.text('Çıkış yap'), findsOneWidget);
      await _tap(tester, find.text('Çıkış yap'));
      expect(find.text('Misafir olarak haritaya bak'), findsOneWidget);

      // Yeniden misafir olup ihbar denemesinde giriş yapar.
      await _tap(tester, find.text('Misafir olarak haritaya bak'));
      await _tap(tester, _reportButton);
      expect(find.text('Giriş gerekli'), findsOneWidget);
      await _tap(tester, find.text('Vazgeç'));
      expect(find.text('Yeni ihbar'), findsNothing);

      await _tap(tester, _reportButton);
      await _tap(tester, find.text('Giriş yap'));
      expect(find.text('Misafir olarak haritaya bak'), findsNothing);
      await tester.enterText(_emailField, _mail);
      await tester.enterText(_passwordField, _pass);
      await _tap(tester, _button);
      expect(find.text('Yeni ihbar'), findsOneWidget);
    },
  );

  testWidgets('hesap bilgisi geç gelse de ihbar yarıda kalmaz', (tester) async {
    await _open(
      tester,
      _SlowAuth(account: const Account(), initialStudents: {_mail: _pass}),
    );
    await _tap(tester, _reportButton);
    await _tap(tester, find.text('Giriş yap'));
    await tester.enterText(_emailField, _mail);
    await tester.enterText(_passwordField, _pass);
    await _tap(tester, _button);
    expect(find.text('Yeni ihbar'), findsOneWidget);
  });

  testWidgets('çıkışa iki kez basmak tek çıkış yapar', (tester) async {
    final auth = _SlowAuth(account: const Account(email: _mail));
    await _open(tester, auth);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Hesabım'));
    final at = tester.getCenter(find.text('Çıkış yap'));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(at);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(auth.calls, ['cikis']);
    expect(find.text('Misafir olarak haritaya bak'), findsOneWidget);
  });

  testWidgets('görevli kendi girişinden kurum e-postası ve şifresiyle girer', (
    tester,
  ) async {
    final auth = _FakeAuth(initialStudents: {_mail: _pass});
    await _open(tester, auth);
    await _tap(tester, find.text('Görevli girişi'));

    await tester.enterText(_emailField, _mail);
    await _tap(tester, _button);
    expect(find.text('@atauni.edu.tr adresini yaz'), findsOneWidget);
    expect(find.text('Şifreni yaz'), findsOneWidget);

    await tester.enterText(_emailField, _staffMail);
    await tester.enterText(_passwordField, 'yanlis');
    await _tap(tester, _button);
    expect(find.text('Şifre yanlış.'), findsOneWidget);
    expect(auth.calls, isEmpty);

    await tester.enterText(_passwordField, 'DOGR-UKOD');
    await _tap(tester, _button);
    expect(auth.calls, ['gorevli $_staffMail']);
    final container = ProviderScope.containerOf(
      tester.element(find.byTooltip('Hesabım')),
    );
    expect(await container.read(userRoleProvider.future), UserRole.staff);
    expect(_reportButton, findsNothing, reason: 'görevli ihbar açmaz');
    await _tap(tester, find.byTooltip('Hesabım'));
    expect(find.textContaining('Görevli hesabı'), findsOneWidget);
    await _tap(tester, find.text('Çıkış yap'));

    // Aynı telefonda öğrenci girince görevli yetkisi kalmaz.
    await _tap(tester, find.text('Öğrenci girişi'));
    await tester.enterText(_emailField, _mail);
    await tester.enterText(_passwordField, _pass);
    await _tap(tester, _button);
    final next = ProviderScope.containerOf(tester.element(_reportButton));
    expect(await next.read(userRoleProvider.future), UserRole.student);
  });

  testWidgets('sunucu varken demo panelinden görevli olunamaz', (tester) async {
    await _open(tester, _FakeAuth(account: const Account(email: _mail)));
    await _tap(tester, find.byTooltip('Sunum paneli'));
    expect(find.text('Konumum'), findsOneWidget);
    expect(find.text('Görevli'), findsNothing);
  });

  testWidgets('oturumu açık olan doğrudan haritaya girer', (tester) async {
    await _open(tester, _FakeAuth(account: const Account(email: _mail)));
    expect(_reportButton, findsOneWidget);
  });

  test('öğrenci ve görevli e-posta kuralları birbirini dışlar', () {
    expect(SupabaseAuthService.isStudentEmail(_mail), isTrue);
    expect(SupabaseAuthService.isStudentEmail(_staffMail), isFalse);
    expect(SupabaseAuthService.isStudentEmail('ayse@gmail.com'), isFalse);

    expect(SupabaseAuthService.isStaffEmail(_staffMail), isTrue);
    expect(SupabaseAuthService.isStaffEmail(_mail), isFalse);
    expect(SupabaseAuthService.isStaffEmail('ayse@gmail.com'), isFalse);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 2.0),
    (Size(640, 320), 1.0),
  ]) {
    testWidgets(
      'giriş/kayıt ekranı ve üst çubuk ${size.width} px, x$scale taşmaz',
      (tester) async {
        final handle = tester.ensureSemantics();
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await _open(tester, _FakeAuth());
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        for (final entry in ['Öğrenci girişi', 'Kayıt ol', 'Görevli girişi']) {
          await _tap(tester, find.text(entry));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await _tap(tester, _button);
          expect(tester.takeException(), isNull);
          await _tap(tester, find.byType(BackButton));
        }
        await _tap(tester, find.text('Misafir olarak haritaya bak'));
        await _tap(tester, find.byTooltip('Hesabım'));
        expect(tester.takeException(), isNull);
        handle.dispose();
      },
    );
  }
}
