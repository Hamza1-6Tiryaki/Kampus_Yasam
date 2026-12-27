import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/fakes/fake_services.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/campus_map.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:latlong2/latlong.dart';

import '../support/sample_campus.dart';

void main() {
  testWidgets('karosuz haritada yollar, katmanlar ve dokunma olayları', (
    tester,
  ) async {
    const start = LatLng(40, 41);
    const end = LatLng(40.01, 41.01);
    const graph = CampusGraph(
      nodes: [
        GraphNode(id: 'a', position: start),
        GraphNode(id: 'b', position: end),
      ],
      edges: [
        GraphEdge(
          id: 'x',
          from: 'a',
          to: 'b',
          meters: 1400,
          exposure: 0,
          stairs: false,
          ramp: false,
        ),
      ],
    );
    const route = CampusRoute(
      nodeIds: ['a', 'b'],
      edgeIds: ['x'],
      points: [start, end],
      meters: 1400,
      steps: [],
    );
    const places = [
      Place(
        id: 'p',
        name: 'Yurt',
        category: PlaceCategory.dormitory,
        position: start,
      ),
      Place(
        id: 'r',
        name: 'Durak',
        category: PlaceCategory.ringStop,
        position: end,
      ),
    ];
    final now = DateTime.now().toUtc();
    Report report(ReportType type, LatLng point) => Report(
      id: type.name,
      type: type,
      position: point,
      severity: 1,
      createdBy: 'test',
      createdAt: now,
      expiresAt: now.add(type.ttl),
    );
    final reports = [
      report(ReportType.ice, const LatLng(40.01, 41)),
      report(ReportType.ringSighting, const LatLng(40, 41.01)),
    ];
    Place? tappedPlace;
    Report? tappedReport;
    LatLng? pressed;
    final style = MapStyle(
      routeColor: Colors.blue,
      routeWidth: 6,
      previousRouteColor: Colors.black,
      blockedColor: Colors.red,
      stairsMarker: (_) => const Icon(Icons.stairs),
      pathColor: Colors.grey,
      backgroundColor: Colors.white,
      placeMarker: (_, place) => Text(place.name),
      reportMarker: (_, r) => Text(r.type == ReportType.ice ? 'Buz' : 'Ring'),
      userMarker: (_) => const Icon(Icons.person),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...sampleOverrides,
          tilesEnabledProvider.overrideWith((ref) => false),
          campusGraphProvider.overrideWith((ref) async => graph),
          placesProvider.overrideWith((ref) => Stream.value(places)),
          reportsProvider.overrideWith((ref) => Stream.value(reports)),
          positionProvider.overrideWith(
            (ref) => Stream.value(const LatLng(40.005, 41.005)),
          ),
          routeResultProvider.overrideWith(
            (ref) async => const RouteResult(route),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => CampusMap(
                style: style,
                layers: ref.watch(visibleLayersProvider),
                onPlaceTap: (p) => tappedPlace = p,
                onReportTap: (r) => tappedReport = r,
                onLongPress: (p) => pressed = p,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TileLayer), findsNothing);
    expect(find.textContaining('OpenStreetMap'), findsOneWidget);
    expect(find.byIcon(Icons.person), findsOneWidget);
    final lines = find.byWidgetPredicate((widget) => widget is PolylineLayer);
    expect(tester.widget<PolylineLayer>(lines).polylines.length, 2);
    await tester.tap(find.text('Yurt'));
    await tester.pumpAndSettle();
    expect(tappedPlace, places.first);
    await tester.tap(find.text('Buz'));
    await tester.pumpAndSettle();
    expect(tappedReport, reports.first);
    await tester.longPress(find.byType(FlutterMap));
    await tester.pumpAndSettle();
    expect(pressed, isNotNull);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(CampusMap)),
      listen: false,
    );
    container.read(visibleLayersProvider.notifier).state = {MapLayer.ring};
    await tester.pumpAndSettle();
    expect(find.text('Durak'), findsOneWidget);
    expect(find.text('Ring'), findsOneWidget);
    expect(find.text('Yurt'), findsNothing);
    expect(find.text('Buz'), findsNothing);
    expect(
      tester.widget<PolylineLayer>(lines).polylines.single.color,
      style.pathColor,
    );
    expect(find.byIcon(Icons.person), findsOneWidget);
    expect(find.byType(TileLayer), findsNothing);
  });

  testWidgets('hedef seçilince harita rotaya yaklaşır, sonra oynatmaz', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...sampleOverrides,
          tilesEnabledProvider.overrideWith((ref) => false),
        ],
        child: const KampusYasamApp(),
      ),
    );
    await tester.pumpAndSettle();
    final map = tester.element(find.byType(PolylineLayer).first);
    MapCamera camera() => MapCamera.of(map);
    final container = ProviderScope.containerOf(map);
    container.read(destinationProvider.notifier).state = samplePlaces
        .firstWhere((p) => p.id == 'ornek-durak');
    await tester.pumpAndSettle();
    final route = container.read(routeResultProvider).value!.route!;
    for (final point in route.points) {
      expect(camera().visibleBounds.contains(point), isTrue);
    }

    final framed = camera().center;
    container.read(routeOptionsProvider.notifier).state = const RouteOptions(
      warm: true,
    );
    await tester.pumpAndSettle();
    expect(camera().center, framed);
  });
}
