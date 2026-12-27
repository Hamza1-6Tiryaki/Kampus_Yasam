import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../contracts/contracts.dart';
import '../core/providers.dart';
import 'map_tiles.dart';

class CampusMap extends ConsumerStatefulWidget {
  const CampusMap({
    super.key,
    required this.style,
    required this.layers,
    required this.onPlaceTap,
    required this.onReportTap,
    required this.onLongPress,
  });

  final MapStyle style;
  final Set<MapLayer> layers;
  final ValueChanged<Place> onPlaceTap;
  final ValueChanged<Report> onReportTap;
  final ValueChanged<LatLng> onLongPress;

  @override
  ConsumerState<CampusMap> createState() => _CampusMapState();
}

class _CampusMapState extends ConsumerState<CampusMap> {
  final _controller = MapController();
  String? _framedDestinationId;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Yeni hedef seçilince rotayı ekrana sığdırır; sonraki rota değişikliklerinde
  /// kullanıcının kaydırdığı harita oynatılmaz.
  void _frameRoute(RouteResult? result) {
    final destinationId = ref.read(destinationProvider)?.id;
    if (destinationId == null) {
      _framedDestinationId = null;
      return;
    }
    if (result == null || _framedDestinationId == destinationId) return;
    final points = [
      ...?result.route?.points,
      for (final blocker in result.blockers) ...blocker.points,
    ];
    if (points.isEmpty) return;
    _framedDestinationId = destinationId;
    // Rota paneli açılıp harita küçüldükten sonra ölçülmeli. Harita, boyut
    // değişikliğini kare bitince eski yakınlıkla duyurur; ondan önce
    // yaklaşılırsa yeni karolar iptal edilir ve zemin bulanık kalır.
    WidgetsBinding.instance.endOfFrame.then((_) {
      if (!mounted || ref.read(destinationProvider)?.id != destinationId) {
        return;
      }
      _controller.fitCamera(
        CameraFit.coordinates(
          coordinates: points,
          // Üstte arama ve katman düğmeleri, sağ altta ihbar düğmesi var.
          padding: const EdgeInsets.fromLTRB(40, 170, 40, 90),
          maxZoom: 18,
        ),
      );
    });
  }

