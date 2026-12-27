import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/fakes/fake_services.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:latlong2/latlong.dart';

import 'support/sample_campus.dart';

/// Kütüphaneye rota açık ve e1 yolunda tek kişinin buz ihbarı varken başlar.
Future<(ProviderContainer, FakeVoiceGuide, String)> _openRoute(
  WidgetTester tester, {
  required bool warm,
}) async {
  final voice = FakeVoiceGuide();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        voiceGuideProvider.overrideWithValue(voice),
      ],
      child: const KampusYasamApp(),
    ),
  );
  await tester.pumpAndSettle();

  await tester.enterText(find.byType(TextField), 'KÜTÜP');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Örnek Kütüphane'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Yol tarifi'));
  await tester.pumpAndSettle();
  if (warm) {
    await tester.tap(find.text('Sıcak'));
    await tester.pumpAndSettle();
  }
  expect(find.text('Mesafe: 715 m'), findsOneWidget);

  // OpenStreetMap atfı rota paneli açıkken de görünür kalmalı.
  final attribution = find.text('© OpenStreetMap katkıcıları');
  expect(attribution.hitTestable(), findsOneWidget);

  final container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  final id =
      await FakeReportRepository(
        container.read(fakeBackendProvider),
        'telefon2',
      ).submit(
        const ReportDraft(
          type: ReportType.ice,
          position: LatLng(39.9015, 41.2410),
          severity: 4,
          nearestEdgeId: 'e1',
        ),
      );
  await tester.pumpAndSettle();
  expect(find.text('Mesafe: 715 m'), findsOneWidget);
  expect(voice.spoken, isEmpty);

  return (container, voice, id);
}

int _dashedLines(WidgetTester tester) => tester
    .widget<PolylineLayer>(find.byType(PolylineLayer))
    .polylines
    .where((line) => line.pattern != const StrokePattern.solid())
    .length;

/// Gerçek rota motoru ve örnek grafikle, ekrandan demo akışı.
void main() {
  // Önbellekteki Future önceki testin sahte saatine bağlı kalır.
  setUp(rootBundle.clear);

  testWidgets('onaylanan buzlanma ekranda ve sesli uyarıyla rotayı kaydırır', (
    tester,
  ) async {
    final (container, voice, id) = await _openRoute(tester, warm: true);
    await container.read(reportRepositoryProvider).vote(id, stillThere: true);
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 725 m'), findsOneWidget);
    expect(find.textContaining('Yolunda buzlanma var'), findsOneWidget);
    expect(find.textContaining('Bu yolda'), findsNothing);
    expect(voice.spoken.single, contains('Rota değiştirildi, 10 m daha uzun.'));
    expect(_dashedLines(tester), 1);

    container.read(demoRoleProvider.notifier).state = UserRole.staff;
    await container.read(reportRepositoryProvider).resolve(id);
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 715 m'), findsOneWidget);
    expect(
      _dashedLines(tester),
      0,
      reason: 'tehlike kalkınca eski yol silinir',
    );
  });

  testWidgets('Sıcak kapalıyken rota değişmez ama buz uyarısı verilir', (
    tester,
  ) async {
    final (container, voice, id) = await _openRoute(tester, warm: false);
    final warning = find.textContaining('Bu yolda buzlanma var');
    expect(warning, findsNothing);

    await container.read(reportRepositoryProvider).vote(id, stillThere: true);
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 715 m'), findsOneWidget);
    expect(warning, findsOneWidget);
    expect(voice.spoken.single, contains('Sıcak seçeneğini aç'));

    // Aynı tehlike, ilgisiz bir ihbar gelince yeniden okunmaz.
    final other = FakeReportRepository(
      container.read(fakeBackendProvider),
      'telefon3',
    );
    await other.submit(
      const ReportDraft(
        type: ReportType.fault,
        position: LatLng(39.9, 41.244),
        severity: 1,
      ),
    );
    await tester.pumpAndSettle();
    expect(voice.spoken, hasLength(1));

    await tester.tap(find.text('Sıcak'));
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 725 m'), findsOneWidget);
    expect(warning, findsNothing);

    await tester.tap(find.text('Sıcak'));
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);

    container.read(demoRoleProvider.notifier).state = UserRole.staff;
    await container.read(reportRepositoryProvider).resolve(id);
    await tester.pumpAndSettle();
    expect(warning, findsNothing);
  });
}
