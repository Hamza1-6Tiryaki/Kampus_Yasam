import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:kampus_yasam/ui/screens/admin_screen.dart';
import 'package:kampus_yasam/ui/sheets/account_sheet.dart';
import 'package:kampus_yasam/ui/theme/winter_theme.dart';

import '../support/live_server.dart';
import '../support/sample_campus.dart';

final _event = AdminContent(
  kind: AdminContentKind.event,
  id: 'e1',
  title: 'Sahte konser',
  detail: 'Düzenleyen',
  placeId: 'ornek-kutuphane',
  createdAt: DateTime.now().toUtc(),
);

class _FakeAdmin implements AdminRepository {
  bool admin = false;
  final calls = <String>[];

  @override
  Future<bool> isAdmin() async => admin;

  @override
  Future<void> signOut() async => admin = false;

  @override
  Future<AdminOverview> loadOverview() async => AdminOverview(
    members: 42,
    staff: [
      StaffAccount(
        email: 'usta@atauni.edu.tr',
        approved: calls.contains('onay usta@atauni.edu.tr'),
      ),
    ],
    content: [
      if (!calls.any((c) => c.startsWith('kaldır'))) _event,
      AdminContent(
        kind: AdminContentKind.report,
        id: 'r1',
        title: 'ice',
        detail: '1 onay',
        createdAt: DateTime.now().toUtc(),
      ),
    ],
    blocked: const [
      BlockedPerson(id: 'b1', person: 'kotu@ogr.atauni.edu.tr', reason: 'x'),
    ],
    log: [
      AdminLogEntry(
        admin: 'Hamza',
        action: 'Duyuru kaldırıldı',
        createdAt: DateTime.now().toUtc(),
      ),
    ],
  );

  @override
  Future<void> approveStaff(String email) async => calls.add('onay $email');

  @override
  Future<void> revokeStaff(String email) async => calls.add('al $email');

  @override
  Future<void> deleteStaff(String email) async => calls.add('sil $email');

  @override
  Future<void> removeContent(
    AdminContent item, {
    bool blockAuthor = false,
  }) async => calls.add('kaldır ${item.id} $blockAuthor');

  @override
  Future<void> unblock(String blockId) async => calls.add('aç $blockId');

  @override
  Future<void> announce(String text, {required Duration duration}) async =>
      calls.add('duyuru $text ${duration.inHours}');

  @override
  Future<void> clearAnnouncement() async => calls.add('duyuru yok');
}

