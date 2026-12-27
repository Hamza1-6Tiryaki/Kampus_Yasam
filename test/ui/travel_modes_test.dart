import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:kampus_yasam/ui/widgets/travel_modes.dart';

import '../support/fake_services.dart';
import '../support/sample_campus.dart';

final _near = samplePlaces.firstWhere((p) => p.nodeId != null);

BusNetwork _network(String code, Place destination, {bool useful = true}) =>
    BusNetwork.fromJson({
      'stops': [
        {'id': '${code}1', 'name': '$code biniş', 'lat': 39.9, 'lng': 41.24},
        {
          'id': '${code}2',
          'name': '$code iniş',
          'lat': destination.position.latitude,
          'lng': destination.position.longitude,
        },
      ],
      'lines': [
        if (useful)
          {
            'code': code,
            'name': '$code hattı',
            'stops': ['${code}1', '${code}2'],
            'path': [
              39.9,
              41.24,
              destination.position.latitude,
              destination.position.longitude,
            ],
          },
      ],
    });

Future<ProviderContainer> _open(
  WidgetTester tester,
  Place destination, {
  bool ring = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        busNetworkProvider.overrideWith(
          (ref) async => _network('G9', destination),
        ),
        ringNetworkProvider.overrideWith(
          (ref) async => _network('RİNG', destination, useful: ring),
        ),
      ],
      child: const KampusYasamApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(FlutterMap)),
  );
  container.read(destinationProvider.notifier).state = destination;
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUp(rootBundle.clear);

  test('süre yazımı', () {
    expect(formatMinutes(0.2), '1 dk');
    expect(formatMinutes(7.4), '7 dk');
    expect(formatMinutes(60), '1 sa');
    expect(formatMinutes(75), '1 sa 15 dk');
  });

  testWidgets('yürüme, ring ve otobüs süreleri yan yana görünür', (
    tester,
  ) async {
    final target = samplePlaces.lastWhere((p) => p.nodeId != null);
    final container = await _open(tester, target);
    final plans = container.read(transitPlansProvider).value!;
    expect(plans.keys, containsAll([TravelMode.ring, TravelMode.bus]));
    for (final label in ['Yürüme', 'Ring', 'Otobüs']) {
      expect(
        find.bySemanticsLabel(RegExp('^$label, yaklaşık \\d+ dk')),
        findsOneWidget,
      );
    }

    await tester.tap(find.bySemanticsLabel(RegExp('^Otobüs, yaklaşık')));
    await tester.pumpAndSettle();
    expect(find.textContaining('+ bekleme'), findsOneWidget);
    expect(find.textContaining('G9 biniş'), findsOneWidget);
    expect(find.textContaining('İneceğin durak: G9 iniş'), findsOneWidget);
    expect(find.textContaining('Mesafe:'), findsNothing);
    final lines = tester
        .widget<PolylineLayer>(find.byKey(const ValueKey('rota')))
        .polylines;
    expect(lines, isNotEmpty);
    expect(lines.first.points.length, greaterThan(1));
    expect(tester.takeException(), isNull);

    // Yeni hedefte yürüme seçili başlar.
    container.read(destinationProvider.notifier).state = _near;
    await tester.pumpAndSettle();
    expect(container.read(travelModeProvider), TravelMode.walk);
  });

  testWidgets('uygun ring yoksa söylenir', (tester) async {
    final target = samplePlaces.lastWhere((p) => p.nodeId != null);
    await _open(tester, target, ring: false);
    await tester.tap(find.bySemanticsLabel('Ring, uygun yol yok'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ring yolculuğu yok'), findsOneWidget);
  });
}
