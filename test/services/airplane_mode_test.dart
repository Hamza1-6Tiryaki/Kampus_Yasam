import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/routing/dijkstra_route_planner.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:latlong2/latlong.dart';

class _ToggleableOfflineBackend implements LiveBackend {
  _ToggleableOfflineBackend(this.userId);

  @override
  final String? userId;

  bool online = true;
  final _changes = StreamController<LiveTable>.broadcast();
  final _connected = StreamController<bool>.broadcast();
  final List<Map<String, dynamic>> reports = [];
  final List<Map<String, dynamic>> diningRows = [];

  void setOffline() {
    online = false;
    _connected.add(false);
  }

  @override
  Future<List<Map<String, dynamic>>> fetch(LiveTable table) async {
    if (!online) {
      _connected.add(false);
      throw const SocketException('Uçak modu — internet yok');
    }
    _connected.add(true);
    return switch (table) {
      LiveTable.reports => List<Map<String, dynamic>>.from(reports),
      LiveTable.dining => List<Map<String, dynamic>>.from(diningRows),
      _ => const [],
    };
  }

  @override
  Future<Object?> call(String function, Map<String, Object?> params) async {
    if (!online) {
      _connected.add(false);
      throw const SocketException('Uçak modu — internet yok');
    }
    _connected.add(true);
    if (function == 'mark_dining_attendance') {
      final placeId = params['p_place_id'] as String;
      diningRows.removeWhere((r) => r['place_id'] == placeId);
      diningRows.add({
        'place_id': placeId,
        'attend_count': 4,
        'me_attending': true,
      });
      return 4;
    }
    if (function == 'my_gamification_stats') {
      return {
        'points': 65,
        'hazardReportCount': 1,
        'totalReportCount': 1,
        'confirmVoteCount': 1,
        'placePulseCount': 1,
        'reviewCount': 0,
        'staffResolvedBonusCount': 1,
      };
    }
    return null;
  }

  @override
  Stream<LiveTable> watchChanges() => _changes.stream;

  @override
  Stream<bool> watchConnected() => _connected.stream;

  Future<void> dispose() async {
    await _changes.close();
    await _connected.close();
  }
}

