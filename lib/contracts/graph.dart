import 'package:latlong2/latlong.dart';

/// assets/data/campus_graph.json karşılığı. Veri Kişi 4'e aittir.
/// Bağlantı ve koordinat denetimi rota motorunun işidir (Codex).
class CampusGraph {
  const CampusGraph({required this.nodes, required this.edges});

  factory CampusGraph.fromJson(Map<String, dynamic> json) => CampusGraph(
    nodes: [
      for (final n in json['nodes'] as List)
        GraphNode.fromJson(n as Map<String, dynamic>),
    ],
    edges: [
      for (final e in json['edges'] as List)
        GraphEdge.fromJson(e as Map<String, dynamic>),
    ],
  );

  final List<GraphNode> nodes;
  final List<GraphEdge> edges;
}

class GraphNode {
  const GraphNode({required this.id, required this.position, this.name});

  factory GraphNode.fromJson(Map<String, dynamic> json) => GraphNode(
    id: json['id'] as String,
    name: json['name'] as String?,
    position: LatLng(
      (json['lat'] as num).toDouble(),
      (json['lng'] as num).toDouble(),
    ),
  );

  final String id;
  final String? name;
  final LatLng position;
}

/// İki yönde de yürünebilen yol parçası.
class GraphEdge {
  const GraphEdge({
    required this.id,
    required this.from,
    required this.to,
    required this.meters,
    required this.exposure,
    required this.stairs,
    required this.ramp,
  });

  factory GraphEdge.fromJson(Map<String, dynamic> json) => GraphEdge(
    id: json['id'] as String,
    from: json['from'] as String,
    to: json['to'] as String,
    meters: (json['meters'] as num).toDouble(),
    exposure: (json['exposure'] as num).toDouble(),
    stairs: json['stairs'] as bool? ?? false,
    ramp: json['ramp'] as bool? ?? false,
  );

  final String id;
  final String from;
  final String to;
  final double meters;

  /// Rüzgâra açıklık: 0 kapalı geçit, 1 tamamen açık alan.
  final double exposure;
  final bool stairs;
  final bool ramp;
}
