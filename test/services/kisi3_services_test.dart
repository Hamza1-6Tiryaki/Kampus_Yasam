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

void main() {
  group('DedupService', () {
    const service = DedupService();
    final now = DateTime.utc(2026, 12, 27, 12, 0);
    const origin = LatLng(39.901188, 41.245700); // Fuat Sezgin

    test('30m içindeki aynı türden en yakın etkin ihbarı bulur', () {
      // ~11 m kuzeyde ve ~24 m kuzeyde iki buz ihbarı
      final farValid = _makeReport(
        id: 'rep_24m',
        type: ReportType.ice,
        position: const LatLng(39.901404, 41.245700),
        createdAt: now.subtract(const Duration(minutes: 15)),
      );
      final closerValid = _makeReport(
        id: 'rep_11m',
        type: ReportType.ice,
        position: const LatLng(39.901287, 41.245700),
        createdAt: now.subtract(const Duration(minutes: 10)),
      );

      final match = service.findNearbyActiveReport(
        type: ReportType.ice,
        position: origin,
        activeReports: [farValid, closerValid],
        now: now,
      );

      expect(match, isNotNull);
      expect(match!.existingReport.id, 'rep_11m');
      expect(match.distanceMeters, lessThanOrEqualTo(30.0));
      expect(
        match.distanceMeters,
        lessThan(service.distanceMeters(origin, farValid.position)),
      );
    });

    test(
      '30m dışında, farklı türde, çözülmüş veya süresi dolmuşsa null döner',
      () {
        final tooFar = _makeReport(
          id: 'rep_too_far',
          type: ReportType.ice,
          // ~45 m kuzeyde (> 30 m)
          position: const LatLng(39.901593, 41.245700),
          createdAt: now.subtract(const Duration(minutes: 5)),
        );
        final differentType = _makeReport(
          id: 'rep_icicle',
          type: ReportType.icicle,
          position: origin,
          createdAt: now.subtract(const Duration(minutes: 5)),
        );
        final resolved = _makeReport(
          id: 'rep_resolved',
          type: ReportType.ice,
          position: origin,
          createdAt: now.subtract(const Duration(minutes: 5)),
          status: ReportStatus.resolved,
        );
        final expired = _makeReport(
          id: 'rep_expired',
          type: ReportType.ice,
          position: origin,
          createdAt: now.subtract(const Duration(hours: 13)),
        );

        expect(
          service.distanceMeters(origin, tooFar.position),
          greaterThan(AppConfig.deduplicationRadiusMeters),
        );

        final match = service.findNearbyActiveReport(
          type: ReportType.ice,
          position: origin,
          activeReports: [tooFar, differentType, resolved, expired],
          now: now,
        );
        expect(match, isNull);

        final negativeRadius = service.findNearbyActiveReport(
          type: ReportType.ice,
          position: origin,
          activeReports: [
            _makeReport(
              id: 'rep_exact',
              type: ReportType.ice,
              position: origin,
              createdAt: now,
            ),
          ],
          now: now,
          radiusMeters: -1,
        );
        expect(negativeRadius, isNull);
      },
    );
  });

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
          expect(capture.lastInferenceMs, isNotNull);
          expect(capture.lastInferenceMs, greaterThanOrEqualTo(0));
          expect(
            capture.lastOutcome?.rejectionReason,
            MlLabelFilter.invalidImageReason,
          );
          expect(
            capture.lastOutcome?.statusMessage,
            contains('sunucuya veri gönderilmedi'),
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
        expect(capture.lastInferenceMs, isNotNull);
        expect(capture.lastInferenceMs, greaterThanOrEqualTo(0));
        expect(
          capture.lastOutcome?.statusMessage,
          contains("ms'de cihaz içi doğrulandı"),
        );
      }
    });

    test('arka planda yaya olsa bile güçlü kış tehlikesini kabul eder', () {
      final outcome = MlLabelFilter.evaluate(const [
        DetectedImageLabel(label: 'Ice', confidence: 0.92),
        DetectedImageLabel(label: 'Person', confidence: 0.65),
      ], inferenceMs: 38);

      expect(outcome.check, PhotoCheck.accepted);
      expect(outcome.matchedLabels, contains('Ice'));
      expect(outcome.statusMessage, "38 ms'de cihaz içi doğrulandı");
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
        expect(outcome.check, expected);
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
      expect(capture.lastInferenceMs, isNull);
      expect(capture.lastOutcome?.check, PhotoCheck.cancelled);
      expect(
        capture.lastOutcome?.statusMessage,
        'Fotoğraf çekimi iptal edildi.',
      );
    });

    test('boş veya düşük güvenli etiketleri temiz biçimde reddeder', () async {
      final emptyOutcome = MlLabelFilter.evaluate(const []);
      expect(emptyOutcome.check, PhotoCheck.rejected);
      expect(
        emptyOutcome.rejectionReason,
        MlLabelFilter.unrecognizedImageReason,
      );

      final lowConfidenceCapture = MlPhotoCapture(
        captureLivePhoto: () async => '/tmp/blurry.jpg',
        labelImage: (_) async => const [
          DetectedImageLabel(label: 'Ice', confidence: 0.40),
          DetectedImageLabel(label: 'Sky', confidence: 0.54),
        ],
      );

      final result = await lowConfidenceCapture.captureAndCheck();
      expect(result.check, PhotoCheck.rejected);
      expect(result.path, isNull);
      expect(
        lowConfidenceCapture.lastOutcome?.rejectionReason,
        MlLabelFilter.unrecognizedImageReason,
      );
    });
  });

  group('CloudinaryMediaService', () {
    test(
      'Cloudinary yapılandırılmadığında sıkıştırılmış yerel dosyayı Türkçe notla döner',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'kampus_yasam_media_test_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final rawFile = File('${tempDir.path}/raw_ice.jpg')
          ..writeAsBytesSync(List<int>.filled(512, 7));
        final compressedFile = File('${tempDir.path}/compressed_ice.jpg')
          ..writeAsBytesSync(List<int>.filled(128, 3));

        int? receivedMaxDim;
        int? receivedQuality;

        final media = CloudinaryMediaService(
          cloudName: '',
          uploadPreset: '',
          compressor:
              (
                inputPath, {
                required int maxDimensionPx,
                required int quality,
              }) async {
                receivedMaxDim = maxDimensionPx;
                receivedQuality = quality;
                expect(inputPath, rawFile.path);
                return compressedFile.path;
              },
        );

        expect(media.isConfigured, isFalse);

        final result = await media.uploadPhoto(rawFile.path);
        expect(receivedMaxDim, AppConfig.maxPhotoDimensionPx);
        expect(receivedQuality, AppConfig.photoCompressQuality);
        expect(result.isRemote, isFalse);
        expect(result.urlOrLocalPath, compressedFile.path);
        expect(result.byteSize, 128);
        expect(result.fallbackNote, isNotNull);
        expect(result.fallbackNote, contains('Cloudinary'));
      },
    );

    test('yerel dosya eksikse çökmeden güvenli yerel sonuç döner', () async {
      final media = CloudinaryMediaService(cloudName: '', uploadPreset: '');
      final missingPath = '${Directory.systemTemp.path}/olmayan_dosya_xyz.jpg';

      final result = await media.uploadPhoto(missingPath);
      expect(result.isRemote, isFalse);
      expect(result.urlOrLocalPath, missingPath);
      expect(result.byteSize, 0);
      expect(result.fallbackNote, isNotNull);
    });
  });

  group('CampusReportRepository', () {
    test(
      'iki telefon senkronizasyonu, 2-kullanıcı eşiği ve oy değiştirme/kapatma',
      () async {
        var now = DateTime.utc(2026, 12, 27, 12, 0);
        final gamification = GamificationService();
        final store = SharedCampusStore(
          clock: () => now,
          gamification: gamification,
        );
        final phone1Session = SessionServiceImpl(
          userId: 'telefon_1',
          role: UserRole.student,
        );
        final phone2Session = SessionServiceImpl(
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
          gamification.dispose();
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
        expect(
          gamification.statsFor('telefon_2').points,
          AppConfig.pointsNewReport,
        );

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
        expect(
          gamification.statsFor('telefon_1').points,
          AppConfig.pointsConfirmReport,
        );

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

    test(
      'öğrenci resolve çağıramaz; görevli resolve eder ve +30 bonus verir',
      () async {
        final now = DateTime.utc(2026, 12, 27, 13, 0);
        final gamification = GamificationService();
        final store = SharedCampusStore(
          clock: () => now,
          gamification: gamification,
        );
        final studentSession = SessionServiceImpl(
          userId: 'ogrenci_a',
          role: UserRole.student,
        );
        final staffSession = SessionServiceImpl(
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
          gamification.dispose();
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

        // İhbarı açan öğrenci: +20 yeni ihbar + +30 görevli çözüm bonusu = 50
        final creatorStats = gamification.statsFor('ogrenci_a');
        expect(
          creatorStats.points,
          AppConfig.pointsNewReport + AppConfig.pointsStaffResolvedBonus,
        );
        expect(creatorStats.staffResolvedBonusCount, 1);
        expect(
          creatorStats.hasBadge(GamificationService.badgeKisKahramani),
          isTrue,
        );
      },
    );

    test(
      'TTL süresi dolunca ringSighting 10 dk, tehlikeler 12 saatte düşer',
      () async {
        var now = DateTime.utc(2026, 12, 27, 10, 0);
        final store = SharedCampusStore(clock: () => now);
        final session = SessionServiceImpl(userId: 'ogrenci_ttl');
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

        // 11 saat 59 dk 59 sn: ice, icicle, fault hâlâ etkin
        now = DateTime.utc(2026, 12, 27, 21, 59, 59);
        activeIds = (await repo.watchActive().first).map((r) => r.id).toSet();
        expect(activeIds, containsAll([iceId, icicleId, faultId]));

        // 12 saat: tüm tehlike ve arıza ihbarları da düşer
        now = DateTime.utc(2026, 12, 27, 22, 0, 0);
        expect(await repo.watchActive().first, isEmpty);

        store.purgeExpired();
        expect(store.reportById(iceId), isNull);
      },
    );

    test('resetDemoReports tüm demo ihbarlarını temizler', () async {
      final store = SharedCampusStore(
        clock: () => DateTime.utc(2026, 12, 27, 12, 0),
      );
      final session = SessionServiceImpl(userId: 'demo_1');
      final repo = CampusReportRepository(session: session, store: store);

      addTearDown(() async {
        await repo.dispose();
        session.dispose();
        store.dispose();
      });

      await repo.submit(
        const ReportDraft(
          type: ReportType.ice,
          position: LatLng(39.901188, 41.245700),
          severity: 4,
        ),
      );
      expect(await repo.watchActive().first, hasLength(1));

      repo.resetDemoReports();
      expect(await repo.watchActive().first, isEmpty);
    });
  });

  group('CampusPlaceRepository', () {
    test(
      'gerçek seed_places.json (37 mekân) ve seed_reviews.json (19 yorum) yüklenir',
      () async {
        final now = DateTime.utc(2026, 12, 27, 12, 10);
        final repo = CampusPlaceRepository(clock: () => now);
        addTearDown(repo.dispose);

        final placesJson = _readProjectAsset(AppConfig.seedPlacesAsset);
        final reviewsJson = _readProjectAsset(AppConfig.seedReviewsAsset);
        repo.loadFromJsonStrings(placesJson, reviewsJson);

        final places = await repo.watchPlaces().first;
        expect(places, hasLength(37));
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
        expect(totalReviews, 19);

        final fuatSezgin = places.firstWhere((p) => p.id == 'p_fuat_sezgin');
        expect(fuatSezgin.pulse?.occupancyPercent, 95);
        expect(fuatSezgin.pulse?.hasFreeOutlets, isFalse);

        final garaj = places.firstWhere((p) => p.id == 'p_garaj_okuma');
        expect(garaj.pulse?.occupancyPercent, 30);
        expect(garaj.pulse?.hasFreeOutlets, isTrue);
      },
    );

    test(
      'submitPulse anlık durumu günceller ve 45 dk sonra bayat nabzı düşürür',
      () async {
        var now = DateTime.utc(2026, 12, 27, 12, 0);
        final gamification = GamificationService();
        final session = SessionServiceImpl(userId: 'nabiz_ogrenci');
        final repo = CampusPlaceRepository(
          session: session,
          clock: () => now,
          gamification: gamification,
        );
        addTearDown(() {
          repo.dispose();
          session.dispose();
          gamification.dispose();
        });

        repo.loadFromJsonStrings(
          _readProjectAsset(AppConfig.seedPlacesAsset),
          _readProjectAsset(AppConfig.seedReviewsAsset),
        );

        await repo.submitPulse(
          'p_garaj_okuma',
          PlacePulse(
            updatedAt: now,
            occupancyPercent: 25,
            hasFreeOutlets: true,
            isQuiet: true,
          ),
        );

        expect(
          gamification.statsFor('nabiz_ogrenci').points,
          AppConfig.pointsPlacePulse,
        );

        // 44 dk sonra hâlâ taze
        now = now.add(const Duration(minutes: 44));
        var garaj = (await repo.watchPlaces().first).firstWhere(
          (p) => p.id == 'p_garaj_okuma',
        );
        expect(garaj.pulse, isNotNull);
        expect(garaj.pulse!.occupancyPercent, 25);

        // 45 dk (PlacePulse.ttl) dolduğunda bayat nabız null döner
        now = now.add(const Duration(minutes: 1));
        garaj = (await repo.watchPlaces().first).firstWhere(
          (p) => p.id == 'p_garaj_okuma',
        );
        expect(garaj.pulse, isNull);
      },
    );

    test(
      'addReview 140 karakter sınırını zorlar, avgRating günceller ve başa ekler',
      () async {
        final now = DateTime.utc(2026, 12, 27, 12, 20);
        final gamification = GamificationService();
        final session = SessionServiceImpl(userId: 'yorum_ogrenci');
        final repo = CampusPlaceRepository(
          session: session,
          clock: () => now,
          gamification: gamification,
        );
        addTearDown(() {
          repo.dispose();
          session.dispose();
          gamification.dispose();
        });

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
        expect(
          gamification.statsFor('yorum_ogrenci').points,
          AppConfig.pointsNewReview,
        );
      },
    );

    test(
      'markDiningAttendance yemekhane israf önleme sayacını artırır ve gün içi tekilleştirir',
      () async {
        var now = DateTime.utc(2026, 12, 27, 11, 30);
        final session = SessionServiceImpl(userId: 'ogrenci_1');
        final repo = CampusPlaceRepository(session: session, clock: () => now);
        addTearDown(() {
          repo.dispose();
          session.dispose();
        });

        repo.loadFromJsonStrings(
          _readProjectAsset(AppConfig.seedPlacesAsset),
          _readProjectAsset(AppConfig.seedReviewsAsset),
        );

        expect(repo.diningAttendanceCount('p_merkezi_yemekhane'), 0);

        final c1 = await repo.markDiningAttendance('p_merkezi_yemekhane');
        expect(c1, 1);
        expect(repo.hasMarkedDiningAttendance('p_merkezi_yemekhane'), isTrue);

        // Aynı kullanıcı aynı gün tekrar basarsa sayı artmaz
        final c1Repeat = await repo.markDiningAttendance('p_merkezi_yemekhane');
        expect(c1Repeat, 1);

        // İkinci farklı öğrenci eklenir
        final c2 = await repo.markDiningAttendance(
          'p_merkezi_yemekhane',
          userId: 'ogrenci_2',
        );
        expect(c2, 2);

        // Ertesi UTC gününde sayaç sıfırlanır
        now = DateTime.utc(2026, 12, 28, 9, 0);
        expect(repo.diningAttendanceCount('p_merkezi_yemekhane'), 0);
      },
    );
  });

  group('GamificationService', () {
    test(
      'AppConfig sabitlerine göre puanları toplar ve 3 temel rozeti açar',
      () async {
        final service = GamificationService();
        addTearDown(service.dispose);
        const uid = 'ogrenci_rozet';

        final history = <UserGamificationStats>[];
        final sub = service.watchStats(uid).listen(history.add);
        addTearDown(sub.cancel);

        expect(service.statsFor(uid).points, 0);
        expect(service.statsFor(uid).unlockedBadgeIds, isEmpty);

        // Ring bildirimi +20 puan verir ama buz_avcisi rozetini açmaz
        service.recordNewReport(uid, type: ReportType.ringSighting);
        expect(service.statsFor(uid).points, AppConfig.pointsNewReport);
        expect(
          service.statsFor(uid).hasBadge(GamificationService.badgeBuzAvcisi),
          isFalse,
        );

        // Buzlanma ihbarı: +20 -> toplam 40, buz_avcisi açılır
        service.recordNewReport(uid, type: ReportType.ice);
        expect(service.statsFor(uid).points, 40);
        expect(
          service.statsFor(uid).hasBadge(GamificationService.badgeBuzAvcisi),
          isTrue,
        );
        expect(
          service.statsFor(uid).hasBadge(GamificationService.badgeKisKahramani),
          isFalse,
        );

        // Doğrulama oyu (+5) + 2 nabız (+20) + 1 yorum (+15) -> +40, toplam 80
        service.recordConfirmVote(uid);
        service.recordPlacePulse(uid);
        service.recordPlacePulse(uid);
        expect(
          service
              .statsFor(uid)
              .hasBadge(GamificationService.badgeKampusRehberi),
          isFalse,
        );
        service.recordReview(uid);

        // Görevli çözüm bonusu (+30) -> toplam 110
        service.recordStaffResolvedBonus(uid);

        final finalStats = service.statsFor(uid);
        final expectedPoints =
            AppConfig.pointsNewReport * 2 +
            AppConfig.pointsConfirmReport +
            AppConfig.pointsPlacePulse * 2 +
            AppConfig.pointsNewReview +
            AppConfig.pointsStaffResolvedBonus;

        expect(finalStats.points, expectedPoints);
        expect(finalStats.points, 110);
        expect(
          finalStats.unlockedBadgeIds,
          containsAll([
            GamificationService.badgeBuzAvcisi,
            GamificationService.badgeKampusRehberi,
            GamificationService.badgeKisKahramani,
          ]),
        );
        await pumpEventQueue();
        expect(finalStats.badges.every((b) => b.unlocked), isTrue);
        expect(history.length, greaterThanOrEqualTo(7));
        expect(history.first.points, 0);
        expect(history.last.points, 110);
      },
    );
  });

  group('TurkishVoiceGuide', () {
    test(
      'ilk speak çağrısında tr-TR yapılandırır, 3 sn içi tekrarı engeller',
      () async {
        var now = DateTime.utc(2026, 12, 27, 12, 0, 0);
        final backend = MemoryTtsBackend();
        final guide = TurkishVoiceGuide(backend: backend, clock: () => now);

        expect(backend.configureCount, 0);

        await guide.speak('Sağa dönün ve kapalı geçitten ilerleyin.');
        expect(backend.configureCount, 1);
        expect(backend.language, 'tr-TR');
        expect(backend.speechRate, TurkishVoiceGuide.defaultSpeechRate);
        expect(backend.pitch, TurkishVoiceGuide.defaultPitch);
        expect(backend.volume, TurkishVoiceGuide.defaultVolume);
        expect(backend.spoken, ['Sağa dönün ve kapalı geçitten ilerleyin.']);

        // 2 sn sonra aynı cümle -> tekilleştirilir
        now = now.add(const Duration(seconds: 2));
        await guide.speak('Sağa dönün ve kapalı geçitten ilerleyin.');
        expect(backend.spoken, hasLength(1));

        // 3 sn dolunca aynı cümle yeniden seslendirilir; configure tekrar çağrılmaz
        now = now.add(const Duration(seconds: 1));
        await guide.speak('Sağa dönün ve kapalı geçitten ilerleyin.');
        expect(backend.spoken, hasLength(2));
        expect(backend.configureCount, 1);
      },
    );

    test(
      'speakHazardReroute, speakNoSafeRoute ve speakHazardResolved Türkçe formatlar',
      () async {
        var now = DateTime.utc(2026, 12, 27, 12, 5, 0);
        final backend = MemoryTtsBackend();
        final guide = TurkishVoiceGuide(backend: backend, clock: () => now);

        await guide.speakHazardReroute(ReportType.ice, newMeters: 615.3);
        expect(
          backend.spoken.last,
          'Dikkat! Önünüzdeki yolda buzlanma bildirildi. '
          'Güvenli alternatif rotaya yönlendiriliyorsunuz. '
          'Yeni mesafe 615 metre.',
        );

        await guide.speakNoSafeRoute();
        expect(
          backend.spoken.last,
          'Uygun güvenli ve engelsiz yol bulunamadı. Lütfen dikkatli olun.',
        );

        await guide.speakHazardResolved();
        expect(
          backend.spoken.last,
          'Önünüzdeki tehlike kampüs görevlisi tarafından çözüldü. Rota güncellendi.',
        );

        await guide.setEnabled(false);
        expect(backend.stopCount, 1);
        await guide.speak('Sessiz modda okunmamalı');
        expect(backend.spoken, hasLength(3));
      },
    );
  });

  group('CampusLocationSource & SessionServiceImpl', () {
    test(
      'geofence gerçek Atatürk Üniversitesi koordinatlarını kabul, dışını reddeder',
      () {
        final location = CampusLocationSource();
        addTearDown(location.dispose);

        final fuatSezgin = AppConfig.demoWaypoints.firstWhere(
          (w) => w.id == 'wp_fuat_sezgin',
        );
        final kyk = AppConfig.demoWaypoints.firstWhere((w) => w.id == 'wp_kyk');
        final garaj = AppConfig.demoWaypoints.firstWhere(
          (w) => w.id == 'wp_garaj',
        );

        expect(location.validateGeofence(fuatSezgin.position).allowed, isTrue);
        expect(location.validateGeofence(kyk.position).allowed, isTrue);
        expect(location.validateGeofence(garaj.position).allowed, isTrue);

        // Erzurum kampüs sınırları dışı (İstanbul / uzak koordinat)
        const outsideCampus = LatLng(41.0082, 28.9784);
        final check = location.validateGeofence(outsideCampus);
        expect(check.allowed, isFalse);
        expect(check.message, isNotNull);
        expect(check.message, contains('Atatürk Üniversitesi'));
      },
    );

    test(
      'Sunum Modu (setSimulatedWaypoint) anında ışınlar ve modu açıp kapatır',
      () async {
        final realGps = StreamController<LatLng>.broadcast();
        final location = CampusLocationSource(
          initialPosition: AppConfig.campusCenter,
          realGpsStream: realGps.stream,
        );
        addTearDown(() async {
          await location.dispose();
          await realGps.close();
        });

        final positions = <LatLng>[];
        final sub = location.watchPosition().listen(positions.add);
        addTearDown(sub.cancel);
        await pumpEventQueue();

        expect(location.isPresentationMode, isFalse);
        expect(positions.first, AppConfig.campusCenter);

        final fuatSezgin = AppConfig.demoWaypoints.firstWhere(
          (w) => w.id == 'wp_fuat_sezgin',
        );
        location.setSimulatedWaypoint(fuatSezgin);
        await pumpEventQueue();

        expect(location.isPresentationMode, isTrue);
        expect(location.activeWaypoint?.id, 'wp_fuat_sezgin');
        expect(location.currentPosition, fuatSezgin.position);
        expect(positions.last, fuatSezgin.position);

        // Sunum Modu açıkken gerçek GPS yayını konumu ezmez
        const realFix = LatLng(39.898068, 41.246658);
        realGps.add(realFix);
        await pumpEventQueue();
        expect(location.currentPosition, fuatSezgin.position);

        // Sunum Modu kapatılınca gerçek GPS konumuna döner
        location.setSimulatedWaypoint(null);
        await pumpEventQueue();
        expect(location.isPresentationMode, isFalse);
        expect(location.currentPosition, realFix);
        expect(positions.last, realFix);
      },
    );

    test(
      'SessionServiceImpl atauni e-postalarını doğrular, dış alanları reddeder, demo ve görevli modunu destekler',
      () async {
        final session = SessionServiceImpl();
        addTearDown(session.dispose);

        final roles = <UserRole>[];
        final sub = session.watchRole().listen(roles.add);
        addTearDown(sub.cancel);

        expect(
          SessionServiceImpl.isValidAtauniEmail(
            'ayse.yilmaz@ogr.atauni.edu.tr',
          ),
          isTrue,
        );
        expect(
          SessionServiceImpl.isValidAtauniEmail('mehmet.kaya@atauni.edu.tr'),
          isTrue,
        );
        expect(
          SessionServiceImpl.isValidAtauniEmail('dis.kullanici@gmail.com'),
          isFalse,
        );

        expect(
          () => session.signInWithEmail('troll@gmail.com'),
          throwsA(isA<NotAllowedException>()),
        );

        final studentProfile = session.signInWithEmail(
          'zeynep@ogr.atauni.edu.tr',
        );
        expect(studentProfile.role, UserRole.student);
        expect(studentProfile.isDemo, isFalse);

        final staffProfile = session.signInWithEmail('personel@atauni.edu.tr');
        expect(staffProfile.role, UserRole.staff);

        final demoProfile = session.signInDemo(
          role: UserRole.student,
          customUserId: 'demo_juri_tel1',
        );
        expect(demoProfile.uid, 'demo_juri_tel1');
        expect(demoProfile.isDemo, isTrue);
        expect(session.currentRole, UserRole.student);

        expect(session.toggleStaffMode(), UserRole.staff);
        expect(session.currentRole, UserRole.staff);
        expect(session.toggleStaffMode(), UserRole.student);
        expect(session.currentRole, UserRole.student);
        await pumpEventQueue();
        expect(roles, containsAllInOrder([UserRole.student, UserRole.staff]));
      },
    );
  });

  group('Uçtan Uca Sahne Demo Entegrasyonu (Gerçek Grafik)', () {
    test(
      'Fuat Sezgin -> Garaj: 1 kullanıcı rota değiştirmez, 2. onay güvenli alternatife kaydırır + TTS, görevli çözerse geri döner',
      () async {
        var now = DateTime.utc(2026, 12, 27, 14, 0, 0);
        final graphJson =
            jsonDecode(_readProjectAsset(AppConfig.campusGraphAsset))
                as Map<String, dynamic>;
        final graph = CampusGraph.fromJson(graphJson);
        expect(graph.nodes.length, greaterThan(500));

        final planner = DijkstraRoutePlanner(graph);
        final gamification = GamificationService();
        final store = SharedCampusStore(
          clock: () => now,
          gamification: gamification,
        );

        final phone1Session = SessionServiceImpl(
          userId: 'juri_tel1_ogrenci',
          role: UserRole.student,
        );
        final phone2Session = SessionServiceImpl(
          userId: 'juri_tel2_ogrenci',
          role: UserRole.student,
        );
        final staffSession = SessionServiceImpl(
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

        final ttsBackend = MemoryTtsBackend();
        final voiceGuide = TurkishVoiceGuide(
          backend: ttsBackend,
          clock: () => now,
        );

        addTearDown(() async {
          await phone1Repo.dispose();
          await phone2Repo.dispose();
          await staffRepo.dispose();
          phone1Session.dispose();
          phone2Session.dispose();
          staffSession.dispose();
          store.dispose();
          gamification.dispose();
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
        final initialRoute = planNow();
        expect(initialRoute, isNotNull);
        await voiceGuide.speakRouteStarted(
          initialRoute!,
          options: options,
          destinationName: 'Garaj Okuma Salonu',
        );
        expect(
          ttsBackend.spoken.last,
          contains('Garaj Okuma Salonu hedefine sıcak ve engelsiz rota'),
        );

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

        await voiceGuide.speakHazardReroute(
          ReportType.ice,
          newMeters: rerouted.meters,
        );
        expect(ttsBackend.spoken.last, contains('buzlanma bildirildi'));
        expect(
          ttsBackend.spoken.last,
          contains('Güvenli alternatif rotaya yönlendiriliyorsunuz'),
        );

        // 4) Görevli ihbarı çözer -> rota eski kapalı koridora döner + TTS + +30 bonus
        now = now.add(const Duration(seconds: 5));
        await staffRepo.resolve(reportId);

        final restoredRoute = planNow();
        expect(restoredRoute, isNotNull);
        expect(restoredRoute!.edgeIds, initialRoute.edgeIds);

        await voiceGuide.speakHazardResolved();
        expect(
          ttsBackend.spoken.last,
          'Önünüzdeki tehlike kampüs görevlisi tarafından çözüldü. Rota güncellendi.',
        );

        // Telefon 2: +20 yeni ihbar + +30 görevli bonusu = 50 puan -> Kış Kahramanı!
        final reporterStats = gamification.statsFor('juri_tel2_ogrenci');
        expect(reporterStats.points, 50);
        expect(
          reporterStats.hasBadge(GamificationService.badgeBuzAvcisi),
          isTrue,
        );
        expect(
          reporterStats.hasBadge(GamificationService.badgeKisKahramani),
          isTrue,
        );
      },
    );

    test(
      'tüm erişilebilir yollar buzla kapandığında güvensiz yol önermez ve Türkçe uyarır',
      () async {
        final now = DateTime.utc(2026, 12, 27, 14, 30, 0);
        final graphJson =
            jsonDecode(_readProjectAsset(AppConfig.campusGraphAsset))
                as Map<String, dynamic>;
        final graph = CampusGraph.fromJson(graphJson);
        final planner = DijkstraRoutePlanner(graph);
        final ttsBackend = MemoryTtsBackend();
        final voiceGuide = TurkishVoiceGuide(
          backend: ttsBackend,
          clock: () => now,
        );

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

        await voiceGuide.speakNoSafeRoute();
        expect(
          ttsBackend.spoken.last,
          'Uygun güvenli ve engelsiz yol bulunamadı. Lütfen dikkatli olun.',
        );
      },
    );
  });
}
