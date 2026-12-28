import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:latlong2/latlong.dart';

import '../support/fake_services.dart';
import '../support/sample_campus.dart';

Future<void> _choose(WidgetTester tester, String place, String action) async {
  await tester.enterText(find.byType(TextField), place);
  await tester.pumpAndSettle();
  await tester.tap(find.text(place).last);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(action));
  await tester.pumpAndSettle();
  await tester.tap(find.text(action));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('rota seçilen mekândan başlar, ihbar konumu GPS kalır', (
    tester,
  ) async {
    const gps = LatLng(39.9000, 41.2400);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...sampleOverrides,
          tilesEnabledProvider.overrideWith((ref) => false),
          locationSourceProvider.overrideWithValue(
            const FakeLocationSource(gps),
          ),
        ],
        child: const KampusYasamApp(),
      ),
    );
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    await _choose(tester, 'Örnek Yurt', 'Rotaya buradan başla');
    expect(find.textContaining('Başlangıç: Örnek Yurt'), findsOneWidget);
    await _choose(tester, 'Örnek Kütüphane', 'Yol tarifi');

    final start = c.read(routeStartProvider)!;
    Future<CampusRoute> route() async =>
        (await c.read(routeResultProvider.future))!.route!;
    expect((await route()).nodeIds.first, start.nodeId);
    expect(find.text('Başlangıç: Örnek Yurt'), findsOneWidget);
    expect(c.read(positionProvider).value, gps);

    await tester.tap(find.text('Konumumdan başla'));
    await tester.pumpAndSettle();
    expect(find.text('Başlangıç: Örnek Yurt'), findsNothing);
    expect(c.read(routeStartProvider), isNull);

    c.read(routeStartProvider.notifier).state = start;
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kapat').first);
    await tester.pumpAndSettle();
    expect(c.read(routeStartProvider), isNull, reason: 'rota kapanınca');
  });
}
