import 'package:flutter/widgets.dart';

import 'community.dart';
import 'models.dart';

/// Haritanın görünümü. Değerleri Antigravity (lib/ui/) üretir,
/// CampusMap (Codex, lib/map/) yalnızca kullanır.
class MapStyle {
  const MapStyle({
    required this.routeColor,
    required this.routeWidth,
    required this.previousRouteColor,
    required this.blockedColor,
    required this.stairsMarker,
    required this.pathColor,
    required this.backgroundColor,
    required this.placeMarker,
    required this.reportMarker,
    required this.userMarker,
    this.eventMarker = _noEventMarker,
    this.markerSize = const Size.square(48),
    this.buildingColor = const Color(0xFFE3D9CF),
    this.roadColor = const Color(0xFFFFFFFF),
    this.greenColor = const Color(0xFFCFE6CC),
    this.busLineColor = const Color(0xFF6D28D9),
    this.ringLineColor = const Color(0xFFBE185D),
    this.pendingColor = const Color(0xFFB45309),
  });

  final Color routeColor;
  final double routeWidth;

  /// Rota değişince kesikli çizilen eski yolun rengi.
  final Color previousRouteColor;

  /// Engelsiz rotayı kapatan yol parçasının rengi.
  final Color blockedColor;

  /// Kapalı merdivenin ortasına konur; buz için ihbar pini zaten vardır.
  final WidgetBuilder stairsMarker;

  /// Çevrimdışı şematik zemindeki yolların rengi.
  final Color pathColor;
  final Color backgroundColor;
  final Widget Function(BuildContext context, Place place) placeMarker;
  final Widget Function(BuildContext context, Report report) reportMarker;
  final WidgetBuilder userMarker;
  final Widget Function(BuildContext context, CampusEvent event) eventMarker;
  final Size markerSize;

  /// Karo yokken çizilen zeminin renkleri.
  final Color buildingColor;
  final Color roadColor;
  final Color greenColor;

  final Color busLineColor;
  final Color ringLineColor;

  /// Onay bekleyen ihbarların toplu balonu.
  final Color pendingColor;

  static Widget _noEventMarker(BuildContext _, CampusEvent _) =>
      const SizedBox.shrink();
}