Widget _wrap(_FakeAdmin admin, Widget home) => ProviderScope(
  overrides: [
    ...sampleOverrides,
    adminRepositoryProvider.overrideWithValue(admin),
    accountProvider.overrideWith((_) => Stream.value(const Account())),
  ],
  child: MaterialApp(theme: winterTheme(), home: home),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(rootBundle.clear);

  testWidgets('panel düğmesi yalnızca yöneticide çıkar, çıkınca kaybolur', (
    tester,
  ) async {
    final admin = _FakeAdmin()..admin = true;
    await tester.pumpWidget(
      _wrap(
        admin,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => const AccountSheet(),
              ),
              child: const Text('Hesap'),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, find.text('Hesap'));
    await _tap(tester, find.text('Yönetim paneli'));
    expect(find.text('42'), findsOneWidget);
    await tester.tap(find.byTooltip('Yöneticilikten çık'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminScreen), findsNothing);
    await _tap(tester, find.text('Hesap'));
    expect(find.text('Yönetim paneli'), findsNothing);
  });

  testWidgets(
    'AccountSheet yönetici oturumunda misafir kayıt CTA göstermeden 320x568 x2.0 ekranda taşmaz',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final handle = tester.ensureSemantics();
      try {
        final admin = _FakeAdmin()..admin = true;
        await tester.pumpWidget(
          _wrap(admin, const Scaffold(body: AccountSheet())),
        );
        await tester.pumpAndSettle();

        expect(find.text('Yönetici oturumu'), findsOneWidget);
        expect(find.textContaining('Yönetici olarak girdin'), findsOneWidget);
        expect(find.text('Yönetim paneli'), findsOneWidget);
        expect(
          find.widgetWithText(OutlinedButton, 'Öğrenci girişi'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(OutlinedButton, 'Çıkış yap'),
          findsOneWidget,
        );
        expect(find.text('Kayıt ol'), findsNothing);
        expect(find.text('Giriş yap'), findsNothing);
        expect(find.text('Kampüs Puanı & Rozetler'), findsNothing);

        for (final guide in [
          androidTapTargetGuideline,
          labeledTapTargetGuideline,
          textContrastGuideline,
        ]) {
          await expectLater(tester, meetsGuideline(guide));
        }
        expect(tester.takeException(), isNull);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets('görevli onaylanır, içerik kaldırılıp ekleyen engellenir', (
    tester,
  ) async {
    final admin = _FakeAdmin()..admin = true;
    await tester.pumpWidget(_wrap(admin, const AdminScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Kar tatili');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('3 saat'));
    await _tap(tester, find.text('Duyuruyu yayınla'));
    expect(admin.calls.last, 'duyuru Kar tatili 3');

    await tester.tap(find.text('Kişiler (1)'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Onayla'));
    expect(find.text('Onaylı görevli'), findsOneWidget);
    expect(find.text('Kişiler'), findsOneWidget);
    await _tap(tester, find.text('Engeli kaldır'));
    expect(admin.calls.last, 'aç b1');

    await tester.tap(find.text('İçerik'));
    await tester.pumpAndSettle();
    expect(find.text('İhbar: Buzlanma'), findsOneWidget);
    await _tap(tester, find.text('Etkinlik'));
    expect(find.text('İhbar: Buzlanma'), findsNothing);
    await _tap(tester, find.text('Kaldır'));
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(admin.calls.last, 'aç b1', reason: 'vazgeçince silinmez');
    await _tap(tester, find.text('Kaldır'));
    await tester.tap(find.text('Kaldır ve engelle'));
    await tester.pumpAndSettle();
    expect(admin.calls.last, 'kaldır e1 true');
    expect(find.text('Bu türde içerik yok.'), findsOneWidget);
  });

  testWidgets('320 px ekranda ve büyük yazıda taşma olmaz, kurallara uyar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final handle = tester.ensureSemantics();
    final admin = _FakeAdmin()..admin = true;
    await tester.pumpWidget(_wrap(admin, const AdminScreen()));
    await tester.pumpAndSettle();
    for (final tab in ['Özet', 'Kişiler (1)', 'İçerik']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      for (final guide in [
        androidTapTargetGuideline,
        labeledTapTargetGuideline,
        textContrastGuideline,
      ]) {
        await expectLater(tester, meetsGuideline(guide), reason: tab);
      }
    }
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('duyuru haritada görünür, kapatılınca gider', (tester) async {
    final server = LiveServer()
      ..announcement = {'id': 'a1', 'text': 'Yarın kar tatili'};
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...sampleOverrides,
          tilesEnabledProvider.overrideWith((ref) => false),
          liveBackendProvider.overrideWithValue(LivePhone(server, 'a')),
        ],
        child: const KampusYasamApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Yarın kar tatili'), findsOneWidget);
    await tester.tap(find.byTooltip('Duyuruyu kapat'));
    await tester.pumpAndSettle();
    expect(find.text('Yarın kar tatili'), findsNothing);
    // Yeni duyuru yine görünür.
    server.announcement = {'id': 'a2', 'text': 'Yemekhane kapalı'};
    server.changes.add(LiveTable.announcement);
    await tester.pumpAndSettle();
    expect(find.text('Yemekhane kapalı'), findsOneWidget);
  });

  test('sunucunun panel cevabı okunur', () {
    final overview = LiveAdminRepository.parseOverview({
      for (final key in [
        'members',
        'activeReports',
        'unverifiedReports',
        'weekReports',
        'openRequests',
        'events',
        'lostCards',
      ])
        key: 3,
      'staff': [
        {'email': 'a@atauni.edu.tr', 'approved': false},
      ],
      'content': [
        {
          'kind': 'review',
          'id': 'y1',
          'title': '1/5',
          'detail': 'kötü',
          'placeId': 'p',
          'imageUrl': null,
          'createdAt': '2026-12-28T01:48:58.181758+00:00',
        },
      ],
      'blocked': <Object>[],
      'log': <Object>[],
    });
    expect((overview.members, overview.pendingStaff), (3, 1));
    expect(overview.content.single.kind, AdminContentKind.review);
  });
}
