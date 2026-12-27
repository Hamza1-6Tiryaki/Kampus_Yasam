import 'package:latlong2/latlong.dart';

import 'models.dart';

/// Birlikte açılabilen iki bağımsız seçenek. İkisi de kapalıysa en kısa rota.
class RouteOptions {
  const RouteOptions({this.warm = false, this.accessible = false});

  final bool warm;
  final bool accessible;

  RouteOptions copyWith({bool? warm, bool? accessible}) => RouteOptions(
    warm: warm ?? this.warm,
    accessible: accessible ?? this.accessible,
  );

  @override
  bool operator ==(Object other) =>
      other is RouteOptions &&
      other.warm == warm &&
      other.accessible == accessible;

  @override
  int get hashCode => Object.hash(warm, accessible);
}

class RouteStep {
  const RouteStep({
    required this.instruction,
    required this.position,
    required this.meters,
  });

  /// VoiceGuide'a verilecek Türkçe cümle.
  final String instruction;
  final LatLng position;
  final double meters;
}

class CampusRoute {
  const CampusRoute({
    required this.nodeIds,
    required this.edgeIds,
    required this.points,
    required this.meters,
    required this.steps,
  });

  final List<String> nodeIds;
  final List<String> edgeIds;
  final List<LatLng> points;

  /// Ceza içermeyen gerçek yürüme mesafesi.
  final double meters;
  final List<RouteStep> steps;
}

enum BlockerKind { stairs, ice, icicle }

/// Engelsiz rotada kapalı olan ve hedefe ulaşmayı önleyen yol parçası.
class RouteBlocker {
  const RouteBlocker({
    required this.edgeId,
    required this.kind,
    required this.points,
  });

  final String edgeId;
  final BlockerKind kind;

  /// Yol parçasının geçtiği noktalar.
  final List<LatLng> points;
}

/// Hedef seçiliyken rota hesabının sonucu.
class RouteResult {
  const RouteResult(this.route, {this.blockers = const []});

  /// Seçilen koşullara uygun yol yoksa null.
  final CampusRoute? route;

  /// Yalnızca [noSafeRoute] iken dolabilir. Boşsa iki nokta hiç bağlı değildir.
  final List<RouteBlocker> blockers;

  bool get noSafeRoute => route == null;
}

/// Uygulaması Codex'e aittir (lib/routing/).
///
/// Kenar maliyeti:
/// - temel: meters
/// - warm: meters * (1 + exposure) + en yüksek severity * 250
/// - accessible: merdivenli kenar ve üzerinde tehlike olan rampa kapalıdır
///
/// Yalnızca verified, süresi dolmamış ve affectsRoute olan ihbarlar sayılır.
abstract interface class RoutePlanner {
  /// Uygun yol yoksa null döner; güvensiz bir yol önerilmez.
  CampusRoute? plan({
    required String fromNodeId,
    required String toNodeId,
    required RouteOptions options,
    required List<Report> reports,
    required DateTime now,
  });

  /// En az kapalı parça içeren yoldaki kapalı parçalar; [plan] null dönünce
  /// nedenini göstermek içindir. Engelsiz kapalıysa ya da nokta hiç bağlı
  /// değilse boştur.
  List<RouteBlocker> findBlockers({
    required String fromNodeId,
    required String toNodeId,
    required RouteOptions options,
    required List<Report> reports,
    required DateTime now,
  });

  String nearestNodeId(LatLng position);

  /// Kenar doğru parçasına uzaklıkla bulunur; [maxMeters] dışındaysa null.
  String? nearestEdgeId(LatLng position, {double maxMeters = 30});

  /// 30 m içindeki aynı türden etkin ihbar; varsa kamera yerine
  /// "Hâlâ var mı?" kartı açılır.
  Report? findDuplicate({
    required ReportType type,
    required LatLng position,
    required List<Report> reports,
    required DateTime now,
    double radiusMeters = 30,
  });
}