  /// Binalar altta çizilir; rota açıkken yolu örtmesinler diye hedef dışındaki
  /// binalar gizlenir.
  List<Place> _visiblePlaces(List<Place>? places) {
    final destinationId = ref.watch(destinationProvider)?.id;
    bool isPlainBuilding(Place p) =>
        p.category == PlaceCategory.building && p.id != destinationId;
    final all = places ?? const <Place>[];
    return [
      if (destinationId == null) ...all.where(isPlainBuilding),
      ...all.where((p) => !isPlainBuilding(p)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(routeResultProvider, (_, next) {
      if (!next.isLoading) _frameRoute(next.valueOrNull);
    });
    final graph = ref.watch(campusGraphProvider);
    return graph.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Harita yüklenemedi.')),
      data: _buildMap,
    );
  }

  Widget _buildMap(CampusGraph data) {
    final CampusMap(:style, :layers, :onPlaceTap, :onReportTap, :onLongPress) =
        widget;
    final points = {for (final node in data.nodes) node.id: node.position};
    if (points.isEmpty ||
        points.length != data.nodes.length ||
        points.values.any((p) => !p.isValid) ||
        data.edges.any(
          (e) => !points.containsKey(e.from) || !points.containsKey(e.to),
        )) {
      return const Center(child: Text('Harita verisi geçersiz.'));
    }
    final tiles = ref.watch(tilesEnabledProvider);
    // Karolar yolları zaten gösterir; kendi zeminimiz yalnızca onlar yokken.
    final showBase =
        !tiles || ref.watch(connectedProvider).valueOrNull == false;
    final base = showBase
        ? ref.watch(campusBaseProvider).valueOrNull ?? const CampusBase()
        : const CampusBase();
    final named = [
      for (final node in data.nodes)
        if (node.name != null) node.position,
    ];
    final places = ref.watch(placesProvider);
    final reports = ref.watch(reportsProvider);
    final user = ref.watch(positionProvider);
    final result = layers.contains(MapLayer.route)
        ? ref.watch(routeResultProvider)
        : null;
    final route = result?.valueOrNull?.route;
    final previous = layers.contains(MapLayer.route)
        ? ref.watch(previousRouteProvider)
        : null;
    final blockers = result?.valueOrNull?.blockers ?? const <RouteBlocker>[];
    final size = style.markerSize;

    Marker marker(LatLng point, Widget child, VoidCallback? onTap) => Marker(
      point: point,
      width: size.width,
      height: size.height,
      child: onTap == null
          ? IgnorePointer(child: child)
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: child,
            ),
    );

    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        backgroundColor: style.backgroundColor,
        initialCameraFit: CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(
            named.length > 1 ? named : points.values.toList(),
          ),
          padding: const EdgeInsets.all(48),
          maxZoom: 18,
        ),
        onLongPress: (_, point) => onLongPress(point),
      ),
      children: [
        if (showBase) ...[
          PolygonLayer(
            polygons: [
              for (final shape in base.greens)
                Polygon(points: shape, color: style.greenColor),
            ],
          ),
          PolylineLayer(
            polylines: [
              for (final line in base.roads)
                Polyline(
                  points: line,
                  color: style.roadColor,
                  strokeWidth: 7,
                  borderColor: style.pathColor.withValues(alpha: 0.35),
                  borderStrokeWidth: 1,
                ),
              for (final line in base.paths)
                Polyline(points: line, color: style.pathColor, strokeWidth: 2),
              if (base.roads.isEmpty)
                for (final edge in data.edges)
                  Polyline(
                    points: [
                      points[edge.from]!,
                      ...edge.points,
                      points[edge.to]!,
                    ],
                    color: style.pathColor,
                    strokeWidth: 3,
                  ),
            ],
          ),
          PolygonLayer(
            polygons: [
              for (final shape in base.buildings)
                Polygon(
                  points: shape,
                  color: style.buildingColor,
                  borderColor: style.pathColor,
                  borderStrokeWidth: 0.5,
                ),
            ],
          ),
        ],
        if (tiles)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.kampusyasam.kampus_yasam',
            tileProvider: ref.watch(tileProviderProvider),
            panBuffer: 0,
            // Bağlantı gelince, ekrandan çıkıp dönen eksik karo yeniden denenir.
            evictErrorTileStrategy: EvictErrorTileStrategy.notVisible,
          ),
        PolylineLayer(
          key: const ValueKey('rota'),
          polylines: [
            if (previous != null && previous.points.length > 1)
              Polyline(
                points: previous.points,
                color: style.previousRouteColor,
                strokeWidth: style.routeWidth,
                borderColor: style.backgroundColor,
                borderStrokeWidth: 2,
                pattern: StrokePattern.dashed(segments: const [14, 10]),
              ),
            for (final blocker in blockers)
              Polyline(
                points: blocker.points,
                color: style.blockedColor,
                strokeWidth: style.routeWidth,
              ),
            if (route != null && route.points.length > 1)
              Polyline(
                points: route.points,
                color: style.routeColor,
                strokeWidth: style.routeWidth,
                borderColor: style.backgroundColor,
                borderStrokeWidth: 2,
              ),
          ],
        ),
        MarkerLayer(
          markers: [
            for (final place in _visiblePlaces(places.valueOrNull))
              if (layers.contains(
                place.category == PlaceCategory.ringStop
                    ? MapLayer.ring
                    : MapLayer.places,
              ))
                marker(
                  place.position,
                  style.placeMarker(context, place),
                  () => onPlaceTap(place),
                ),
            for (final blocker in blockers)
              if (blocker.kind == BlockerKind.stairs)
                marker(
                  LatLngBounds.fromPoints(blocker.points).simpleCenter,
                  style.stairsMarker(context),
                  null,
                ),
            if (user.valueOrNull case final position?)
              marker(position, style.userMarker(context), null),
            for (final report in reports.valueOrNull ?? const <Report>[])
              if (layers.contains(
                report.type == ReportType.ringSighting
                    ? MapLayer.ring
                    : MapLayer.hazards,
              ))
                marker(
                  report.position,
                  style.reportMarker(context, report),
                  () => onReportTap(report),
                ),
          ],
        ),
        if (places.hasError || reports.hasError)
          const _Notice('Bazı harita bilgileri yüklenemedi.')
        else if (user.hasError)
          const _Notice('Konumun alınamıyor. Konumu açıp izin ver.'),
        const SafeArea(
          child: Align(
            alignment: Alignment.bottomRight,
            child: ColoredBox(
              color: Colors.white,
              child: Text(
                '© OpenStreetMap katkıcıları',
                style: TextStyle(color: Colors.black, fontSize: 12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.bottomLeft,
      child: Padding(
        // Altta OpenStreetMap atfı, sağda ihbar düğmesi var.
        padding: const EdgeInsets.fromLTRB(12, 0, 0, 36),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 170),
          child: Semantics(
            liveRegion: true,
            child: Material(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(message),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
