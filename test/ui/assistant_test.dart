import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:latlong2/latlong.dart';

import '../support/sample_campus.dart';

/// Birimlerin haritadaki yeri test haritasında yoktur; biri eklenir.
const _registry = Place(
  id: 'p_ogrenci_isleri',
  name: 'Öğrenci İşleri',
  category: PlaceCategory.building,
  position: LatLng(39.9030, 41.2460),
  nodeId: 'n4',
);

Future<ProviderContainer> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        placesProvider.overrideWith((ref) => Stream.value(const [_registry])),
      ],
      child: const KampusYasamApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  await tester.tap(find.byTooltip("AtaAsistan'a sor"));
  // Model dosyası gerçek zamanda okunur.
  await tester.runAsync(() => container.read(assistantProvider.future));
  await tester.pumpAndSettle();
  return container;
}

Future<void> _ask(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.tap(find.byTooltip('Gönder'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(rootBundle.clear);

  testWidgets('kaynaklı cevap gelir, fakülte seçilince kime gidileceği çıkar', (
    tester,
  ) async {
    await _open(tester);
    await _ask(tester, 'raporluydum vizeye giremedim');
    expect(find.text('Mazeret sınavı'), findsOneWidget);
    expect(find.textContaining('en geç 3 iş günü'), findsOneWidget);
    // Yorum kuralın üstünde; ayrıntı ve bağlantı istenince açılır.
    expect(
      tester.getTopLeft(find.textContaining('Yorumum')).dy,
      lessThan(tester.getTopLeft(find.textContaining('en geç 3 iş günü')).dy),
    );
    expect(find.textContaining('ikinci hak'), findsNothing);
    await _tap(tester, find.text('Ayrıntılar'));
    expect(find.textContaining('ikinci hak'), findsOneWidget);
    expect(find.textContaining('mevzuat.gov.tr'), findsOneWidget);
    await _tap(tester, find.text('Gizle'));
    expect(find.textContaining('ikinci hak'), findsNothing);
    expect(find.textContaining('Kaynak: Ön Lisans'), findsOneWidget);
    await _tap(tester, find.text('Fen Fakültesi'));
    expect(find.textContaining('fenfak@atauni.edu.tr'), findsOneWidget);
  });

  testWidgets('ekrana sığmayan cevap da başından görünür', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _open(tester);
    for (final question in [
      'agnom 2.50 yatay geçiş yapabilir miyim',
      'raporluydum vizeye giremedim',
      'selam',
    ]) {
      await _ask(tester, question);
      final top = tester.getTopLeft(find.text(question)).dy;
      expect(top, inInclusiveRange(56, 500), reason: question);
    }
  });

  testWidgets('birime yol tarifi haritayı açar', (tester) async {
    await _open(tester);
    await _ask(tester, 'öğrenci belgesini nereden alırım');
    await _tap(tester, find.text('Yol tarifi'));
    expect(find.text('Mesafe: 715 m'), findsOneWidget);
    expect(find.byTooltip("AtaAsistan'a sor"), findsNothing);
  });

  testWidgets('bilmediği soru görevliye talep olarak hazırlanır', (
    tester,
  ) async {
    final c = await _open(tester);
    await _ask(tester, 'disiplin cezası aldım savunma verecek miyim');
    expect(find.textContaining('elimde resmî bir bilgi yok'), findsOneWidget);
    await _tap(tester, find.text('Görevliye sor'));
    await _tap(tester, find.text('Gönder'));
    final requests = await c.read(requestsProvider.future);
    expect(requests.single.kind, RequestKind.request);
    expect(requests.single.text, contains('disiplin'));
  });

  testWidgets('ders sorusunda bölüm bir kez seçilir', (tester) async {
    await _open(tester);
    await _ask(tester, 'veri yapıları kaç akts');
    await _tap(tester, find.text('Bölümünü seç'));
    await tester.enterText(find.byType(TextField).last, 'bilgisayar müh');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Bilgisayar Mühendisliği'));
    expect(find.text('MBM203 Veri Yapıları ve Algoritmalar'), findsOneWidget);
    await _ask(tester, 'görsel programlama kaç akts');
    expect(find.text('MBM205 Görsel Programlama'), findsOneWidget);
    expect(find.textContaining('3. yarıyıl'), findsWidgets);
  });

  testWidgets('durum kontrolü sorudaki ortalamayla açılır', (tester) async {
    await _open(tester);
    await _ask(tester, 'ortalamam 2.90 çap yapabilir miyim');
    await _tap(tester, find.text('Durumumu kontrol et'));
    expect(find.text('2.90'), findsOneWidget);
    expect(
      find.textContaining('Eksik: bütün dersleri geçmek, sınıfta ilk %20'),
      findsOneWidget,
    );
    await _tap(tester, find.textContaining('bütün derslerimi geçtim'));
    await _tap(tester, find.textContaining('ilk %20 içindeyim'));
    expect(find.text('Üç şart da tutuyor.'), findsOneWidget);
  });

  testWidgets('320 px ekranda ve büyük yazıda taşmaz, kurallara uyar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final handle = tester.ensureSemantics();
    await _open(tester);
    for (final question in [
      '',
      'raporluydum vizeye giremedim',
      'çap şartları',
    ]) {
      if (question.isNotEmpty) await _ask(tester, question);
      for (final guide in [
        androidTapTargetGuideline,
        labeledTapTargetGuideline,
        textContrastGuideline,
      ]) {
        await expectLater(tester, meetsGuideline(guide), reason: question);
      }
    }
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
