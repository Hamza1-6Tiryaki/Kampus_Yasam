import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/fakes/fake_services.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:latlong2/latlong.dart';

/// Gerçek rota motoru ve örnek grafikle, ekrandan demo akışı.
void main() {
  testWidgets('onaylanan buzlanma ekranda ve sesli uyarıyla rotayı kaydırır', (
    tester,
  ) async {
    final voice = FakeVoiceGuide();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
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
    await tester.tap(find.text('Sıcak'));
    await tester.pumpAndSettle();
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

    await container.read(reportRepositoryProvider).vote(id, stillThere: true);
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 725 m'), findsOneWidget);
    expect(find.textContaining('Yolunda buzlanma var'), findsOneWidget);
    expect(voice.spoken.single, contains('Rota değiştirildi'));
  });
}
