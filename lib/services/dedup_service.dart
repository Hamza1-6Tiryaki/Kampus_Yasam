import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';
import '../contracts/contracts.dart';

/// 30 metre yarıçaplı tekilleştirme kontrolünün eşleşme sonucu.
class DeduplicationMatch {
  const DeduplicationMatch({
    required this.existingReport,
    required this.distanceMeters,
  });

  final Report existingReport;
  final double distanceMeters;
}

/// Aynı konumdaki mükerrer ihbarları 30 metre Haversine yarıçapı ile engeller.
///
/// Yakında aynı türden etkin bir ihbar varsa kullanıcıya canlı kamera açmak
/// yerine mevcut ihbar için "Hâlâ var mı?" doğrulama kartı sunulur.
class DedupService {
  const DedupService();

  static const Distance _haversine = Distance(roundResult: false);

  /// İki koordinat arasındaki kesin Haversine mesafesini metre cinsinden döner.
  double distanceMeters(LatLng a, LatLng b) {
    return _haversine.as(LengthUnit.Meter, a, b);
  }

  /// [position] çevresinde [radiusMeters] (varsayılan 30 m) içinde, [now]
  /// anında etkin ve aynı [type] türünde olan en yakın ihbarı döner.
  ///
  /// Eşleşme yoksa `null` döner; bu durumda yeni ihbar için canlı kamera
  /// akışı başlatılabilir.
  DeduplicationMatch? findNearbyActiveReport({
    required ReportType type,
    required LatLng position,
    required List<Report> activeReports,
    required DateTime now,
    double radiusMeters = AppConfig.deduplicationRadiusMeters,
  }) {
    if (radiusMeters < 0) return null;

    DeduplicationMatch? closest;
    for (final report in activeReports) {
      if (report.type != type || !report.isActiveAt(now)) {
        continue;
      }

      final meters = distanceMeters(position, report.position);
      if (meters <= radiusMeters &&
          (closest == null || meters < closest.distanceMeters)) {
        closest = DeduplicationMatch(
          existingReport: report,
          distanceMeters: meters,
        );
      }
    }

    return closest;
  }
}
