import 'package:latlong2/latlong.dart';

import 'bus.dart';
import 'routing.dart';

enum TravelMode { walk, ring, bus }

/// Yaklaşık 4,5 km/sa; kar ve buzda yürüyüş yavaştır.
const walkingMetersPerMinute = 75.0;

/// Yolculuğun yürünen bölümü.
class WalkLeg {
  const WalkLeg({required this.points, required this.meters, this.route});

  final List<LatLng> points;
  final double meters;

  /// Kampüs yol ağı dışındaysa null; o zaman uzaklık kuş uçuşundan tahmindir.
  final CampusRoute? route;

  double get minutes => meters / walkingMetersPerMinute;
}

/// Durağa yürü, bin, in, hedefe yürü. Bekleme süresi bilinmez ve
/// [minutes] içinde yoktur.
class TransitPlan {
  const TransitPlan({
    required this.mode,
    required this.line,
    required this.board,
    required this.alight,
    required this.stopCount,
    required this.ridePoints,
    required this.rideMeters,
    required this.walkTo,
    required this.walkFrom,
  });

  final TravelMode mode;
  final BusLine line;
  final BusStop board;
  final BusStop alight;

  /// Binilen duraktan inilecek durağa kadar geçilen durak sayısı.
  final int stopCount;
  final List<LatLng> ridePoints;
  final double rideMeters;
  final WalkLeg walkTo;
  final WalkLeg walkFrom;

  /// Şehir içi ortalama 20 km/sa ve durak başına yarım dakika.
  double get rideMinutes => rideMeters / (20000 / 60) + stopCount * 0.5;

  double get minutes => walkTo.minutes + rideMinutes + walkFrom.minutes;

  double get walkMeters => walkTo.meters + walkFrom.meters;

  List<LatLng> get points => [
    ...walkTo.points,
    ...ridePoints,
    ...walkFrom.points,
  ];
}
