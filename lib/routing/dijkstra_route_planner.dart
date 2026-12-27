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
            points: _line(_edges[id]!, _edges[id]!.from),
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
    if (hazard == null) return null;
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
        if (edge.isAccess && edge.from == id && id != fromNodeId) continue;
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
    final points = [
      if (roads.isEmpty) path.first.position,
      for (var i = 0; i < roads.length; i++)
        ..._line(roads[i], path[i].id).skip(i == 0 ? 0 : 1),
    ];
    return CampusRoute(
      nodeIds: [for (final node in path) node.id],
      edgeIds: [for (final edge in roads) edge.id],
      points: points,
      meters: roads.fold(0, (sum, edge) => sum + edge.meters),
      steps: _steps(path, roads),
    );
  }

  /// Yolun [fromId] ucundan başlayan çizgisi.
  List<LatLng> _line(GraphEdge edge, String fromId) {
    final line = [
      // Kapı bağlantısı, binanın o cephesinden başlar.
      if (!edge.isAccess) _nodes[edge.from]!.position,
      ...edge.points,
      _nodes[edge.to]!.position,
    ];
    return edge.from == fromId ? line : line.reversed.toList();
  }

  /// Düz devam eden aynı yolun parçaları tek adımda anlatılır.
  List<RouteStep> _steps(List<GraphNode> path, List<GraphEdge> roads) {
    // Kavşaktaki birkaç metrelik geçişler ayrı adım olmaz.
    const tooShort = 8;
    final steps = <RouteStep>[];
    var turn = '';
    var start = path.first.position;
    var meters = 0.0;
    GraphEdge? road;
    LatLng? before;

    void close(GraphNode end) {
      if (road == null) return;
      steps.add(
        RouteStep(
          instruction:
              '$turn${_via(road, end)}${meters.round()} metre ilerleyin.',
          position: start,
          meters: meters,
        ),
      );
    }

    for (var i = 0; i < roads.length; i++) {
      final edge = roads[i];
      final line = _line(edge, path[i].id);
      final corner = path[i].position;
      final angle = before == null
          ? 0.0
          : _angle(before, corner, _pointAt(line, 12));
      final sameRoad =
          road != null &&
          edge.kind != null &&
          edge.kind == road.kind &&
          edge.name == road.name &&
          angle.abs() < 35;
      final crossing =
          road != null &&
          (edge.isAccess || edge.kind != null && edge.meters < tooShort);
      if (road != null && (sameRoad || crossing || road.isAccess)) {
        meters += edge.meters;
        if (road.isAccess) {
          road = edge; // Anlatım kapıdan sonraki yolla başlar.
        } else if (crossing && !sameRoad) {
          continue;
        }
      } else {
        close(path[i]);
        turn = road == null ? '' : _turn(angle);
        start = corner;
        meters = edge.meters;
        road = edge;
      }
      before = _pointAt(line.reversed.toList(), 12);
    }
    close(path.last);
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
    return steps;
  }

  String _via(GraphEdge road, GraphNode end) {
    final toward = end.name?.trim() ?? '';
    if (toward.isNotEmpty) return '$toward yönünde ';
    if (road.name case final name?) return '$name üzerinden ';
    return switch (road.kind) {
      'walkway' => 'Yaya yolundan ',
      'sidewalk' => 'Kaldırımdan ',
      'stairs' => 'Merdivenden ',
      'street' => 'Yol kenarından ',
      _ => '',
    };
  }

  /// [line] üzerinde baştan yaklaşık [meters] uzaktaki nokta.
  LatLng _pointAt(List<LatLng> line, double meters) {
    var left = meters;
    for (var i = 1; i < line.length; i++) {
      left -= _distance(line[i - 1], line[i]);
      if (left <= 0) return line[i];
    }
    return line.last;
  }

  double _angle(LatLng a, LatLng b, LatLng c) =>
      (_distance.bearing(b, c) - _distance.bearing(a, b) + 180) % 360 - 180;

  String _turn(double angle) {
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
      // Kapı önündeki ihbar, önünden geçen yola yazılır.
      if (edge.isAccess) continue;
      final line = _line(edge, edge.from);
      for (var i = 1; i < line.length; i++) {
        final meters = _distance(
          position,
          _projection(position, line[i - 1], line[i]),
        );
        if (meters <= maxMeters && meters < best) {
          best = meters;
          nearest = edge.id;
        }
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
