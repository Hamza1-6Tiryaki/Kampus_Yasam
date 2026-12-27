import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/routing/dijkstra_route_planner.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:latlong2/latlong.dart';

class _OfflineFailingBackend implements LiveBackend {
  _OfflineFailingBackend({this.initialReports = const []});

  final List<Map<String, dynamic>> initialReports;
  final _changes = StreamController<LiveTable>.broadcast();
  final _connected = StreamController<bool>.broadcast();
  bool offline = false;

  @override
  String? get userId => 'u_offline_demo';

  @override
  Future<List<Map<String, dynamic>>> fetch(LiveTable table) async {
    if (offline) {
      throw const SocketException('Uçak modu: ağ bağlantısı yok');
    }
    return table == LiveTable.reports ? initialReports : const [];
  }

  @override
  Future<Object?> call(String function, Map<String, Object?> params) async {
    if (offline) {
      throw const SocketException('Uçak modu: ağ bağlantısı yok');
    }
    return null;
  }

  @override
  Stream<LiveTable> watchChanges() => _changes.stream;

  @override
  Stream<bool> watchConnected() => _connected.stream;

  void triggerRefresh(LiveTable table) => _changes.add(table);

  Future<void> dispose() async {
    await _changes.close();
    await _connected.close();
  }
}

void main() {
  group('Uçak Modu (Çevrimdışı) Uçtan Uca Doğrulama', () {
    test(
      'gerçek campus_graph.json ile çevrimdışı sıcak+engelsiz rota ve 2 onaylı buzlanma sapması',
      () {
        final raw = File('assets/data/campus_graph.json').readAsStringSync();
        final graph = CampusGraph.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        final planner = DijkstraRoutePlanner(graph);
        final now = DateTime.utc(2026, 2, 14, 12, 0);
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

        // Tek onaylı ihbar (confirmCount: 1) rotayı değiştirmez.
        final singleVoteIce = Report(
          id: 'r_ice_1',
          type: ReportType.ice,
          position: const LatLng(39.8990, 41.2460),
          severity: 5,
          nearestEdgeId: 'e_07',
          createdBy: 'u1',
          createdAt: now.subtract(const Duration(minutes: 5)),
          expiresAt: now.add(const Duration(hours: 6)),
          confirmCount: 1,
        );
        final stillNormal = planner.plan(
          fromNodeId: 'n_merkezi_yemekhane',
          toNodeId: 'n_fuat_sezgin',
          options: options,
          reports: [singleVoteIce],
          now: now,
        );
        expect(stillNormal!.meters.round(), 455);

        // 2 farklı kullanıcının doğruladığı buzlanma rotayı güvenli alternatife çeker.
        final verifiedIce = Report(
          id: 'r_ice_2',
          type: ReportType.ice,
          position: const LatLng(39.8990, 41.2460),
          severity: 5,
          nearestEdgeId: 'e_07',
          createdBy: 'u1',
          createdAt: now.subtract(const Duration(minutes: 5)),
          expiresAt: now.add(const Duration(hours: 6)),
          confirmCount: Report.verifyThreshold,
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
      'çevrimdışı ML Kit ön filtresi troll fotoğrafı reddeder, dış mekânı yerel saklama ile kabul eder',
      () async {
        var uploadAttempted = false;
        final trollCapture = MlPhotoCapture(
          captureLivePhoto: () async => 'selfie_coffee.jpg',
          labelImage: (_) async => const [
            DetectedImageLabel(label: 'Selfie', confidence: 0.92),
            DetectedImageLabel(label: 'Coffee', confidence: 0.87),
          ],
        );
        final rejected = await trollCapture.captureAndCheck();
        expect(rejected.check, PhotoCheck.rejected);
        expect(uploadAttempted, isFalse);

        final tempDir = await Directory.systemTemp.createTemp(
          'kampus_offline_',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final photoFile = File('${tempDir.path}/ice_road.jpg')
          ..writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0xD9]);

        final outdoorCapture = MlPhotoCapture(
          captureLivePhoto: () async => photoFile.path,
          labelImage: (_) async => const [
            DetectedImageLabel(label: 'Ice', confidence: 0.89),
            DetectedImageLabel(label: 'Asphalt', confidence: 0.81),
          ],
        );
        final accepted = await outdoorCapture.captureAndCheck();
        expect(accepted.check, PhotoCheck.accepted);
        expect(accepted.path, photoFile.path);

        final offlineStorage = SupabaseStorageMediaService(
          userIdOverride: () => 'u_offline_demo',
          uploadOverride:
              ({
                required bucket,
                required objectPath,
                required bytes,
                required contentType,
              }) async {
                uploadAttempted = true;
                throw const SocketException('Uçak modu');
              },
        );
        final uploadResult = await offlineStorage.uploadPhoto(accepted.path!);
        expect(uploadAttempted, isTrue);
        expect(uploadResult.isRemote, isFalse);
        expect(uploadResult.urlOrLocalPath, photoFile.path);
      },
    );

    test(
      'çevrimdışı Türkçe TTS rota sapmasını ve uyarısını seslendirir',
      () async {
        final ttsBackend = MemoryTtsBackend();
        final guide = TurkishVoiceGuide(backend: ttsBackend);

        await guide.speakHazardReroute(ReportType.ice, newMeters: 571);
        await guide.speakNoSafeRoute();

        expect(ttsBackend.language, 'tr-TR');
        expect(ttsBackend.spoken.length, 2);
        expect(ttsBackend.spoken.first, contains('buzlanma'));
        expect(ttsBackend.spoken.first, contains('571 metre'));
        expect(
          ttsBackend.spoken.last,
          contains('Uygun güvenli ve engelsiz yol'),
        );
      },
    );

    test(
      'ağ kesilince canlı ihbar deposu önbelleği korur ve puan yükleyici yerel özetle çökmeden devam eder',
      () async {
        final now = DateTime.now().toUtc();
        final backend = _OfflineFailingBackend(
          initialReports: [
            {
              'id': 'r_cached_1',
              'type': 'ice',
              'lat': 39.8990,
              'lng': 41.2460,
              'severity': 4,
              'nearest_edge_id': 'e_07',
              'photo_url': null,
              'created_by': 'u_offline_demo',
              'created_at': now.toIso8601String(),
              'expires_at': now.add(const Duration(hours: 6)).toIso8601String(),
              'confirm_count': 2,
              'dismiss_count': 0,
              'status': 'active',
            },
          ],
        );
        addTearDown(backend.dispose);

        final repo = LiveReportRepository(backend);
        addTearDown(repo.dispose);

        final first = await repo.watchActive().first;
        expect(first.map((r) => r.id), ['r_cached_1']);

        // Uçak moduna geç: yenileme hatası önbellekteki ihbarı silmez.
        backend.offline = true;
        backend.triggerRefresh(LiveTable.reports);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final afterOffline = await repo.watchActive().first;
        expect(afterOffline.map((r) => r.id), ['r_cached_1']);

        // Canlı puan RPC'si uçak modunda çökmeden null döner; yerel özet çalışır.
        expect(await GamificationStatsLoader.fetchLive(backend), isNull);
        final localStats = GamificationStatsLoader.deriveLocal(
          userId: 'u_offline_demo',
          reports: afterOffline,
        );
        expect(localStats.points, 20);
        expect(localStats.hasBadge(GamificationService.badgeBuzAvcisi), isTrue);
      },
    );
  });
}
