import 'package:flutter/widgets.dart';

import 'models.dart';

/// Haritanın görünümü. Değerleri Antigravity (lib/ui/) üretir,
/// CampusMap (Codex, lib/map/) yalnızca kullanır.
class MapStyle {
  const MapStyle({
    required this.routeColor,
    required this.routeWidth,
    required this.previousRouteColor,
    required this.pathColor,
    required this.backgroundColor,
    required this.placeMarker,
    required this.reportMarker,
    required this.userMarker,
    this.markerSize = const Size.square(48),
  });

  final Color routeColor;
  final double routeWidth;

  /// Rota değişince kesikli çizilen eski yolun rengi.
  final Color previousRouteColor;

  /// Çevrimdışı şematik zemindeki yolların rengi.
  final Color pathColor;
  final Color backgroundColor;
  final Widget Function(BuildContext context, Place place) placeMarker;
  final Widget Function(BuildContext context, Report report) reportMarker;
  final WidgetBuilder userMarker;
  final Size markerSize;
}
