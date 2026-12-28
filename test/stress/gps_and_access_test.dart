import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:latlong2/latlong.dart';

import '../support/fake_services.dart';
import '../support/sample_campus.dart';

class _Gps implements LocationSource {
  final positions = StreamController<LatLng>.broadcast();

  @override
  Stream<LatLng> watchPosition() => positions.stream;
}

Future<(ProviderContainer, _Gps, FakeVoiceGuide)> _start(
  WidgetTester tester,
) async {
  final gps = _Gps();
  final voice = FakeVoiceGuide();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        locationSourceProvider.overrideWithValue(gps),
        voiceGuideProvider.overrideWithValue(voice),
      ],
      child: const KampusYasamApp(),
    ),
  );
  await tester.pumpAndSettle();
  final c = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  return (c, gps, voice);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _goToLibrary(ProviderContainer c) =>
    c.read(destinationProvider.notifier).state = samplePlaces.firstWhere(
      (p) => p.id == 'ornek-kutuphane',
    );

void main() {
  setUp(rootBundle.clear);

  testWidgets('konum gelmeden sonsuza kadar hesaplanıyor denmez', (
    tester,
  ) async {
    final (c, gps, _) = await _start(tester);
    _goToLibrary(c);
    await _settle(tester);
    expect(find.textContaining('Konumun bekleniyor'), findsOneWidget);
    gps.positions.add(const LatLng(39.9, 41.24));
    await _settle(tester);
    expect(find.text('Mesafe: 715 m'), findsOneWidget);
  });

  testWidgets('konum izni yoksa nedeni söylenir', (tester) async {
    final (c, gps, _) = await _start(tester);
    gps.positions.addError(Exception('izin yok'));
    _goToLibrary(c);
    await _settle(tester);
    expect(find.textContaining('Konumuna ulaşılamıyor'), findsOneWidget);
  });

  testWidgets('kampüsten uzaktayken rotanın nereden başladığı söylenir', (
    tester,
  ) async {
    final (c, gps, _) = await _start(tester);
    gps.positions.add(const LatLng(39.9000, 41.3000));
    _goToLibrary(c);
    await _settle(tester);
    expect(find.textContaining('Kampüs yollarına uzaktasın'), findsOneWidget);
    gps.positions.add(const LatLng(39.9000, 41.2401));
    await _settle(tester);
    expect(find.textContaining('Kampüs yollarına uzaktasın'), findsNothing);
  });

  testWidgets('buzlu yolu yürüyüp geçmek "rota değiştirildi" dedirtmez', (
    tester,
  ) async {
    final (c, gps, voice) = await _start(tester);
    gps.positions.add(const LatLng(39.9000, 41.2400));
    final db = c.read(fakeBackendProvider);
    final id = await FakeReportRepository(db, 'a').submit(
      const ReportDraft(
        type: ReportType.ice,
        position: LatLng(39.9015, 41.2410),
        severity: 3,
        nearestEdgeId: 'e1',
      ),
    );
    await FakeReportRepository(db, 'b').vote(id, stillThere: true);
    _goToLibrary(c);
    await _settle(tester);
    expect(voice.spoken.single, contains('Bu yolda buzlanma'));

    gps.positions.add(const LatLng(39.9029, 41.2420));
    await _settle(tester);
    expect(find.text('Mesafe: 340 m'), findsOneWidget);
    expect(find.textContaining('Rota değiştirildi'), findsNothing);
    expect(voice.spoken, hasLength(1));
  });

  testWidgets('ilk buzu geçince sıradaki buz söylenir, rota değişti denmez', (
    tester,
  ) async {
    final (c, gps, voice) = await _start(tester);
    gps.positions.add(const LatLng(39.9000, 41.2400));
    final db = c.read(fakeBackendProvider);
    for (final (edge, severity) in const [('e1', 5), ('e2', 2)]) {
      final id = await FakeReportRepository(db, 'a').submit(
        ReportDraft(
          type: ReportType.ice,
          position: const LatLng(39.9015, 41.2410),
          severity: severity,
          nearestEdgeId: edge,
        ),
      );
      await FakeReportRepository(db, 'b').vote(id, stillThere: true);
    }
    _goToLibrary(c);
    await _settle(tester);
    voice.spoken.clear();
    gps.positions.add(const LatLng(39.9029, 41.2420));
    await _settle(tester);
    expect(voice.spoken.single, startsWith('Dikkat! Bu yolda buzlanma'));
    expect(find.textContaining('Rota değiştirildi'), findsNothing);
    expect(c.read(previousRouteProvider), isNull);
  });

  testWidgets('uzaktaki kullanıcıya "vardınız" denmez', (tester) async {
    final (c, gps, voice) = await _start(tester);
    gps.positions.add(const LatLng(39.9100, 41.2600));
    _goToLibrary(c);
    await _settle(tester);
    expect(find.text('Mesafe: 0 m'), findsOneWidget);
    expect(find.textContaining('vardınız'), findsNothing);
    await tester.ensureVisible(find.text('Sesli okut'));
    await tester.tap(find.text('Sesli okut'));
    await _settle(tester);
    expect(voice.spoken.single, isNot(contains('vardınız')));
    expect(voice.spoken.single, contains('uzaktasın'));
  });

  testWidgets('dokunma alanı, etiket ve kontrast kurallarına uyar', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final (c, gps, _) = await _start(tester);
    gps.positions.add(const LatLng(39.9000, 41.2400));

    Future<void> check(String screen) async {
      await _settle(tester);
      for (final guide in [
        androidTapTargetGuideline,
        labeledTapTargetGuideline,
        textContrastGuideline,
      ]) {
        final result = await guide.evaluate(tester);
        if (!result.passed) {
          debugPrint('ERISIM [$screen] ${guide.description}: ${result.reason}');
          _failures.add(screen);
        }
      }
    }

    await check('ana ekran');
    // Ekran okuyucu haritadaki pinleri adıyla okuyabilmeli.
    expect(find.bySemanticsLabel(RegExp('Örnek Kütüphane')), findsWidgets);
    await tester.tap(find.text('İhbar et'));
    await check('ihbar');
    await tester.binding.handlePopRoute();
    await _settle(tester);
    _goToLibrary(c);
    await check('rota');
    await tester.tap(find.byTooltip('Sunum paneli'));
    await check('sunum paneli');
    await tester.binding.handlePopRoute();
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'yemek');
    await check('arama');
    await tester.tap(find.text('Örnek Yemekhane'));
    await check('mekân kartı');
    await tester.binding.handlePopRoute();
    c.read(destinationProvider.notifier).state = null;
    await _settle(tester);

    for (final role in UserRole.values) {
      c.read(demoRoleProvider.notifier).state = role;
      await _settle(tester);
      if (role == UserRole.student) {
        await tester.tap(find.byIcon(Icons.event_rounded));
        await check('etkinlikler');
        final now = DateTime.now().toUtc();
        await c
            .read(eventRepositoryProvider)
            .publish(
              CampusEvent(
                id: '',
                title: 'Konser',
                category: EventCategory.culture,
                placeId: 'ornek-kutuphane',
                organizer: 'Müzik Topluluğu',
                startsAt: now,
                endsAt: now.add(const Duration(hours: 2)),
              ),
            );
        await check('etkinlik kartı');
        // Gönderildi mesajı düğmenin üstünden çekilsin.
        await tester.pump(const Duration(seconds: 5));
        await _settle(tester);
        await tester.tap(find.text('Etkinlik ekle'));
        await check('etkinlik formu');
        expect(find.text('Yayınla'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await _settle(tester);
      }
      await tester.tap(find.byIcon(Icons.forum_rounded));
      await check('başvurular $role');
      if (role == UserRole.student) {
        await tester.tap(find.text('Yeni başvuru'));
        await check('başvuru formu');
        await tester.enterText(find.byType(TextField), 'Lamba yanmıyor.');
        await tester.ensureVisible(find.text('Gönder'));
        await _settle(tester);
        await tester.tap(find.text('Gönder'));
        await check('başvuru kartı');
      } else {
        await tester.tap(find.text('Yanıtla'));
        await check('yanıt formu');
        await tester.binding.handlePopRoute();
        await _settle(tester);
      }
    }
    c.read(demoRoleProvider.notifier).state = UserRole.student;
    await _settle(tester);
    await tester.tap(find.byIcon(Icons.event_rounded));
    await _settle(tester);
    await tester.tap(find.text('Konser'));
    await check('etkinlik tanıtımı');
    await tester.tap(find.text('Haritada göster'));
    await check('haritada etkinlik');
    handle.dispose();
    expect(_failures, isEmpty);
  });
}

final _failures = <String>{};
