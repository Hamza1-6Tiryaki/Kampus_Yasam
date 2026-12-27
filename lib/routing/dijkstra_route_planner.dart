import 'dart:collection';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../contracts/contracts.dart';

class DijkstraRoutePlanner implements RoutePlanner {
  DijkstraRoutePlanner(CampusGraph graph) {
    if (graph.nodes.isEmpty) {
      throw const FormatException('Kampüs grafiğinde düğüm yok.');
    }
    for (final node in graph.nodes) {
      if (_nodes.containsKey(node.id) || !node.position.isValid) {
        throw FormatException('Geçersiz düğüm: ${node.id}');
      }
      _nodes[node.id] = node;
      _adjacent[node.id] = [];
    }
    for (final edge in graph.edges) {
      if (_edges.containsKey(edge.id) ||
          !_nodes.containsKey(edge.from) ||
          !_nodes.containsKey(edge.to) ||
          !edge.meters.isFinite ||
          edge.meters < 0 ||
          !edge.exposure.isFinite ||
          edge.exposure < 0 ||
          edge.exposure > 1) {
        throw FormatException('Geçersiz yol: ${edge.id}');
      }
      _edges[edge.id] = edge;
      _adjacent[edge.from]!.add(edge);
      _adjacent[edge.to]!.add(edge);
    }
  }

  static const _distance = Distance(roundResult: false);
  final _nodes = <String, GraphNode>{};
  final _edges = <String, GraphEdge>{};
  final _adjacent = <String, List<GraphEdge>>{};

  @override
  CampusRoute? plan({
    required String fromNodeId,
    required String toNodeId,
    required RouteOptions options,
    required List<Report> reports,
    required DateTime now,
  }) {
    final hazards = _hazards(reports, now);
    return _search(
      fromNodeId,
      toNodeId,
      (edge) => options.accessible && _closedBy(edge, hazards) != null
          ? null
          : _weight(edge, options, hazards),
    );
  }

  @override
  List<RouteBlocker> findBlockers({
    required String fromNodeId,
    required String toNodeId,
    required RouteOptions options,
    required List<Report> reports,
    required DateTime now,
  }) {
    if (!options.accessible) return const [];
    final hazards = _hazards(reports, now);
    // Kapalı parça her gerçek yoldan pahalı olsun ki en az sayıda seçilsin.
    const closedCost = 1e9;
    final route = _search(
      fromNodeId,
      toNodeId,
      (edge) =>
          _weight(edge, options, hazards) +
          (_closedBy(edge, hazards) != null ? closedCost : 0),
    );
    return [
      for (final id in route?.edgeIds ?? const <String>[])
        if (_closedBy(_edges[id]!, hazards) case final kind?)
          RouteBlocker(
            edgeId: id,
            kind: kind,
            points: [
              _nodes[_edges[id]!.from]!.position,
              _nodes[_edges[id]!.to]!.position,
            ],
          ),
    ];
  }

  /// Yol parçası başına en şiddetli, rotayı etkileyen ihbar.
  Map<String, Report> _hazards(List<Report> reports, DateTime now) {
    final hazards = <String, Report>{};
    for (final report in reports) {
      final id = report.nearestEdgeId;
      if (id != null &&
          report.type.affectsRoute &&
          report.verified &&
          report.isActiveAt(now) &&
          report.severity > (hazards[id]?.severity ?? 0)) {
        hazards[id] = report;
      }
    }
    return hazards;
  }

  /// Engelsiz rotada parçayı kapatan neden; açıksa null.
  BlockerKind? _closedBy(GraphEdge edge, Map<String, Report> hazards) {
    if (edge.stairs) return BlockerKind.stairs;
    final hazard = hazards[edge.id];
    if (!edge.ramp || hazard == null) return null;
    return hazard.type == ReportType.ice ? BlockerKind.ice : BlockerKind.icicle;
  }

  double _weight(
    GraphEdge edge,
    RouteOptions options,
    Map<String, Report> hazards,
  ) => options.warm
      ? edge.meters * (1 + edge.exposure) +
            (hazards[edge.id]?.severity ?? 0) * 250
      : edge.meters;

