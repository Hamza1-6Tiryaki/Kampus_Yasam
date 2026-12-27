import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/routing/dijkstra_route_planner.dart';
import 'package:latlong2/latlong.dart';

/// Kişi 4'ün verisini denetler; campus_graph.json değişince hatayı adıyla söyler.
void main() {
  final graph = CampusGraph.fromJson(
    jsonDecode(File('assets/data/campus_graph.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  final nodes = {for (final n in graph.nodes) n.id: n};

  test('bütün noktalar birbirine ulaşır', () {
    final planner = DijkstraRoutePlanner(graph);
    for (final n in graph.nodes) {
      expect(
        planner.plan(
          fromNodeId: graph.nodes.first.id,
          toNodeId: n.id,
          options: const RouteOptions(),
          reports: const [],
          now: DateTime.utc(2026),
        ),
        isNotNull,
        reason: '${n.id} hiçbir yola bağlı değil',
      );
    }
  });

  test('noktalar kampüs çevresinde (enlem ve boylam yer değiştirmemiş)', () {
    for (final n in graph.nodes) {
      expect(n.position.latitude, inInclusiveRange(39.88, 39.93), reason: n.id);
      expect(
        n.position.longitude,
        inInclusiveRange(41.20, 41.28),
        reason: n.id,
      );
    }
  });

  test('yol uzunluğu, geçtiği noktaların toplamına uyar', () {
    const distance = Distance(roundResult: false);
    for (final e in graph.edges) {
      final line = [
        if (!e.isAccess) nodes[e.from]!.position,
        ...e.points,
        nodes[e.to]!.position,
      ];
      var total = 0.0;
      for (var i = 1; i < line.length; i++) {
        total += distance(line[i - 1], line[i]);
      }
      expect(e.meters, closeTo(total, total * 0.02 + 1.5), reason: e.id);
      expect(e.id.length, lessThanOrEqualTo(64), reason: 'sunucu sınırı');
    }
  });

  test('rota binaların içinden geçmez', () {
    final base = CampusBase.fromJson(
      jsonDecode(File('assets/data/campus_base.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    expect(base.buildings.length, greaterThan(100));
    bool inside(LatLng p, List<LatLng> ring) {
      var result = false;
      for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
        final a = ring[i], b = ring[j];
        if ((a.latitude > p.latitude) != (b.latitude > p.latitude) &&
            p.longitude <
                (b.longitude - a.longitude) *
                        (p.latitude - a.latitude) /
                        (b.latitude - a.latitude) +
                    a.longitude) {
          result = !result;
        }
      }
      return result;
    }

    final planner = DijkstraRoutePlanner(graph);
    final named = graph.nodes.where((n) => n.name != null).toList();
    var meters = 0.0, indoors = 0.0;
    const distance = Distance(roundResult: false);
    for (final to in named.skip(1)) {
      final route = planner.plan(
        fromNodeId: named.first.id,
        toNodeId: to.id,
        options: const RouteOptions(),
        reports: const [],
        now: DateTime.utc(2026),
      )!;
      for (var i = 1; i < route.points.length; i++) {
        final a = route.points[i - 1], b = route.points[i];
        final length = distance(a, b);
        final middle = LatLng(
          (a.latitude + b.latitude) / 2,
          (a.longitude + b.longitude) / 2,
        );
        meters += length;
        if (base.buildings.any((ring) => inside(middle, ring))) {
          indoors += length;
        }
      }
    }
    // OSM'de bina altından geçen birkaç gerçek yol olabilir.
    expect(indoors / meters, lessThan(0.01));
  });
}
