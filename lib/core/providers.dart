import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../contracts/contracts.dart';
import 'fakes/fake_services.dart';

/// Şimdilik sahte servisler. Kişi 3'ün gerçek uygulamaları hazır olunca
/// yalnızca bu dosya değişir; ekranlar değişmez.
final fakeBackendProvider = Provider((ref) => FakeBackend());

/// Sunum için rol; gerçek yetki sunucuda denetlenmelidir.
final demoRoleProvider = StateProvider((ref) => UserRole.student);

final sessionProvider = Provider<SessionService>(
  (ref) => FakeSessionService('bu-telefon', ref.watch(demoRoleProvider)),
);

final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => FakeReportRepository(
    ref.watch(fakeBackendProvider),
    ref.watch(sessionProvider).userId,
    role: ref.watch(demoRoleProvider),
  ),
);

final placeRepositoryProvider = Provider<PlaceRepository>(
  (ref) => FakePlaceRepository(ref.watch(fakeBackendProvider)),
);

final photoCaptureProvider = Provider<PhotoCapture>(
  (ref) => const FakePhotoCapture(),
);

final voiceGuideProvider = Provider<VoiceGuide>((ref) => FakeVoiceGuide());

final locationSourceProvider = Provider<LocationSource>(
  (ref) => const FakeLocationSource(LatLng(39.9000, 41.2400)),
);

final campusGraphProvider = FutureProvider<CampusGraph>((ref) async {
  final text = await rootBundle.loadString('assets/data/campus_graph.json');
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

final positionProvider = StreamProvider<LatLng>(
  (ref) => ref.watch(locationSourceProvider).watchPosition(),
);

final visibleLayersProvider = StateProvider<Set<MapLayer>>(
  (ref) => MapLayer.values.toSet(),
);

final routeOptionsProvider = StateProvider((ref) => const RouteOptions());

/// Seçili hedef; null ise rota yok.
final destinationProvider = StateProvider<Place?>((ref) => null);