  /// [weight] null dönen yol parçası kullanılmaz.
  CampusRoute? _search(
    String fromNodeId,
    String toNodeId,
    double? Function(GraphEdge edge) weight,
  ) {
    if (!_nodes.containsKey(fromNodeId) || !_nodes.containsKey(toNodeId)) {
      return null;
    }
    final costs = <String, double>{fromNodeId: 0};
    final previous = <String, (String, GraphEdge)>{};
    final queue = SplayTreeSet<(double, String)>((a, b) {
      final order = a.$1.compareTo(b.$1);
      return order != 0 ? order : a.$2.compareTo(b.$2);
    });
    queue.add((0.0, fromNodeId));
    while (queue.isNotEmpty) {
      final current = queue.first;
      queue.remove(current);
      final (cost, id) = current;
      if (cost != costs[id]) continue;
      if (id == toNodeId) return _route(id, previous);

      for (final edge in _adjacent[id]!) {
        final extra = weight(edge);
        if (extra == null) continue;
        final next = edge.from == id ? edge.to : edge.from;
        final candidate = cost + extra;
        if (candidate >= (costs[next] ?? double.infinity)) continue;
        costs[next] = candidate;
        previous[next] = (id, edge);
        queue.add((candidate, next));
      }
    }
    return null;
  }

  CampusRoute _route(String end, Map<String, (String, GraphEdge)> previous) {
    final nodes = [_nodes[end]!];
    final edges = <GraphEdge>[];
    while (previous.containsKey(nodes.last.id)) {
      final (id, edge) = previous[nodes.last.id]!;
      nodes.add(_nodes[id]!);
      edges.add(edge);
    }
    final path = nodes.reversed.toList();
    final roads = edges.reversed.toList();
    final steps = <RouteStep>[];
    var meters = 0.0;
    for (var i = 0; i < roads.length; i++) {
      final length = roads[i].meters;
      meters += length;
      final direction = i == 0
          ? ''
          : _turn(path[i - 1].position, path[i].position, path[i + 1].position);
      final name = path[i + 1].name?.trim() ?? '';
      final toward = name.isEmpty ? '' : '$name yönünde ';
      steps.add(
        RouteStep(
          instruction: '$direction$toward${length.round()} metre ilerleyin.',
          position: path[i].position,
          meters: length,
        ),
      );
    }
    final destination = path.last.name?.trim() ?? '';
    steps.add(
      RouteStep(
        instruction: destination.isEmpty
            ? 'Hedefinize vardınız.'
            : 'Hedefinize vardınız. $destination.',
        position: path.last.position,
        meters: 0,
      ),
    );
    return CampusRoute(
      nodeIds: [for (final node in path) node.id],
      edgeIds: [for (final edge in roads) edge.id],
      points: [for (final node in path) node.position],
      meters: meters,
      steps: steps,
    );
  }

  String _turn(LatLng a, LatLng b, LatLng c) {
    final angle =
        (_distance.bearing(b, c) - _distance.bearing(a, b) + 180) % 360 - 180;
    if (angle.abs() < 25) return 'Düz devam edin. ';
    if (angle.abs() > 155) return 'Geri dönün. ';
    return angle > 0 ? 'Sağa dönün. ' : 'Sola dönün. ';
  }

  @override
  String nearestNodeId(LatLng position) {
    var nearest = _nodes.values.first;
    var best = double.infinity;
    for (final node in _nodes.values) {
      final meters = _distance(position, node.position);
      if (meters < best) {
        best = meters;
        nearest = node;
      }
    }
    return nearest.id;
  }

  @override
  String? nearestEdgeId(LatLng position, {double maxMeters = 30}) {
    String? nearest;
    var best = double.infinity;
    for (final edge in _edges.values) {
      final a = _nodes[edge.from]!.position;
      final b = _nodes[edge.to]!.position;
      final meters = _distance(position, _projection(position, a, b));
      if (meters <= maxMeters && meters < best) {
        best = meters;
        nearest = edge.id;
      }
    }
    return nearest;
  }

  // Kampüs ölçeğinde boylamı enleme göre düzeltip izdüşümü uçlarla sınırla.
  LatLng _projection(LatLng p, LatLng a, LatLng b) {
    final scale = math.cos(a.latitudeInRad);
    final dx = (b.longitude - a.longitude) * scale;
    final dy = b.latitude - a.latitude;
    final lengthSquared = dx * dx + dy * dy;
    if (lengthSquared == 0) return a;
    final x = (p.longitude - a.longitude) * scale;
    final y = p.latitude - a.latitude;
    final t = ((x * dx + y * dy) / lengthSquared).clamp(0.0, 1.0);
    return LatLng(
      a.latitude + t * dy,
      a.longitude + t * (b.longitude - a.longitude),
    );
  }

  @override
  Report? findDuplicate({
    required ReportType type,
    required LatLng position,
    required List<Report> reports,
    required DateTime now,
    double radiusMeters = 30,
  }) {
    Report? nearest;
    var best = double.infinity;
    for (final report in reports) {
      if (report.type != type || !report.isActiveAt(now)) continue;
      final meters = _distance(position, report.position);
      if (meters <= radiusMeters && meters < best) {
        nearest = report;
        best = meters;
      }
    }
    return nearest;
  }
}
