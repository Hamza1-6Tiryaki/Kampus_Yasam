import 'package:latlong2/latlong.dart';

/// assets/data/campus_graph.json karşılığı. Veri, OpenStreetMap'ten
/// tool/kampus_haritasi.py ile üretilir.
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
    this.ramp = false,
    this.kind,
    this.name,
    this.points = const [],
  });

  factory GraphEdge.fromJson(Map<String, dynamic> json) => GraphEdge(
    id: json['id'] as String,
    from: json['from'] as String,
    to: json['to'] as String,
    meters: (json['meters'] as num).toDouble(),
    exposure: (json['exposure'] as num).toDouble(),
    stairs: json['stairs'] as bool? ?? false,
    ramp: json['ramp'] as bool? ?? false,
    kind: json['kind'] as String?,
    name: json['name'] as String?,
    points: [
      for (final p in json['points'] as List? ?? const [])
        LatLng(((p as List)[0] as num).toDouble(), (p[1] as num).toDouble()),
    ],
  );

  final String id;
  final String from;
  final String to;
  final double meters;

  /// Rüzgâra açıklık: 0 kapalı geçit, 1 tamamen açık alan.
  final double exposure;
  final bool stairs;
  final bool ramp;

  /// walkway (ayrı yaya yolu), sidewalk (kaldırımı doğrulanmış sokak), street,
  /// stairs ya da access.
  final String? kind;

  /// [from] mekânını yola bağlar; yalnızca rotanın başında ya da sonunda
  /// kullanılır ki yol binanın içinden geçmesin.
  bool get isAccess => kind == 'access';

  /// Cadde ya da sokak adı.
  final String? name;

  /// [from] ile [to] arasında yolun kıvrıldığı noktalar.
  final List<LatLng> points;
}

/// assets/data/campus_base.json: karo yokken çizilen bina, yol ve yeşil alanlar.
class CampusBase {
  const CampusBase({
    this.buildings = const [],
    this.roads = const [],
    this.paths = const [],
    this.greens = const [],
  });

  factory CampusBase.fromJson(Map<String, dynamic> json) {
    List<List<LatLng>> shapes(String key) => [
      for (final shape in json[key] as List? ?? const [])
        [
          for (var i = 0; i + 1 < (shape as List).length; i += 2)
            LatLng(
              (shape[i] as num).toDouble(),
              (shape[i + 1] as num).toDouble(),
            ),
        ],
    ];
    return CampusBase(
      buildings: shapes('buildings'),
      roads: shapes('roads'),
      paths: shapes('paths'),
      greens: shapes('greens'),
    );
  }

  final List<List<LatLng>> buildings;
  final List<List<LatLng>> roads;
  final List<List<LatLng>> paths;
  final List<List<LatLng>> greens;
}
