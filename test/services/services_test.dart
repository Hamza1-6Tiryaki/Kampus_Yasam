import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/routing/dijkstra_route_planner.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:latlong2/latlong.dart';

String _readProjectAsset(String relativePath) {
  final direct = File(relativePath);
  if (direct.existsSync()) {
    return direct.readAsStringSync();
  }
  final parent = File('../$relativePath');
  if (parent.existsSync()) {
    return parent.readAsStringSync();
  }
  throw StateError('Asset dosyası bulunamadı: $relativePath');
}

Report _makeReport({
  required String id,
  required ReportType type,
  required LatLng position,
  required DateTime createdAt,
  DateTime? expiresAt,
  int severity = 4,
  String createdBy = 'ogrenci_1',
  String? nearestEdgeId,
  int confirmCount = 1,
  int dismissCount = 0,
  ReportStatus status = ReportStatus.active,
}) {
  return Report(
    id: id,
    type: type,
    position: position,
    severity: severity,
    createdBy: createdBy,
    createdAt: createdAt,
    expiresAt: expiresAt ?? createdAt.add(type.ttl),
    nearestEdgeId: nearestEdgeId,
    confirmCount: confirmCount,
    dismissCount: dismissCount,
    status: status,
  );
}

class _FakeTts implements TtsBackend {
  final calls = <String>[];

  @override
  Future<void> configure({
    required String language,
    required double speechRate,
    required double pitch,
    required double volume,
  }) async => calls.add('ayar $language');

  @override
  Future<void> speak(String text) async => calls.add(text);

  @override
  Future<void> stop() async => calls.add('dur');
}

