import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/routing/dijkstra_route_planner.dart';
import 'package:kampus_yasam/services/services.dart';

/// Gerçek kampüs haritası ve gerçek ihbar servisiyle demo akışı.
void main() {
  final graph = CampusGraph.fromJson(
    jsonDecode(File(AppConfig.campusGraphAsset).readAsStringSync())
        as Map<String, dynamic>,
  );
  final planner = DijkstraRoutePlanner(graph);
  final places =
      jsonDecode(File(AppConfig.seedPlacesAsset).readAsStringSync()) as List;
  const both = RouteOptions(warm: true, accessible: true);
  final now = DateTime.now().toUtc();

  CampusRoute? plan(
    String from,
    String to, [
    RouteOptions options = const RouteOptions(),
    List<Report> reports = const [],
  ]) => planner.plan(
    fromNodeId: from,
    toNodeId: to,
    options: options,
    reports: reports,
    now: now,
  );

  test('her sunum noktasından her mekâna Sıcak + Engelsiz yol var', () {
    for (final from in AppConfig.demoWaypoints) {
      for (final place in places.cast<Map<String, dynamic>>()) {
        expect(
          plan(from.nodeId, place['nodeId'] as String, both),
          isNotNull,
          reason: '${from.label} -> ${place['name']}',
        );
      }
    }
  });

  test('iki telefon: ihbar, onay, rota kayması, görevli çözümü', () async {
    final store = SharedCampusStore();
    CampusReportRepository phone(String id, [UserRole r = UserRole.student]) =>
        CampusReportRepository(
          session: SessionServiceImpl(userId: id, role: r),
          store: store,
        );
    final phone1 = phone('telefon1'), phone2 = phone('telefon2');
    const from = 'n_kyk_yurtlar', to = 'n_fuat_sezgin';
    final original = plan(from, to, both)!;
    // Yolun ortasındaki parça buzlanır.
    final icy = original.edgeIds[original.edgeIds.length ~/ 2];
    final edge = graph.edges.firstWhere((e) => e.id == icy);
    final id = await phone2.submit(
      ReportDraft(
        type: ReportType.ice,
        position: graph.nodes.firstWhere((n) => n.id == edge.from).position,
        severity: 5,
        nearestEdgeId: icy,
      ),
    );
    Future<CampusRoute?> current() async =>
        plan(from, to, both, await phone1.watchActive().first);

    expect((await current())!.edgeIds, original.edgeIds);
    await phone1.vote(id, stillThere: true);
    final detour = (await current())!;
    expect(detour.edgeIds, isNot(contains(icy)));
    printOnFailure('${original.meters} -> ${detour.meters}');

    await phone('gorevli', UserRole.staff).resolve(id);
    expect((await current())!.edgeIds, original.edgeIds);
  });

  testWidgets('süresi dolan ihbar gerçek serviste de kendiliğinden düşer', (
    tester,
  ) async {
    final start = tester.binding.clock.now();
    final store = SharedCampusStore(
      clock: () => now.add(tester.binding.clock.now().difference(start)),
    );
    final repository = CampusReportRepository(
      session: SessionServiceImpl(userId: 'a'),
      store: store,
    );
    final seen = <int>[];
    final sub = repository.watchActive().listen((r) => seen.add(r.length));
    repository.submit(
      ReportDraft(
        type: ReportType.ringSighting,
        position: graph.nodes.first.position,
        severity: 1,
      ),
    );
    await tester.pump();
    expect(seen.last, 1);
    await tester.pump(const Duration(minutes: 10, seconds: 1));
    expect(seen.last, 0);
    sub.cancel();
  });
}
