import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';
import '../contracts/contracts.dart';
import '../routing/dijkstra_route_planner.dart';
import '../services/services.dart';
import 'device/device_services.dart';

/// main() içinde [loadInstallId] sonucuyla değiştirilir.
final installIdProvider = Provider<String>(
  (ref) => throw StateError('Kurulum kimliği yüklenmedi.'),
);

/// Puan, menü, doluluk tahmini ve hazır yorumlar örnek olduğu sürece true;
/// mekân kartı bunu açıkça yazar.
const usesSampleContent = true;

/// Sunum için rol; gerçek yetki sunucuda denetlenmelidir.
final demoRoleProvider = StateProvider((ref) => UserRole.student);

/// Sunum Modu'nda seçilen sabit nokta; null ise gerçek GPS.
final demoWaypointProvider = StateProvider<DemoWaypoint?>((ref) => null);

final sessionProvider = Provider<SessionService>((ref) {
  final session = SessionServiceImpl(
    userId: ref.watch(installIdProvider),
    role: ref.read(demoRoleProvider),
  );
  ref.listen(demoRoleProvider, (_, role) => session.setRole(role));
  ref.onDispose(session.dispose);
  return session;
});

/// Firebase bilgisi `--dart-define` ile verilmezse yalnızca bu telefonda çalışır.
final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  final store = SharedCampusStore(
    syncAdapter: FirestoreRestSyncAdapter.fromEnvironment(),
  )..startRemotePolling();
  final repository = CampusReportRepository(
    session: ref.watch(sessionProvider),
    store: store,
  );
  ref.onDispose(() {
    repository.dispose();
    store.dispose();
  });
  return repository;
});

final placeRepositoryProvider = Provider<PlaceRepository>((ref) {
  final repository = CampusPlaceRepository(
    session: ref.watch(sessionProvider),
    syncAdapter: FirestoreRestSyncAdapter.fromEnvironment(),
  );
  unawaited(repository.loadFromAssetBundle());
  ref.onDispose(repository.dispose);
  return repository;
});

final photoCaptureProvider = Provider<PhotoCapture>(
  (ref) => UploadingPhotoCapture(
    MlPhotoCapture(
      captureLivePhoto: captureLivePhoto,
      labelImage: labelImageOnDevice,
    ),
    CloudinaryMediaService(compressor: compressPhoto),
  ),
);

final voiceGuideProvider = Provider<VoiceGuide>(
  (ref) => TurkishVoiceGuide(backend: FlutterTtsBackend()),
);

final locationSourceProvider = Provider<LocationSource>((ref) {
  final source = CampusLocationSource(
    realGpsStream: gpsPositions(),
    waitForGps: true,
  );
  ref.onDispose(source.dispose);
  return source;
});

final campusGraphProvider = FutureProvider<CampusGraph>((ref) async {
  final text = await rootBundle.loadString(AppConfig.campusGraphAsset);
  return CampusGraph.fromJson(jsonDecode(text) as Map<String, dynamic>);
});

final reportsProvider = StreamProvider<List<Report>>(
  (ref) => ref.watch(reportRepositoryProvider).watchActive(),
);

final placesProvider = StreamProvider<List<Place>>(
  (ref) => ref.watch(placeRepositoryProvider).watchPlaces(),
);

final reviewsProvider = StreamProvider.family<List<Review>, String>(
  (ref, placeId) => ref.watch(placeRepositoryProvider).watchReviews(placeId),
);

final positionProvider = StreamProvider<LatLng>((ref) {
  final source = ref.watch(locationSourceProvider);
  final waypoint = ref.watch(demoWaypointProvider);
  if (source is CampusLocationSource) source.setSimulatedWaypoint(waypoint);
  return source.watchPosition();
});

final visibleLayersProvider = StateProvider<Set<MapLayer>>(
  (ref) => MapLayer.values.toSet(),
);

final routeOptionsProvider = StateProvider((ref) => const RouteOptions());

/// Seçili hedef; null ise rota yok.
final destinationProvider = StateProvider<Place?>((ref) => null);

final routePlannerProvider = FutureProvider<RoutePlanner>(
  (ref) async =>
      DijkstraRoutePlanner(await ref.watch(campusGraphProvider.future)),
);

/// Hedef yoksa null. Hedef, konum, ihbar ya da seçenek değişince yeniden
/// hesaplanır. Yol bulunamazsa [RouteResult.noSafeRoute] true olur.
final routeResultProvider = FutureProvider<RouteResult?>((ref) async {
  final destination = ref.watch(destinationProvider);
  final toNodeId = destination?.nodeId;
  if (toNodeId == null) return null;
  final options = ref.watch(routeOptionsProvider);
  final (planner, position, reports) = await (
    ref.watch(routePlannerProvider.future),
    ref.watch(positionProvider.future),
    ref.watch(reportsProvider.future),
  ).wait;
  final fromNodeId = planner.nearestNodeId(position);
  final now = DateTime.now().toUtc();
  final route = planner.plan(
    fromNodeId: fromNodeId,
    toNodeId: toNodeId,
    options: options,
    reports: reports,
    now: now,
  );
  if (route != null) return RouteResult(route);
  return RouteResult(
    null,
    blockers: planner.findBlockers(
      fromNodeId: fromNodeId,
      toNodeId: toNodeId,
      options: options,
      reports: reports,
      now: now,
    ),
  );
});

/// Rota değiştiyse karşılaştırma için eski yol. Hedef değişince sıfırlanır.
final previousRouteProvider = StateProvider<CampusRoute?>((ref) {
  ref.watch(destinationProvider);
  return null;
});
