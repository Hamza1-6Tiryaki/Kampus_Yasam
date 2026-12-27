import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/routing/dijkstra_route_planner.dart';
import 'package:latlong2/latlong.dart';

/// Kişi 4'ün verisini denetler; campus_graph.json değişince hatayı adıyla söyler.
void main() {
  final graph = CampusGraph.fromJson(
    jsonDecode(File('assets/data/campus_graph_atauni.json').readAsStringSync())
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

  test('yol uzunluğu iki nokta arasındaki kuş uçuşundan kısa değil', () {
    const distance = Distance(roundResult: false);
    for (final e in graph.edges) {
      final straight = distance(nodes[e.from]!.position, nodes[e.to]!.position);
      expect(e.meters, greaterThan(straight * 0.95), reason: e.id);
      expect(e.meters, lessThan(straight * 4 + 20), reason: e.id);
    }
  });
}
