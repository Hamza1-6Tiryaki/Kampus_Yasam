import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/services/services.dart';

import 'support/fake_services.dart';

/// Jüri demosu, uygulamanın gerçek servisleri ve gerçek kampüs verisiyle:
/// ihbar, ikinci onay, rota kayması, görevlinin çözmesi.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'KYK - Fuat Sezgin rotası ikinci onayla kayar, çözülünce döner',
    () async {
      // Yalnızca telefonun donanımı taklit edilir.
      final phone1 = ProviderContainer(
        overrides: [
          installIdProvider.overrideWithValue('telefon1'),
          locationSourceProvider.overrideWith((ref) {
            final source = CampusLocationSource(waitForGps: true);
            ref.onDispose(source.dispose);
            return source;
          }),
          voiceGuideProvider.overrideWithValue(FakeVoiceGuide()),
        ],
      );
      addTearDown(phone1.dispose);
      phone1.listen(routeResultProvider, (_, _) {});
      phone1.read(demoWaypointProvider.notifier).state = AppConfig.demoWaypoints
          .firstWhere((w) => w.nodeId == 'n_kyk_yurtlar');
      phone1.read(routeOptionsProvider.notifier).state = const RouteOptions(
        warm: true,
        accessible: true,
      );
      final repository =
          phone1.read(placeRepositoryProvider) as CampusPlaceRepository;
      final places = await repository.watchPlaces().firstWhere(
        (p) => p.isNotEmpty,
      );
      expect(places.length, greaterThanOrEqualTo(35));
      phone1.read(destinationProvider.notifier).state = places.firstWhere(
        (p) => p.nodeId == 'n_fuat_sezgin',
      );

      Future<CampusRoute> route() async {
        await pumpEventQueue();
        return (await phone1.read(routeResultProvider.future))!.route!;
      }

      // Yemekhane ile aynı binadaki kafe karışmaz.
      final yurt = phone1.read(demoWaypointProvider);
      for (final point in AppConfig.demoWaypoints) {
        phone1.read(demoWaypointProvider.notifier).state = point;
        expect((await route()).nodeIds.first, point.nodeId);
      }
      phone1.read(demoWaypointProvider.notifier).state = yurt;

      final original = await route();
      expect(original.nodeIds.first, 'n_kyk_yurtlar');
      expect(original.nodeIds.last, 'n_fuat_sezgin');

      final reports1 =
          phone1.read(reportRepositoryProvider) as CampusReportRepository;
      CampusReportRepository other(
        String id, [
        UserRole r = UserRole.student,
      ]) => CampusReportRepository(
        session: SessionServiceImpl(userId: id, role: r),
        store: reports1.store,
      );
      final icy = original.edgeIds[original.edgeIds.length ~/ 2];
      final id = await other('telefon2').submit(
        ReportDraft(
          type: ReportType.ice,
          position: original.points[original.points.length ~/ 2],
          severity: 5,
          nearestEdgeId: icy,
        ),
      );
      expect((await route()).edgeIds, original.edgeIds, reason: 'tek ihbar');

      await reports1.vote(id, stillThere: true);
      expect((await route()).edgeIds, isNot(contains(icy)));

      await other('gorevli', UserRole.staff).resolve(id);
      expect((await route()).edgeIds, original.edgeIds);
    },
  );

  test(
    'GPS yokken konum uydurulmaz; Sunum Modu kapanınca eskiye dönülmez',
    () async {
      final source = CampusLocationSource(
        realGpsStream: Stream.error(Exception('izin yok')),
        waitForGps: true,
      );
      addTearDown(source.dispose);
      await pumpEventQueue();
      await expectLater(source.watchPosition().first, throwsException);
      source.setSimulatedWaypoint(AppConfig.demoWaypoints.first);
      expect(
        await source.watchPosition().first,
        AppConfig.demoWaypoints.first.position,
      );
      source.setSimulatedWaypoint(null);
      await expectLater(source.watchPosition().first, throwsException);
    },
  );
}
