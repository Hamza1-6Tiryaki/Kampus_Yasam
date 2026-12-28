import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:kampus_yasam/services/services.dart';

import '../support/live_server.dart';
import '../support/sample_campus.dart';

Future<ProviderContainer> _start(
  WidgetTester tester, {
  UserRole role = UserRole.student,
  double textScale = 1,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        localRoleProvider.overrideWith((ref) => role),
      ],
      child: const KampusYasamApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
}

const _card = LostCardDraft(
  kind: LostCardKind.bank,
  nameOnCard: 'İpek Yıldız',
  foundPlaceId: 'ornek-yemekhane',
  deliveredPlaceId: 'ornek-kutuphane',
  deliveryNote: 'Danışma',
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(rootBundle.clear);

  testWidgets('kart bulan bildirir, sahibi adını arayıp yol tarifi alır', (
    tester,
  ) async {
    await _start(tester);
    await tester.tap(find.text('Kayıp Kart'));
    await tester.pumpAndSettle();
    expect(find.text('Şu an bildirilen kart yok.'), findsOneWidget);

    await tester.tap(find.text('Kart buldum'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextField, 'Karttaki ad soyad');
    await tester.enterText(name, 'İpek 1234');
    await _tap(tester, find.text('Bildir'));
    expect(find.textContaining('kart numarası istemiyoruz'), findsOneWidget);
    await tester.enterText(name, 'İpek Yıldız');
    await _tap(tester, find.text('Nerede buldun?'));
    await tester.tap(find.text('Örnek Yemekhane'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Hangi binaya bıraktın?'));
    await tester.tap(find.text('Örnek Kütüphane'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Bildir'));
    expect(find.text('Kartı kime bıraktığını yaz.'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Kime bıraktın?'),
      'Giriş katı danışma',
    );
    await _tap(tester, find.text('Bildir'));
    expect(find.text('Öğrenci kartı · İ••• Y•••'), findsOneWidget);
    expect(find.textContaining('İpek'), findsNothing);
    expect(find.text('Yol tarifi'), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'Ad soyad'), 'İpek');
    await _tap(tester, find.text('Kartımı ara'));
    expect(find.text('Karttaki adı ve soyadı yaz.'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Ad soyad'),
      'ipek yıldız',
    );
    await _tap(tester, find.text('Kartımı ara'));
    expect(find.text('Aradığın adla eşleşti'), findsOneWidget);
    expect(find.textContaining('Giriş katı danışma'), findsOneWidget);
    await _tap(tester, find.text('Yol tarifi'));
    expect(find.text('Mesafe: 715 m'), findsOneWidget);
  });

  testWidgets('banka kartı uyarısı çıkar, alınınca kayıt silinir', (
    tester,
  ) async {
    final c = await _start(tester);
    final cards = c.read(lostCardRepositoryProvider);
    await cards.reportFound(_card);
    await cards.searchByName('İpek Yıldız');
    await tester.pumpAndSettle();
    expect(
      tester.widget<Badge>(find.byType(Badge)).isLabelVisible,
      isTrue,
      reason: 'menüde işaret',
    );
    await tester.tap(find.text('Kayıp Kart'));
    await tester.pumpAndSettle();
    expect(find.textContaining('bankanı arayıp'), findsOneWidget);
    await _tap(tester, find.text('Kartımı aldım'));
    await tester.tap(find.text('Evet, sil'));
    await tester.pumpAndSettle();
    expect(find.text('Şu an bildirilen kart yok.'), findsOneWidget);
    await _tap(tester, find.text('Aramayı durdur'));
    expect(find.text('Kartımı ara'), findsOneWidget);
  });

  testWidgets('320 px ekranda ve büyük yazıda taşma olmaz, etiketler tam', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    final c = await _start(tester, textScale: 1.5);
    await c.read(lostCardRepositoryProvider).reportFound(_card);
    await tester.tap(find.byIcon(Icons.badge_rounded));
    await tester.pumpAndSettle();
    await c.read(lostCardRepositoryProvider).searchByName('İpek Yıldız');
    await tester.pumpAndSettle();
    for (final open in [false, true]) {
      if (open) {
        await tester.tap(find.text('Kart buldum'));
        await tester.pumpAndSettle();
      }
      for (final guide in [
        androidTapTargetGuideline,
        labeledTapTargetGuideline,
        textContrastGuideline,
      ]) {
        await expectLater(tester, meetsGuideline(guide));
      }
    }
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('görevli de sayfayı görür', (tester) async {
    await _start(tester, role: UserRole.staff);
    await tester.tap(find.text('Kayıp Kart'));
    await tester.pumpAndSettle();
    expect(find.text('Kayıp Kartlar'), findsOneWidget);
    await tester.tap(find.text('Başvurular'));
    await tester.pumpAndSettle();
    expect(find.text('Gelen başvurular'), findsOneWidget);
  });

  test(
    'canlı: yer yalnızca adı eşleşene gelir, alınca herkesten silinir',
    () async {
      final server = LiveServer();
      LiveLostCardRepository phone(String id) =>
          LiveLostCardRepository(LivePhone(server, id));
      final finder = phone('bulan'), owner = phone('sahip'), other = phone('x');
      await finder.reportFound(_card);
      final hidden = (await other.watchCards().first).single;
      expect((hidden.canClose, hidden.deliveryNote), (false, null));
      await owner.searchByName('İpek Yıldız');
      expect(await owner.watchSearchedName().first, 'İpek Yıldız');
      final mine = (await owner.watchCards().first).single;
      expect((mine.isMatch, mine.deliveredPlaceId), (true, 'ornek-kutuphane'));
      await owner.closeCard(mine.id);
      server.changes.add(LiveTable.lostCards);
      await pumpEventQueue();
      expect(await other.watchCards().first, isEmpty);
      await owner.stopSearch();
      expect(await owner.watchSearchedName().first, isNull);
    },
  );
}