void main() {
  group('MlLabelFilter & MlPhotoCapture', () {
    test(
      'troll/selfie/iç mekân nesnelerini reddeder ve 0 bayt gönderir',
      () async {
        const trollCases = [
          'Selfie',
          'Coffee',
          'Computer',
          'Mobile phone',
          'Smile',
        ];

        for (final trollLabel in trollCases) {
          final capture = MlPhotoCapture(
            captureLivePhoto: () async => '/tmp/troll_$trollLabel.jpg',
            labelImage: (_) async => [
              DetectedImageLabel(label: trollLabel, confidence: 0.91),
            ],
          );

          final result = await capture.captureAndCheck();
          expect(
            result.check,
            PhotoCheck.rejected,
            reason: '$trollLabel reddedilmeli',
          );
          expect(
            result.path,
            isNull,
            reason: 'Reddedilen görüntü sunucuya gönderilmemeli (0 bayt)',
          );
        }
      },
    );

    test('gerçek kış ve kampüs tehlike etiketlerini kabul eder', () async {
      const hazardCases = ['Ice', 'Icicle', 'Road', 'Sky', 'Stairs', 'Roof'];

      for (final label in hazardCases) {
        final expectedPath = '/tmp/hazard_$label.jpg';
        final capture = MlPhotoCapture(
          captureLivePhoto: () async => expectedPath,
          labelImage: (_) async => [
            DetectedImageLabel(label: label, confidence: 0.88),
          ],
        );

        final result = await capture.captureAndCheck();
        expect(
          result.check,
          PhotoCheck.accepted,
          reason: '$label kabul edilmeli',
        );
        expect(result.path, expectedPath);
        expect(result.labels, contains(label));
      }
    });

    test('arka planda yaya olsa bile güçlü kış tehlikesini kabul eder', () {
      final (check, labels) = MlLabelFilter.evaluate(const [
        DetectedImageLabel(label: 'Ice', confidence: 0.92),
        DetectedImageLabel(label: 'Person', confidence: 0.65),
      ]);
      expect((check, labels.single), (PhotoCheck.accepted, 'Ice'));
    });

    // OPPO A3'te 27.12.2026'da çekilen fotoğraflarda modelin gördükleri.
    for (final (name, expected, labels) in const [
      (
        'karlı yol 1',
        PhotoCheck.accepted,
        {'Sky': 87, 'Beach': 86, 'Sand': 79, 'Monochrome': 78, 'Ice': 38},
      ),
      (
        'karlı yol 2',
        PhotoCheck.accepted,
        {'Beach': 89, 'Sky': 89, 'Monochrome': 88, 'Asphalt': 77, 'Road': 65},
      ),
      (
        'selfie',
        PhotoCheck.rejected,
        {'Hair': 98, 'Cool': 94, 'Glasses': 93, 'Selfie': 92, 'Fun': 86},
      ),
      (
        'telefon',
        PhotoCheck.rejected,
        {'Mobile phone': 62, 'Room': 51, 'Poster': 49, 'Vehicle': 47},
      ),
    ]) {
      test('gerçek fotoğraf: $name', () {
        final outcome = MlLabelFilter.evaluate([
          for (final MapEntry(:key, :value) in labels.entries)
            DetectedImageLabel(label: key, confidence: value / 100),
        ]);
        expect(outcome.$1, expected);
      });
    }

    test('kamera iptalini (null path) temiz şekilde işler', () async {
      var labelerCalled = false;
      final capture = MlPhotoCapture(
        captureLivePhoto: () async => null,
        labelImage: (_) async {
          labelerCalled = true;
          return const [];
        },
      );

      final result = await capture.captureAndCheck();
      expect(result.check, PhotoCheck.cancelled);
      expect(result.path, isNull);
      expect(labelerCalled, isFalse);
    });

    test('boş, zayıf ya da tehlikeden baskın etiketler reddedilir', () {
      for (final labels in const [
        <DetectedImageLabel>[],
        [DetectedImageLabel(label: 'Ice', confidence: 0.3)],
        [
          DetectedImageLabel(label: 'Person', confidence: 0.9),
          DetectedImageLabel(label: 'Ice', confidence: 0.8),
        ],
        [
          DetectedImageLabel(label: 'Ice', confidence: 0.65),
          DetectedImageLabel(label: 'Person', confidence: 0.6),
        ],
      ]) {
        expect(MlLabelFilter.evaluate(labels).$1, PhotoCheck.rejected);
      }
    });
  });

  group('CampusReportRepository', () {
    test(
      'iki telefon senkronizasyonu, 2-kullanıcı eşiği ve oy değiştirme/kapatma',
      () async {
        var now = DateTime.utc(2026, 12, 27, 12, 0);
        final store = SharedCampusStore(clock: () => now);
        final phone1Session = LocalSession(
          userId: 'telefon_1',
          role: UserRole.student,
        );
        final phone2Session = LocalSession(
          userId: 'telefon_2',
          role: UserRole.student,
        );
        final phone1Repo = CampusReportRepository(
          session: phone1Session,
          store: store,
        );
        final phone2Repo = CampusReportRepository(
          session: phone2Session,
          store: store,
        );

        addTearDown(() async {
          await phone1Repo.dispose();
          await phone2Repo.dispose();
          phone1Session.dispose();
          phone2Session.dispose();
          store.dispose();
        });

        final phone1Snapshots = <List<Report>>[];
        final sub = phone1Repo.watchActive().listen(phone1Snapshots.add);
        addTearDown(sub.cancel);

        // Telefon 2 buzlanma ihbarı açar -> confirmCount=1, verified=false
        final reportId = await phone2Repo.submit(
          const ReportDraft(
            type: ReportType.ice,
            position: LatLng(39.899236, 41.246370),
            severity: 5,
            nearestEdgeId: 'e_07',
          ),
        );

        var current = store.reportById(reportId)!;
        expect(current.confirmCount, 1);
        expect(current.dismissCount, 0);
        expect(current.verified, isFalse);
        expect(Report.verifyThreshold, 2);
        await pumpEventQueue();
        expect(phone1Snapshots.last.map((r) => r.id), contains(reportId));

        // Telefon 2 tekrar "Var" dese bile 2'ye çıkmaz (kullanıcı başına tek oy)
        await phone2Repo.vote(reportId, stillThere: true);
        current = store.reportById(reportId)!;
        expect(current.confirmCount, 1);
        expect(current.verified, isFalse);

        // Telefon 1 "Var" oyu verir -> confirmCount=2, verified=true
        await phone1Repo.vote(reportId, stillThere: true);
        current = store.reportById(reportId)!;
        expect(current.confirmCount, 2);
        expect(current.dismissCount, 0);
        expect(current.verified, isTrue);

        // Telefon 1 oyunu "Temizlendi" olarak değiştirir -> confirm=1, dismiss=1
        await phone1Repo.vote(reportId, stillThere: false);
        current = store.reportById(reportId)!;
        expect(current.confirmCount, 1);
        expect(current.dismissCount, 1);
        expect(current.verified, isFalse);
        expect(current.status, ReportStatus.active);

        // Telefon 2 de "Temizlendi" der -> 2 farklı kullanıcı reddi -> kapanır
        await phone2Repo.vote(reportId, stillThere: false);
        current = store.reportById(reportId)!;
        expect(current.confirmCount, 0);
        expect(current.dismissCount, 2);
        expect(current.status, ReportStatus.resolved);
        await pumpEventQueue();
        expect(phone1Snapshots.last, isEmpty);
      },
    );

    test('öğrenci resolve çağıramaz; görevli resolve eder', () async {
      final now = DateTime.utc(2026, 12, 27, 13, 0);
      final store = SharedCampusStore(clock: () => now);
      final studentSession = LocalSession(
        userId: 'ogrenci_a',
        role: UserRole.student,
      );
      final staffSession = LocalSession(
        userId: 'gorevli_b',
        role: UserRole.staff,
      );
      final studentRepo = CampusReportRepository(
        session: studentSession,
        store: store,
      );
      final staffRepo = CampusReportRepository(
        session: staffSession,
        store: store,
      );

      addTearDown(() async {
        await studentRepo.dispose();
        await staffRepo.dispose();
        studentSession.dispose();
        staffSession.dispose();
        store.dispose();
      });

      final reportId = await studentRepo.submit(
        const ReportDraft(
          type: ReportType.icicle,
          position: LatLng(39.900924, 41.243549),
          severity: 5,
        ),
      );

      expect(
        () => studentRepo.resolve(reportId),
        throwsA(isA<NotAllowedException>()),
      );
      expect(store.reportById(reportId)!.status, ReportStatus.active);

      await staffRepo.resolve(reportId);
      expect(store.reportById(reportId)!.status, ReportStatus.resolved);
      expect(await studentRepo.watchActive().first, isEmpty);
    });

    test(
      'TTL süresi dolunca ringSighting 10 dk, doğrulanmayan tehlikeler 4 saatte düşer',
      () async {
        var now = DateTime.utc(2026, 12, 27, 10, 0);
        final store = SharedCampusStore(clock: () => now);
        final session = LocalSession(userId: 'ogrenci_ttl');
        final repo = CampusReportRepository(session: session, store: store);

        addTearDown(() async {
          await repo.dispose();
          session.dispose();
          store.dispose();
        });

        final ringId = await repo.submit(
          const ReportDraft(
            type: ReportType.ringSighting,
            position: LatLng(39.90142, 41.24615),
            severity: 1,
          ),
        );
        final iceId = await repo.submit(
          const ReportDraft(
            type: ReportType.ice,
            position: LatLng(39.901188, 41.245700),
            severity: 4,
          ),
        );
        final icicleId = await repo.submit(
          const ReportDraft(
            type: ReportType.icicle,
            position: LatLng(39.899622, 41.246191),
            severity: 5,
          ),
        );
        final faultId = await repo.submit(
          const ReportDraft(
            type: ReportType.fault,
            position: LatLng(39.89818, 41.24642),
            severity: 2,
          ),
        );

        // 9 dk 59 sn: hepsi etkin
        now = now.add(const Duration(minutes: 9, seconds: 59));
        var activeIds = (await repo.watchActive().first)
            .map((r) => r.id)
            .toSet();
        expect(activeIds, containsAll([ringId, iceId, icicleId, faultId]));

        // 10 dk: ringSighting düşer, diğerleri etkin kalır
        now = now.add(const Duration(seconds: 1));
        activeIds = (await repo.watchActive().first).map((r) => r.id).toSet();
        expect(activeIds, isNot(contains(ringId)));
        expect(activeIds, containsAll([iceId, icicleId, faultId]));

        // 3 saat 59 dk 59 sn: ice, icicle, fault hâlâ etkin
        now = DateTime.utc(2026, 12, 27, 13, 59, 59);
        activeIds = (await repo.watchActive().first).map((r) => r.id).toSet();
        expect(activeIds, containsAll([iceId, icicleId, faultId]));

        // 4 saat: tüm tehlike ve arıza ihbarları da düşer
        now = DateTime.utc(2026, 12, 27, 14, 0, 0);
        expect(await repo.watchActive().first, isEmpty);
      },
    );
  });

  group('CampusPlaceRepository', () {
    test(
      'gerçek seed_places.json (52 mekân) ve seed_reviews.json (14 yorum) yüklenir',
      () async {
        final now = DateTime.utc(2026, 12, 27, 12, 10);
        final repo = CampusPlaceRepository(clock: () => now);
        addTearDown(repo.dispose);

        final placesJson = _readProjectAsset(AppConfig.seedPlacesAsset);
        final reviewsJson = _readProjectAsset(AppConfig.seedReviewsAsset);
        repo.loadFromJsonStrings(placesJson, reviewsJson);

        final places = await repo.watchPlaces().first;
        expect(places, hasLength(52));
        final ids = {for (final p in places) p.id};
        expect(
          ids,
          containsAll([
            'p_fuat_sezgin',
            'p_garaj_okuma',
            'p_merkezi_yemekhane',
            'p_tip_fakultesi',
            'p_iibf',
            'p_hukuk',
            'p_ogrenci_isleri',
            'p_arastirma_hastanesi',
          ]),
        );

        var totalReviews = 0;
        for (final place in places) {
          final reviews = await repo.watchReviews(place.id).first;
          totalReviews += reviews.length;
        }
        expect(totalReviews, 14);
      },
    );

    test(
      'addReview 140 karakter sınırını zorlar, avgRating günceller ve başa ekler',
      () async {
        final now = DateTime.utc(2026, 12, 27, 12, 20);
        final repo = CampusPlaceRepository(clock: () => now);
        addTearDown(repo.dispose);

        repo.loadFromJsonStrings(
          _readProjectAsset(AppConfig.seedPlacesAsset),
          _readProjectAsset(AppConfig.seedReviewsAsset),
        );

        // 141 karakter reddedilir
        final tooLong = 'a' * (ReviewDraft.maxLength + 1);
        expect(
          () => repo.addReview(
            'p_garaj_okuma',
            ReviewDraft(text: tooLong, rating: 5),
          ),
          throwsArgumentError,
        );

        // Boş metin reddedilir
        expect(
          () => repo.addReview(
            'p_garaj_okuma',
            const ReviewDraft(text: '   ', rating: 4),
          ),
          throwsArgumentError,
        );

        // Tam 140 karakter kabul edilir
        final exact140 = 'Prizler boş ve salon çok sakin! '.padRight(
          ReviewDraft.maxLength,
          '.',
        );
        await repo.addReview(
          'p_garaj_okuma',
          ReviewDraft(
            text: exact140,
            rating: 1,
            tags: const ['Sakin', 'Priz Var'],
          ),
        );

        final reviews = await repo.watchReviews('p_garaj_okuma').first;
        expect(reviews, hasLength(4));
        expect(reviews.first.text, exact140);
        expect(reviews.first.rating, 1);

        // Önceki seed yorumları: 5, 5, 4; yeni yorum: 1 -> toplam 15 / 4 = 3.75 -> 3.8
        final garaj = (await repo.watchPlaces().first).firstWhere(
          (p) => p.id == 'p_garaj_okuma',
        );
        expect(garaj.avgRating, 3.8);
      },
    );
  });

  test('puan ve rozetler eldeki ihbarlardan özetlenir', () {
    final at = DateTime.utc(2026, 12, 27);
    Report report(String id, ReportType type, [String by = 'ben']) =>
        _makeReport(
          id: id,
          type: type,
          position: const LatLng(39.9, 41.245),
          createdAt: at,
          createdBy: by,
        );
    final ring = UserGamificationStats.fromReports('ben', [
      report('1', ReportType.ringSighting),
      report('2', ReportType.ice, 'başkası'),
    ]);
    expect(ring.points, 20);
    expect(ring.badges.any((b) => b.unlocked), isFalse);
    final hazards = UserGamificationStats.fromReports('ben', [
      for (final id in ['1', '2', '3']) report(id, ReportType.ice),
    ]);
    expect(hazards.points, 60);
    expect(
      [
        for (final b in hazards.badges)
          if (b.unlocked) b.title,
      ],
      ['Buz Avcısı', 'Kış Kahramanı'],
    );
    const reviewer = UserGamificationStats(reviewCount: 3);
    expect(reviewer.badges[1].unlocked, isTrue);
  });

  test(
    'ses bir kez Türkçe ayarlanır, aynı cümle 3 sn içinde yinelenmez',
    () async {
      var now = DateTime.utc(2026, 12, 27, 12);
      final backend = _FakeTts();
      final guide = TurkishVoiceGuide(backend, clock: () => now);
      Future<void> say(String text, {int after = 0}) {
        now = now.add(Duration(seconds: after));
        return guide.speak(text);
      }

      await say('Sağa dönün.');
      await say('Sağa dönün.', after: 2);
      expect(backend.calls, ['ayar tr-TR', 'Sağa dönün.']);
      await say('Sağa dönün.', after: 1);
      await say('  ');
      await guide.stop();
      await say('Sağa dönün.');
      expect(backend.calls.skip(2), ['Sağa dönün.', 'dur', 'Sağa dönün.']);
    },
  );

  test('Sunum Modu konumu sabitler, kapanınca gerçek GPS döner', () async {
    final gps = StreamController<LatLng>();
    final location = CampusLocationSource(gps.stream);
    addTearDown(location.dispose);
    final positions = <LatLng>[];
    final sub = location.watchPosition().listen(positions.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();
    expect(positions, isEmpty, reason: 'ölçüm gelmeden konum uydurulmaz');

    final waypoint = AppConfig.demoWaypoints.first;
    location.setSimulatedWaypoint(waypoint);
    const realFix = LatLng(39.898068, 41.246658);
    gps.add(realFix);
    await pumpEventQueue();
    expect(positions, [waypoint.position]);
    location.setSimulatedWaypoint(null);
    await pumpEventQueue();
    expect(positions.last, realFix);
  });

  test('Sunum Modu sırasında bozulan GPS, mod kapanınca bildirilir', () async {
    final gps = StreamController<LatLng>();
    final location = CampusLocationSource(gps.stream);
    addTearDown(location.dispose);
    final errors = <Object>[];
    final sub = location.watchPosition().listen((_) {}, onError: errors.add);
    addTearDown(sub.cancel);
    location.setSimulatedWaypoint(AppConfig.demoWaypoints.first);
    gps.addError('izin yok');
    await pumpEventQueue();
    expect(errors, isEmpty);
    location.setSimulatedWaypoint(null);
    await pumpEventQueue();
    expect(errors, ['izin yok']);
  });

  test('yerel oturumda rol değişikliği dinleyene ulaşır', () async {
    final session = LocalSession(userId: 'a');
    final roles = <UserRole>[];
    final sub = session.watchRole().listen(roles.add);
    session
      ..setRole(UserRole.staff)
      ..setRole(UserRole.staff);
    await pumpEventQueue();
    expect(roles, [UserRole.student, UserRole.staff]);
    await sub.cancel();
    session.dispose();
  });

  test('öğrenci ve görevli adresleri birbirine karışmaz', () {
    for (final (email, student, staff) in [
      ('ayse.yilmaz@ogr.atauni.edu.tr', true, false),
      (' Mehmet.Kaya@Atauni.edu.tr ', false, true),
      ('dis@gmail.com', false, false),
      ('x@atauni.edu.tr.kotu.com', false, false),
      ('@ogr.atauni.edu.tr', false, false),
    ]) {
      expect(SupabaseAuthService.isStudentEmail(email), student, reason: email);
      expect(SupabaseAuthService.isStaffEmail(email), staff, reason: email);
    }
  });

  group('Uçtan Uca Sahne Demo Entegrasyonu (Gerçek Grafik)', () {
    test(
      'Fuat Sezgin -> Garaj: 1 kullanıcı rota değiştirmez, 2. onay güvenli alternatife kaydırır, görevli çözerse geri döner',
      () async {
        var now = DateTime.utc(2026, 12, 27, 14, 0, 0);
        final graphJson =
            jsonDecode(_readProjectAsset(AppConfig.campusGraphAsset))
                as Map<String, dynamic>;
        final graph = CampusGraph.fromJson(graphJson);
        expect(graph.nodes.length, greaterThan(500));

        final planner = DijkstraRoutePlanner(graph);
        final store = SharedCampusStore(clock: () => now);

        final phone1Session = LocalSession(
          userId: 'juri_tel1_ogrenci',
          role: UserRole.student,
        );
        final phone2Session = LocalSession(
          userId: 'juri_tel2_ogrenci',
          role: UserRole.student,
        );
        final staffSession = LocalSession(
          userId: 'kampus_gorevlisi_1',
          role: UserRole.staff,
        );

        final phone1Repo = CampusReportRepository(
          session: phone1Session,
          store: store,
        );
        final phone2Repo = CampusReportRepository(
          session: phone2Session,
          store: store,
        );
        final staffRepo = CampusReportRepository(
          session: staffSession,
          store: store,
        );

        addTearDown(() async {
          await phone1Repo.dispose();
          await phone2Repo.dispose();
          await staffRepo.dispose();
          phone1Session.dispose();
          phone2Session.dispose();
          staffSession.dispose();
          store.dispose();
        });

        const options = RouteOptions(warm: true, accessible: true);

        CampusRoute? planNow() => planner.plan(
          fromNodeId: 'n_fuat_sezgin',
          toNodeId: 'n_garaj_okuma',
          options: options,
          reports: store.activeReports(),
          now: now,
        );

        // 1) Başlangıç rotası
        final initialRoute = planNow()!;
        // 2) Telefon 2, yolun ortasındaki uzun parçada buzlanma bildirir
        // Tek kullanıcı (confirmCount == 1) -> rota DEĞİŞMEZ!
        final icy = graph.edges
            .where((e) => initialRoute.edgeIds.contains(e.id))
            .where((e) => !e.isAccess)
            .reduce((a, b) => a.meters > b.meters ? a : b);
        final line = [
          graph.nodes.firstWhere((n) => n.id == icy.from).position,
          ...icy.points,
          graph.nodes.firstWhere((n) => n.id == icy.to).position,
        ];
        final iceSpot = LatLng(
          (line[0].latitude + line[1].latitude) / 2,
          (line[0].longitude + line[1].longitude) / 2,
        );
        final nearestEdge = planner.nearestEdgeId(iceSpot);
        expect(nearestEdge, icy.id);

        final reportId = await phone2Repo.submit(
          ReportDraft(
            type: ReportType.ice,
            position: iceSpot,
            severity: 5,
            nearestEdgeId: nearestEdge,
          ),
        );

        final afterSingleReport = planNow();
        expect(afterSingleReport, isNotNull);
        expect(
          afterSingleReport!.edgeIds,
          initialRoute.edgeIds,
          reason: 'Tek kullanıcının ihbarı rotayı asla değiştirmemeli',
        );

        // 3) Telefon 1 "Hâlâ var" diyerek doğrular -> 2 farklı kullanıcı eşiği aşılır!
        now = now.add(const Duration(seconds: 5));
        await phone1Repo.vote(reportId, stillThere: true);
        expect(store.reportById(reportId)!.verified, isTrue);

        final rerouted = planNow();
        expect(rerouted, isNotNull);
        expect(rerouted!.edgeIds, isNot(contains(icy.id)));

        // 4) Görevli ihbarı çözer -> rota eski kapalı koridora döner + TTS + +30 bonus
        now = now.add(const Duration(seconds: 5));
        await staffRepo.resolve(reportId);

        final restoredRoute = planNow();
        expect(restoredRoute, isNotNull);
        expect(restoredRoute!.edgeIds, initialRoute.edgeIds);
      },
    );

    test(
      'tüm erişilebilir yollar buzla kapandığında güvensiz yol önermez',
      () async {
        final now = DateTime.utc(2026, 12, 27, 14, 30, 0);
        final graphJson =
            jsonDecode(_readProjectAsset(AppConfig.campusGraphAsset))
                as Map<String, dynamic>;
        final graph = CampusGraph.fromJson(graphJson);
        final planner = DijkstraRoutePlanner(graph);

        // Kütüphanenin bütün kapılarının açıldığı yollarda onaylı buzlanma var.
        final doorsteps = {
          for (final e in graph.edges)
            if (e.isAccess && e.from == 'n_fuat_sezgin') e.to,
        };
        final blockedReports = [
          for (final edgeId in [
            for (final e in graph.edges)
              if (!e.isAccess &&
                  (doorsteps.contains(e.from) || doorsteps.contains(e.to)))
                e.id,
          ])
            _makeReport(
              id: 'rep_block_$edgeId',
              type: ReportType.ice,
              position: const LatLng(39.901188, 41.245700),
              createdAt: now.subtract(const Duration(minutes: 5)),
              severity: 5,
              nearestEdgeId: edgeId,
              confirmCount: 2,
            ),
        ];

        final route = planner.plan(
          fromNodeId: 'n_fuat_sezgin',
          toNodeId: 'n_garaj_okuma',
          options: const RouteOptions(warm: true, accessible: true),
          reports: blockedReports,
          now: now,
        );
        expect(route, isNull);
      },
    );
  });
}
