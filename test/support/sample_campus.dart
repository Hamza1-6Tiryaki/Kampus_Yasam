import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/fakes/fake_services.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:latlong2/latlong.dart';

final fakeBackendProvider = Provider((ref) => FakeBackend());

CampusGraph loadSampleGraph() => CampusGraph.fromJson(
  jsonDecode(File('test/support/ornek_harita.json').readAsStringSync())
      as Map<String, dynamic>,
);

/// Cihaz servisleri yerine sahteleri, 54 düğümlü harita yerine 4 noktalı örnek.
final sampleOverrides = <Override>[
  sessionProvider.overrideWith(
    (ref) => FakeSessionService('bu-telefon', ref.watch(demoRoleProvider)),
  ),
  reportRepositoryProvider.overrideWith(
    (ref) => FakeReportRepository(
      ref.watch(fakeBackendProvider),
      ref.watch(sessionProvider).userId,
      role: ref.watch(demoRoleProvider),
    ),
  ),
  placeRepositoryProvider.overrideWith(
    (ref) => FakePlaceRepository(ref.watch(fakeBackendProvider)),
  ),
  photoCaptureProvider.overrideWithValue(const FakePhotoCapture()),
  voiceGuideProvider.overrideWith((ref) => FakeVoiceGuide()),
  locationSourceProvider.overrideWithValue(
    const FakeLocationSource(LatLng(39.9000, 41.2400)),
  ),
  campusGraphProvider.overrideWith((ref) async => loadSampleGraph()),
];
