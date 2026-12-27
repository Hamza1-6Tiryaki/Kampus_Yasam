import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/routing/dijkstra_route_planner.dart';
import 'package:latlong2/latlong.dart';

final _now = DateTime.utc(2026, 12, 27, 12);

CampusGraph _randomGraph(Random r, int nodeCount, int edgeCount) => CampusGraph(
  nodes: [
    for (var i = 0; i < nodeCount; i++)
      GraphNode(
        id: 'n$i',
        position: LatLng(
          39.9 + r.nextDouble() / 100,
          41.24 + r.nextDouble() / 100,
        ),
      ),
  ],
  edges: [
    for (var i = 0; i < edgeCount; i++)
      GraphEdge(
        id: 'e$i',
        from: 'n${r.nextInt(nodeCount)}',
        to: 'n${r.nextInt(nodeCount)}',
        meters: r.nextInt(400).toDouble(),
        exposure: r.nextInt(11) / 10,
        stairs: r.nextInt(5) == 0,
        ramp: r.nextInt(4) == 0,
      ),
  ],
);

Report _randomReport(Random r, int i, int edgeCount) => Report(
  id: 'r$i',
  type: ReportType.values[r.nextInt(ReportType.values.length)],
  position: const LatLng(39.9, 41.24),
  severity: 1 + r.nextInt(5),
  createdBy: 'u',
  createdAt: _now,
  expiresAt: _now.add(Duration(hours: r.nextInt(4) == 0 ? -1 : 1)),
  nearestEdgeId: r.nextInt(6) == 0 ? null : 'e${r.nextInt(edgeCount)}',
  confirmCount: 1 + r.nextInt(3),
  status: r.nextInt(5) == 0 ? ReportStatus.resolved : ReportStatus.active,
);

/// Sözleşmedeki kuralların motordan bağımsız, düz yazımı. Kapalı yol: null.
double? _cost(GraphEdge e, RouteOptions o, List<Report> reports) {
  var severity = 0;
  for (final r in reports) {
    final counts =
        (r.type == ReportType.ice || r.type == ReportType.icicle) &&
        r.confirmCount >= 2 &&
        r.status == ReportStatus.active &&
        r.expiresAt.isAfter(_now) &&
        r.nearestEdgeId == e.id;
    if (counts) severity = max(severity, r.severity);
  }
  if (o.accessible && (e.stairs || (e.ramp && severity > 0))) return null;
  return o.warm ? e.meters * (1 + e.exposure) + severity * 250 : e.meters;
}

double _bellmanFord(
  CampusGraph g,
  String from,
  String to,
  double? Function(GraphEdge) cost,
) {
  final d = {for (final n in g.nodes) n.id: double.infinity}..[from] = 0;
  for (var i = 0; i < g.nodes.length; i++) {
    for (final e in g.edges) {
      final c = cost(e);
      if (c == null) continue;
      d[e.to] = min(d[e.to]!, d[e.from]! + c);
      d[e.from] = min(d[e.from]!, d[e.to]! + c);
    }
  }
  return d[to]!;
}

void main() {
  test('2000 rastgele haritada en ucuz ve kurallara uygun yol bulunur', () {
    final r = Random(27);
    var found = 0, blocked = 0, explained = 0;
    for (var i = 0; i < 2000; i++) {
      final nodeCount = 2 + r.nextInt(10), edgeCount = 1 + r.nextInt(20);
      final graph = _randomGraph(r, nodeCount, edgeCount);
      final reports = [
        for (var k = 0; k < r.nextInt(8); k++) _randomReport(r, k, edgeCount),
      ];
      final options = RouteOptions(
        warm: r.nextBool(),
        accessible: r.nextBool(),
      );
      final from = 'n${r.nextInt(nodeCount)}', to = 'n${r.nextInt(nodeCount)}';
      final route = DijkstraRoutePlanner(graph).plan(
        fromNodeId: from,
        toNodeId: to,
        options: options,
        reports: reports,
        now: _now,
      );
      double? cost(GraphEdge e) => _cost(e, options, reports);
      final expected = _bellmanFord(graph, from, to, cost);
      final reason = 'deneme $i';
      if (route == null) {
        blocked++;
        expect(expected, double.infinity, reason: reason);
        final blockers = DijkstraRoutePlanner(graph).findBlockers(
          fromNodeId: from,
          toNodeId: to,
          options: options,
          reports: reports,
          now: _now,
        );
        // Her kapalı parça 1, açık parça 0: en az kaç engel aşılmalı?
        final fewest = _bellmanFord(
          graph,
          from,
          to,
          (e) => cost(e) == null ? 1 : 0,
        );
        expect(blockers.length, fewest.isFinite ? fewest : 0, reason: reason);
        if (blockers.isNotEmpty) explained++;
        for (final b in blockers) {
          final e = graph.edges.firstWhere((e) => e.id == b.edgeId);
          expect(cost(e), isNull, reason: reason);
          expect(b.kind == BlockerKind.stairs, e.stairs, reason: reason);
        }
        continue;
      }
      found++;
      final edges = {for (final e in graph.edges) e.id: e};
      var total = 0.0, meters = 0.0;
      expect(route.nodeIds.first, from, reason: reason);
      expect(route.nodeIds.last, to, reason: reason);
      expect(route.nodeIds.length, route.edgeIds.length + 1, reason: reason);
      for (var k = 0; k < route.edgeIds.length; k++) {
        final e = edges[route.edgeIds[k]]!;
        expect(
          {e.from, e.to},
          {route.nodeIds[k], route.nodeIds[k + 1]},
          reason: reason,
        );
        total += cost(e)!;
        meters += e.meters;
      }
      expect(total, closeTo(expected, 1e-6), reason: reason);
      expect(route.meters, closeTo(meters, 1e-6), reason: reason);
    }
    expect(found, greaterThan(300));
    expect(blocked, greaterThan(300));
    expect(explained, greaterThan(50));
  });

  test('60 düğümlü haritada ortalama hesap süresi', () {
    final r = Random(1);
    final planner = DijkstraRoutePlanner(_randomGraph(r, 60, 120));
    final reports = [for (var k = 0; k < 200; k++) _randomReport(r, k, 120)];
    final watch = Stopwatch()..start();
    for (var i = 0; i < 1000; i++) {
      planner.plan(
        fromNodeId: 'n${r.nextInt(60)}',
        toNodeId: 'n${r.nextInt(60)}',
        options: const RouteOptions(warm: true, accessible: true),
        reports: reports,
        now: _now,
      );
    }
    final ms = watch.elapsedMicroseconds / 1000 / 1000;
    // ignore: avoid_print
    print('Ortalama ${ms.toStringAsFixed(3)} ms');
    expect(ms, lessThan(50));
  });
}
