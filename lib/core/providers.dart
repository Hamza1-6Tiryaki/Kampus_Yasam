import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';

import '../config/app_config.dart';
import '../contracts/contracts.dart';
import '../routing/dijkstra_route_planner.dart';
import '../services/services.dart';
import 'device/device_services.dart';

/// main() içinde [loadInstallId] sonucuyla değiştirilir.
final installIdProvider = Provider<String>(
  (ref) => throw StateError('Kurulum kimliği yüklenmedi.'),
);

/// Puan, menü ve hazır yorumlar örnek olduğu sürece true;
/// mekân kartı bunu açıkça yazar.
const usesSampleContent = true;

/// Sunucusuz çalışırken denenen rol. Sunucu varsa rol hesaptan gelir.
final demoRoleProvider = StateProvider((ref) => UserRole.student);

final accountRoleProvider = Provider<UserRole>((ref) {
  if (ref.watch(authServiceProvider) == null) {
    return ref.watch(demoRoleProvider);
  }
  return ref.watch(accountProvider).valueOrNull?.isStaff ?? false
      ? UserRole.staff
      : UserRole.student;
});

/// Sunum Modu'nda seçilen sabit nokta; null ise gerçek GPS.
final demoWaypointProvider = StateProvider<DemoWaypoint?>((ref) => null);

final sessionProvider = Provider<SessionService>((ref) {
  final session = SessionServiceImpl(
    userId: ref.watch(installIdProvider),
    // Hesap değişince oturum yenilenir; sunucusuz denemede yerel ihbarlar
    // kaybolmasın diye yalnızca rol değişir.
    role: ref.watch(authServiceProvider) == null
        ? ref.read(accountRoleProvider)
        : ref.watch(accountRoleProvider),
  );
  ref.listen(accountRoleProvider, (_, role) => session.setRole(role));
  ref.onDispose(session.dispose);
  return session;
});

/// Supabase ayarlıysa main() içinde verilir; null ise ihbar ve yorumlar yalnızca
/// bu telefonda kalır.
final liveBackendProvider = Provider<LiveBackend?>((ref) => null);

/// Supabase ayarlıysa main() içinde verilir; null ise giriş ekranı yoktur.
final authServiceProvider = Provider<AuthService?>((ref) => null);

/// Oturum yoksa null, misafirse e-postasız hesap.
final accountProvider = StreamProvider<Account?>(
  (ref) =>
      ref.watch(authServiceProvider)?.watchAccount() ?? const Stream.empty(),
);

/// Sunucuya ulaşılamıyorsa false. Supabase ayarlı değilse hiç değer vermez.
final connectedProvider = StreamProvider<bool>(
  (ref) =>
      ref.watch(liveBackendProvider)?.watchConnected() ?? const Stream.empty(),
);

/// İnternetsiz verilen ihbarların beklediği yer.
final reportOutboxProvider = Provider<ReportOutbox>((ref) {
  final outbox = ReportOutbox(getApplicationSupportDirectory);
  ref.onDispose(outbox.dispose);
  return outbox;
});

/// Gönderilmeyi bekleyen ihbar sayısı.
final queuedReportCountProvider = StreamProvider<int>((ref) {
  ref.watch(accountProvider);
  final backend = ref.watch(liveBackendProvider);
  if (backend == null) return const Stream.empty();
  return ref.watch(reportOutboxProvider).watchCount(() => backend.userId);
});

/// Bekleyen ihbarların sonucu.
final outboxResultProvider = StreamProvider<String>((ref) {
  final repository = ref.watch(reportRepositoryProvider);
  return repository is LiveReportRepository
      ? repository.watchOutboxResults()
      : const Stream.empty();
});

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  if (ref.watch(liveBackendProvider) case final backend?) {
    final repository = LiveReportRepository(
      backend,
      outbox: ref.watch(reportOutboxProvider),
      media: ref.watch(mediaServiceProvider),
    );
    ref.onDispose(repository.dispose);
    return repository;
  }
  final repository = CampusReportRepository(
    session: ref.watch(sessionProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

final placeRepositoryProvider = Provider<PlaceRepository>((ref) {
  final local = CampusPlaceRepository(session: ref.watch(sessionProvider));
  unawaited(local.loadFromAssetBundle());
  ref.onDispose(local.dispose);
  if (ref.watch(liveBackendProvider) case final backend?) {
    final repository = LivePlaceRepository(local, backend);
    ref.onDispose(repository.dispose);
    return repository;
  }
  return local;
});

/// Kamera ve cihaz içi filtre; hiçbir şey göndermez.
final photoFilterProvider = Provider<PhotoCapture>(
  (ref) => MlPhotoCapture(
    captureLivePhoto: captureLivePhoto,
    labelImage: labelImageOnDevice,
  ),
);

final mediaServiceProvider = Provider<MediaService>(
  (ref) => CloudinaryMediaService(compressor: compressPhoto),
);

final photoCaptureProvider = Provider<PhotoCapture>(
  (ref) => UploadingPhotoCapture(
    ref.watch(photoFilterProvider),
    ref.watch(mediaServiceProvider),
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

/// Harita karosu yokken çizilen zemin.
final campusBaseProvider = FutureProvider<CampusBase>((ref) async {
  final text = await rootBundle.loadString(AppConfig.campusBaseAsset);
  return CampusBase.fromJson(jsonDecode(text) as Map<String, dynamic>);
});

final busNetworkProvider = FutureProvider<BusNetwork>((ref) async {
  final text = await rootBundle.loadString(AppConfig.busLinesAsset);
  return BusNetwork.fromJson(jsonDecode(text) as Map<String, dynamic>);
});

final ringNetworkProvider = FutureProvider<BusNetwork>((ref) async {
  final text = await rootBundle.loadString(AppConfig.ringLinesAsset);
  return BusNetwork.fromJson(jsonDecode(text) as Map<String, dynamic>);
});

/// Güzergâhı haritada açık olan hat.
final selectedBusLineProvider = StateProvider<BusLine?>((ref) => null);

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
  final waypoint = ref.watch(demoWaypointProvider);
  final (graph, planner, position, reports) = await (
    ref.watch(campusGraphProvider.future),
    ref.watch(routePlannerProvider.future),
    ref.watch(positionProvider.future),
    ref.watch(reportsProvider.future),
  ).wait;
  // Aynı binada birden çok mekân olabilir; seçilen sunum noktası kendi
  // kapısından başlar.
  final fromNodeId = graph.nodes.any((n) => n.id == waypoint?.nodeId)
      ? waypoint!.nodeId
      : planner.nearestNodeId(position);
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
