import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';

import '../config/app_config.dart';
import '../contracts/contracts.dart';
import '../routing/dijkstra_route_planner.dart';
import '../routing/transit_planner.dart';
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
  final session = LocalSession(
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
  final local = CampusPlaceRepository();
  unawaited(local.loadFromAssetBundle());
  ref.onDispose(local.dispose);
  if (ref.watch(liveBackendProvider) case final backend?) {
    final repository = LivePlaceRepository(local, backend);
    ref.onDispose(repository.dispose);
    return repository;
  }
  return local;
});

final _localCommunityProvider = Provider<LocalCommunity>((ref) {
  final local = LocalCommunity(
    isStaff: () => ref.read(accountRoleProvider) == UserRole.staff,
  );
  ref.onDispose(local.dispose);
  return local;
});

final eventRepositoryProvider = Provider<EventRepository>((ref) {
  final backend = ref.watch(liveBackendProvider);
  if (backend == null) return ref.watch(_localCommunityProvider);
  // "Kaldır" düğmesi önceki hesabın etkinliklerinde kalmasın.
  ref.watch(accountProvider);
  final repository = LiveEventRepository(
    backend,
    // Afişteki yazılar okunsun diye ihbar fotoğrafından büyük.
    media: SupabaseStorageMediaService(
      compressor: compressPhoto,
      maxDimensionPx: 1280,
      quality: 80,
      timeout: const Duration(seconds: 25),
    ),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

final requestRepositoryProvider = Provider<RequestRepository>((ref) {
  final backend = ref.watch(liveBackendProvider);
  if (backend == null) return ref.watch(_localCommunityProvider);
  // Hesap değişince öncekinin başvuruları telefonda kalmasın.
  ref.watch(accountProvider);
  final repository = LiveRequestRepository(backend);
  ref.onDispose(repository.dispose);
  return repository;
});

final _localLostCardsProvider = Provider<LocalLostCardRepository>((ref) {
  final local = LocalLostCardRepository();
  ref.onDispose(local.dispose);
  return local;
});

final lostCardRepositoryProvider = Provider<LostCardRepository>((ref) {
  final backend = ref.watch(liveBackendProvider);
  if (backend == null) return ref.watch(_localLostCardsProvider);
  // Hesap değişince öncekinin aradığı ad ve gördüğü yer telefonda kalmasın.
  ref.watch(accountProvider);
  final repository = LiveLostCardRepository(backend);
  ref.onDispose(repository.dispose);
  return repository;
});

final lostCardsProvider = StreamProvider<List<LostCard>>(
  (ref) => ref.watch(lostCardRepositoryProvider).watchCards(),
);

/// Kullanıcının aradığı ad; arama yoksa null.
final searchedCardNameProvider = StreamProvider<String?>(
  (ref) => ref.watch(lostCardRepositoryProvider).watchSearchedName(),
);

/// Yönetim paneli yalnızca sunucuyla çalışır; yoksa null.
final adminRepositoryProvider = Provider<AdminRepository?>((ref) {
  final backend = ref.watch(liveBackendProvider);
  return backend == null ? null : LiveAdminRepository(backend);
});

final isAdminProvider = FutureProvider<bool>((ref) async {
  ref.watch(accountProvider);
  try {
    return await ref.watch(adminRepositoryProvider)?.isAdmin() ?? false;
  } catch (_) {
    return false;
  }
});

final adminOverviewProvider = FutureProvider.autoDispose<AdminOverview>(
  (ref) => ref.watch(adminRepositoryProvider)!.loadOverview(),
);

/// Yöneticinin yayındaki duyurusu; yoksa null.
final announcementProvider = StreamProvider<Announcement?>((ref) {
  final backend = ref.watch(liveBackendProvider);
  if (backend == null) return Stream.value(null);
  final list = LiveList(
    backend,
    LiveTable.announcement,
    (row) => Announcement(id: row['id'] as String, text: row['text'] as String),
  );
  ref.onDispose(list.dispose);
  return list.watch().map((rows) => rows.firstOrNull);
});

/// Etkinlik görseli galeriden seçilir; ihbar fotoğrafı gibi canlı çekim
/// istenmez.
final eventImagePickerProvider = Provider<Future<String?> Function()>(
  (ref) => pickGalleryImage,
);

final eventsProvider = StreamProvider<List<CampusEvent>>(
  (ref) => ref.watch(eventRepositoryProvider).watchEvents(),
);

final requestsProvider = StreamProvider<List<CampusRequest>>(
  (ref) => ref.watch(requestRepositoryProvider).watchRequests(),
);

/// Kamera ve cihaz içi filtre; hiçbir şey göndermez.
final photoFilterProvider = Provider<PhotoCapture>(
  (ref) => MlPhotoCapture(
    captureLivePhoto: captureLivePhoto,
    labelImage: labelImageOnDevice,
  ),
);

final mediaServiceProvider = Provider<MediaService>(
  (ref) => SupabaseStorageMediaService(compressor: compressPhoto),
);

final photoCaptureProvider = Provider<PhotoCapture>(
  (ref) => UploadingPhotoCapture(
    ref.watch(photoFilterProvider),
    ref.watch(mediaServiceProvider),
  ),
);

final voiceGuideProvider = Provider<VoiceGuide>(
  (ref) => TurkishVoiceGuide(FlutterTtsBackend()),
);

final locationSourceProvider = Provider<LocationSource>((ref) {
  final source = CampusLocationSource(gpsPositions());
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

/// AtaAsistan; ilk açılışta yüklenir, internetsiz çalışır.
final assistantProvider = FutureProvider<Assistant>((ref) async {
  final (model, facts, courses) = await (
    rootBundle.loadString(AppConfig.assistantModelAsset),
    rootBundle.loadString(AppConfig.assistantKnowledgeAsset),
    rootBundle.load(AppConfig.coursesAsset),
  ).wait;
  final knowledge = AssistantKnowledge.fromJson(
    jsonDecode(facts) as Map<String, dynamic>,
  );
  return Assistant(
    AssistantModel.fromJson(jsonDecode(model) as Map<String, dynamic>),
    knowledge,
    courses: CourseAdvisor(
      await compute(_parseCourses, Uint8List.sublistView(courses)),
      knowledge,
    ),
  );
});

/// Binlerce ders var; arayüz takılmasın diye ayrı iş parçacığında açılır.
CourseCatalog _parseCourses(Uint8List bytes) => CourseCatalog.fromJson(
  jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>,
);

/// Asistanda seçilen bölüm; uygulama kapanınca unutulur.
final studyProgramProvider = StateProvider<String?>((ref) => null);

/// Güzergâhı haritada açık olan hat.
final selectedBusLineProvider = StateProvider<BusLine?>((ref) => null);

/// Etkinlikler sayfasından "Haritada göster" denen etkinlik. Aynı etkinliğe
/// yeniden dokununca harita yine oraya gitsin diye eşitliği tanımlı değildir.
class ShownEvent {
  ShownEvent(this.event, this.place);

  final CampusEvent event;
  final Place place;
}

final shownEventProvider = StateProvider<ShownEvent?>((ref) => null);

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

/// Hedefe nasıl gidileceği; hedef değişince yürümeye döner.
final travelModeProvider = StateProvider<TravelMode>((ref) {
  ref.watch(destinationProvider);
  return TravelMode.walk;
});

final _transitPlannersProvider = FutureProvider<List<TransitPlanner>>(
  (ref) async => [
    TransitPlanner(
      await ref.watch(ringNetworkProvider.future),
      TravelMode.ring,
    ),
    TransitPlanner(await ref.watch(busNetworkProvider.future), TravelMode.bus),
  ],
);

/// Hedefe ring ve otobüsle yolculuklar. Yürünen bölümler, Sıcak ve Engelsiz
/// seçeneklerine ve onaylı tehlikelere uyar.
final transitPlansProvider = FutureProvider<Map<TravelMode, TransitPlan>>((
  ref,
) async {
  final destination = ref.watch(destinationProvider);
  final toNodeId = destination?.nodeId;
  if (destination == null || toNodeId == null) return const {};
  final options = ref.watch(routeOptionsProvider);
  final waypoint = ref.watch(demoWaypointProvider);
  final (transit, graph, planner, position, reports) = await (
    ref.watch(_transitPlannersProvider.future),
    ref.watch(campusGraphProvider.future),
    ref.watch(routePlannerProvider.future),
    ref.watch(positionProvider.future),
    ref.watch(reportsProvider.future),
  ).wait;
  final now = DateTime.now().toUtc();
  // Kampüs yol ağının dışındaki uçta yürüyüş kabaca tahmin edilir.
  const reach = 150.0;
  final nodes = {for (final n in graph.nodes) n.id: n};

  WalkLeg? walk((LatLng, String) from, (LatLng, String) to) {
    const distance = Distance(roundResult: false);
    final gapFrom = distance(from.$1, nodes[from.$2]!.position);
    final toNode = nodes[to.$2];
    if (toNode == null) return TransitPlanner.estimateWalk(from.$1, to.$1);
    final gapTo = distance(to.$1, toNode.position);
    if (gapFrom > reach || gapTo > reach) {
      return TransitPlanner.estimateWalk(from.$1, to.$1);
    }
    final route = planner.plan(
      fromNodeId: from.$2,
      toNodeId: to.$2,
      options: options,
      reports: reports,
      now: now,
    );
    if (route == null) return null;
    return WalkLeg(points: route.points, meters: route.meters, route: route);
  }

  final start = (
    position,
    nodes.containsKey(waypoint?.nodeId)
        ? waypoint!.nodeId
        : planner.nearestNodeId(position),
  );
  final end = (destination.position, toNodeId);
  (LatLng, String) at(BusStop stop) =>
      (stop.position, planner.nearestNodeId(stop.position));
  final direct =
      walk(start, end) ??
      TransitPlanner.estimateWalk(position, destination.position);
  final result = <TravelMode, TransitPlan>{};
  for (final network in transit) {
    final plan = network.plan(
      from: position,
      to: destination.position,
      directWalkMeters: direct.meters,
      walk: (from, to) =>
          walk(from == null ? start : at(from), to == null ? end : at(to)),
    );
    if (plan != null) result[network.mode] = plan;
  }
  return result;
});
