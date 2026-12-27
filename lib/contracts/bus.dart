import 'package:latlong2/latlong.dart';

/// Şehir içi otobüs durağı. [id] durağın üzerindeki resmî numaradır.
class BusStop {
  const BusStop({required this.id, required this.name, required this.position});

  final String id;
  final String name;
  final LatLng position;
}

class BusLine {
  const BusLine({
    required this.code,
    required this.name,
    required this.stopIds,
    this.path = const [],
    this.departures = const [],
    this.note,
  });

  final String code;
  final String name;

  /// Geçiş sırasıyla duraklar.
  final List<String> stopIds;

  /// Duraklar arasında izlenen yol.
  final List<LatLng> path;

  /// Kalkış saatleri; bilinmiyorsa boş.
  final List<String> departures;

  /// Bilginin kaynağı ve sınırı; kullanıcıya gösterilir.
  final String? note;
}

/// assets/data/bus_lines.json (tool/otobus_hatlari.py) ve ring_lines.json
/// (tool/ring_hatti.py) karşılığı.
class BusNetwork {
  BusNetwork({required List<BusStop> stops, required this.lines})
    : stops = {for (final stop in stops) stop.id: stop};

  factory BusNetwork.fromJson(Map<String, dynamic> json) => BusNetwork(
    stops: [
      for (final s in json['stops'] as List? ?? const [])
        BusStop(
          id: (s as Map)['id'] as String,
          name: s['name'] as String,
          position: LatLng(
            (s['lat'] as num).toDouble(),
            (s['lng'] as num).toDouble(),
          ),
        ),
    ],
    lines: [
      for (final l in json['lines'] as List? ?? const [])
        BusLine(
          code: (l as Map)['code'] as String,
          name: l['name'] as String,
          stopIds: (l['stops'] as List).cast<String>(),
          departures: (l['departures'] as List? ?? const []).cast<String>(),
          note: l['note'] as String?,
          path: [
            for (var i = 0; i + 1 < (l['path'] as List).length; i += 2)
              LatLng(
                ((l['path'] as List)[i] as num).toDouble(),
                ((l['path'] as List)[i + 1] as num).toDouble(),
              ),
          ],
        ),
    ],
  );

  final Map<String, BusStop> stops;
  final List<BusLine> lines;

  late final Map<String, List<BusLine>> _linesByStop = () {
    final result = <String, List<BusLine>>{};
    for (final line in lines) {
      for (final id in line.stopIds.toSet()) {
        (result[id] ??= []).add(line);
      }
    }
    return result;
  }();

  List<BusLine> linesAt(String stopId) => _linesByStop[stopId] ?? const [];
}
