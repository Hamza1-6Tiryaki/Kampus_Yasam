import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:kampus_yasam/services/services.dart';

import '../support/sample_campus.dart';

class _FakeAuth implements AuthService {
  _FakeAuth({this.account, this.confirmEmail = false});

  Account? account;
  final bool confirmEmail;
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
  Future<void> signIn({
    required String email,
    required String password,
  }) async => _set('giris $email', Account(email: email));

  @override
  Future<bool> register({
    required String email,
    required String password,
  }) async {
    _set('kayit $email', confirmEmail ? account : Account(email: email));
    return confirmEmail;
  }

  @override
  Future<void> continueAsGuest() async => _set('misafir', const Account());

  @override
  Future<void> signOut() async => _set('cikis', null);
}

const _mail = 'ayse@ogr.atauni.edu.tr';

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

Future<void> _fill(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.byKey(const Key('eposta')), email);
  await tester.enterText(find.byKey(const Key('sifre')), password);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

final _button = find.byType(FilledButton);
final _reportButton = find.text('İhbar et');

void main() {
  setUp(rootBundle.clear);

  testWidgets('kayıt olan haritaya geçer, çıkınca girişe döner', (
    tester,
  ) async {
    final auth = _FakeAuth();
    await _open(tester, auth);
    expect(_reportButton, findsNothing);
    await _tap(tester, find.text('Hesabın yok mu? Kayıt ol'));

    await _fill(tester, 'ayse@gmail.com', '123');
    await _tap(tester, _button);
    expect(find.textContaining('adresini yaz'), findsOneWidget);
    expect(find.text('En az 8 karakter olmalı'), findsOneWidget);
    expect(auth.calls, isEmpty);

    await _fill(tester, _mail, 'uzun-sifre-1');
    await _tap(tester, _button);
    expect(auth.calls, ['kayit $_mail']);
    expect(_reportButton, findsOneWidget);

    await _tap(tester, find.byTooltip('Hesabım'));
    expect(find.text(_mail), findsOneWidget);
    await _tap(tester, find.text('Çıkış yap'));
    expect(find.text('Misafir olarak haritaya bak'), findsOneWidget);
    expect(_reportButton, findsNothing);
  });

  testWidgets('e-posta onayı gerekiyorsa ne yapılacağı söylenir', (
    tester,
  ) async {
    await _open(tester, _FakeAuth(confirmEmail: true));
    await _tap(tester, find.text('Hesabın yok mu? Kayıt ol'));
    await _fill(tester, _mail, 'uzun-sifre-1');
    await _tap(tester, _button);
    expect(find.textContaining('onay bağlantısı gönderildi'), findsOneWidget);
    expect(find.text('Giriş yap'), findsOneWidget);
  });

  testWidgets('giriş hatası gösterilir, yazılanlar silinmez', (tester) async {
    final auth = _FakeAuth()
      ..failure = const AuthFailure('E-posta ya da şifre yanlış.');
    await _open(tester, auth);
    await _fill(tester, _mail, 'yanlis');
    await _tap(tester, _button);
    expect(find.text('E-posta ya da şifre yanlış.'), findsOneWidget);
    expect(find.text(_mail), findsOneWidget);
  });

  testWidgets('misafir haritayı görür, ihbar için girişe yönlendirilir', (
    tester,
  ) async {
    final auth = _FakeAuth();
    await _open(tester, auth);
    await _tap(tester, find.text('Misafir olarak haritaya bak'));
    expect(_reportButton, findsOneWidget);

    await _tap(tester, _reportButton);
    expect(find.text('Üniversite hesabı gerekli'), findsOneWidget);
    await _tap(tester, find.text('Vazgeç'));
    expect(find.text('Yeni ihbar'), findsNothing);

    await _tap(tester, _reportButton);
    await _tap(tester, find.text('Giriş yap'));
    expect(find.text('Misafir olarak haritaya bak'), findsNothing);
    await _fill(tester, _mail, 'sifrem');
    await _tap(tester, _button);
    expect(find.text('Yeni ihbar'), findsOneWidget);
  });

  testWidgets('oturumu açık olan doğrudan haritaya girer', (tester) async {
    await _open(tester, _FakeAuth(account: const Account(email: _mail)));
    expect(_reportButton, findsOneWidget);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 2.0),
    (Size(640, 320), 1.0),
  ]) {
    testWidgets('giriş ve üst çubuk ${size.width} px, x$scale taşmaz', (
      tester,
    ) async {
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
      await _tap(tester, find.text('Hesabın yok mu? Kayıt ol'));
      await _tap(tester, _button);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Misafir olarak haritaya bak'));
      await _tap(tester, find.byTooltip('Hesabım'));
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  }
}