/// Kişi 3 — Uçak modunda (0 internet) tam uçtan uca doğrulama paketi:
/// Rota (Dijkstra), cihaz içi ML filtresi, Türkçe TTS, yerel fotoğraf fallback,
/// önbellekteki ihbar/yemekhane/puan verilerinin korunması.
void main() {
  test(
    'uçak modunda gerçek harita ve Dijkstra rotası (455 m -> 571 m) internetsiz çalışır',
    () {
      final graph = CampusGraph.fromJson(
        jsonDecode(File(AppConfig.campusGraphAsset).readAsStringSync())
            as Map<String, dynamic>,
      );
      final planner = DijkstraRoutePlanner(graph);
      final now = DateTime.utc(2026, 12, 27, 15);
      const options = RouteOptions(warm: true, accessible: true);

      final normal = planner.plan(
        fromNodeId: 'n_merkezi_yemekhane',
        toNodeId: 'n_fuat_sezgin',
        options: options,
        reports: const [],
        now: now,
      );
      expect(normal, isNotNull);
      expect(normal!.meters.round(), 455);
      expect(normal.edgeIds, contains('e_07'));

      final verifiedIce = Report(
        id: 'r-offline-1',
        type: ReportType.ice,
        position: const LatLng(39.8992, 41.2462),
        severity: 5,
        nearestEdgeId: 'e_07',
        createdBy: 'u2',
        createdAt: now,
        expiresAt: now.add(const Duration(hours: 12)),
        confirmCount: 2,
      );
      final rerouted = planner.plan(
        fromNodeId: 'n_merkezi_yemekhane',
        toNodeId: 'n_fuat_sezgin',
        options: options,
        reports: [verifiedIce],
        now: now,
      );
      expect(rerouted, isNotNull);
      expect(rerouted!.edgeIds, isNot(contains('e_07')));
      expect(rerouted.meters.round(), 571);
      expect((rerouted.meters - normal.meters).round(), 116);
    },
  );

  test(
    'uçak modunda ML Kit ön filtresi, Türkçe TTS ve medya fallback 0 ağla çalışır',
    () async {
      final dir = Directory.systemTemp.createTempSync('kampus_airplane_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final img = File('${dir.path}/yol.jpg')
        ..writeAsBytesSync(const [1, 2, 3, 4]);

      // 1. Cihaz içi ML filtresi (troll reddi -> 0 bayt, dış mekân kabulü)
      final trollCapture = MlPhotoCapture(
        captureLivePhoto: () async => img.path,
        labelImage: (_) async => const [
          DetectedImageLabel(label: 'Food', confidence: 0.91),
          DetectedImageLabel(label: 'Cup', confidence: 0.85),
        ],
      );
      final troll = await trollCapture.captureAndCheck();
      expect(troll.check, PhotoCheck.rejected);
      expect(troll.path, isNull);

      final outdoorCapture = MlPhotoCapture(
        captureLivePhoto: () async => img.path,
        labelImage: (_) async => const [
          DetectedImageLabel(label: 'Sky', confidence: 0.88),
          DetectedImageLabel(label: 'Road', confidence: 0.72),
        ],
      );
      final valid = await outdoorCapture.captureAndCheck();
      expect(valid.check, PhotoCheck.accepted);
      expect(valid.path, img.path);

      // 2. Medya servisi internet kesilince çökmeden yerel dosyaya düşer
      final media = SupabaseStorageMediaService(
        userIdOverride: () => 'u1',
        uploadOverride:
            ({
              required bucket,
              required objectPath,
              required bytes,
              required contentType,
            }) async => throw const SocketException('Uçak modu'),
      );
      final uploaded = await media.uploadPhoto(img.path);
      expect(uploaded.isRemote, isFalse);
      expect(uploaded.urlOrLocalPath, img.path);

      // 3. Türkçe sesli rehber çevrimdışı konuşur
      final ttsBackend = MemoryTtsBackend();
      final tts = TurkishVoiceGuide(backend: ttsBackend);
      await tts.speak(
        'Dikkat! Yolunda buzlanma var. Rota değiştirildi, 116 m daha uzun.',
      );
      expect(ttsBackend.language, 'tr-TR');
      expect(ttsBackend.spoken, hasLength(1));
    },
  );

  test(
    'ağ kesilince (uçak modu) önbellekteki ihbar, yemekhane sayacı ve puan akışı çökmez',
    () async {
      final now = DateTime.utc(2026, 12, 27, 15);
      final backend = _ToggleableOfflineBackend('u1');
      addTearDown(backend.dispose);
      backend.reports.add({
        'id': 'r1',
        'type': 'ice',
        'lat': 39.8992,
        'lng': 41.2462,
        'severity': 4,
        'nearest_edge_id': 'e_07',
        'photo_url': null,
        'created_by': 'u2',
        'created_at': now.toIso8601String(),
        'expires_at': now.add(const Duration(hours: 12)).toIso8601String(),
        'confirm_count': 2,
        'dismiss_count': 0,
        'status': 'active',
      });
      backend.diningRows.add({
        'place_id': 'p_merkezi_yemekhane',
        'attend_count': 3,
        'me_attending': false,
      });

      final reportRepo = LiveReportRepository(backend, clock: () => now);
      addTearDown(reportRepo.dispose);

      final seedPlaces = CampusPlaceRepository();
      addTearDown(seedPlaces.dispose);
      seedPlaces.loadFromJsonStrings(
        File(AppConfig.seedPlacesAsset).readAsStringSync(),
        File(AppConfig.seedReviewsAsset).readAsStringSync(),
      );
      final placeRepo = LivePlaceRepository(seedPlaces, backend);
      addTearDown(placeRepo.dispose);

      await pumpEventQueue();
      expect(await reportRepo.watchActive().first, hasLength(1));
      expect(
        await placeRepo.watchDiningAttendance('p_merkezi_yemekhane').first,
        3,
      );

      final liveStats = await GamificationStatsLoader.fetchLive(backend);
      expect(liveStats, isNotNull);
      expect(liveStats!.points, 65);
      expect(liveStats.hasBadge(GamificationService.badgeBuzAvcisi), isTrue);
      expect(liveStats.hasBadge(GamificationService.badgeKisKahramani), isTrue);

      // Uçak moduna geç!
      backend.setOffline();
      await pumpEventQueue();

      // Önbellekteki ihbar ve yemekhane sayısı silinmez.
      expect(await reportRepo.watchActive().first, hasLength(1));
      expect(
        await placeRepo.watchDiningAttendance('p_merkezi_yemekhane').first,
        3,
      );

      // Çevrimdışı gamification yükleyici çökmeden null döner; yerel türetme devralır.
      expect(await GamificationStatsLoader.fetchLive(backend), isNull);
      final localStats = GamificationStatsLoader.deriveLocal(
        userId: 'u2',
        activeReports: await reportRepo.watchActive().first,
      );
      expect(localStats.points, AppConfig.pointsNewReport);
      expect(localStats.hasBadge(GamificationService.badgeBuzAvcisi), isTrue);
    },
  );
}
