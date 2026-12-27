import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/fakes/fake_services.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:latlong2/latlong.dart';

import 'support/sample_campus.dart';

/// Doğrulanmış ihbar varken yol bulamayan basit planlayıcı.
class _StubPlanner implements RoutePlanner {
  @override
  CampusRoute? plan({
    required String fromNodeId,
    required String toNodeId,
    required RouteOptions options,
    required List<Report> reports,
    required DateTime now,
  }) => reports.any((r) => r.verified)
      ? null
      : CampusRoute(
          nodeIds: [fromNodeId, toNodeId],
          edgeIds: const [],
          points: const [],
          meters: 0,
          steps: const [],
        );

  @override
  List<RouteBlocker> findBlockers({
    required String fromNodeId,
    required String toNodeId,
    required RouteOptions options,
    required List<Report> reports,
    required DateTime now,
  }) => const [];

  @override
  String nearestNodeId(LatLng position) => 'n1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('rota hedefe ve doğrulanan ihbara göre yenilenir', () async {
    final c = ProviderContainer(
      overrides: [
        ...sampleOverrides,
        routePlannerProvider.overrideWith((ref) async => _StubPlanner()),
      ],
    );
    addTearDown(c.dispose);
    c.listen(routeResultProvider, (_, _) {});
    expect(await c.read(routeResultProvider.future), isNull);

    c.read(destinationProvider.notifier).state = samplePlaces[1];
    final first = await c.read(routeResultProvider.future);
    expect(first!.route!.nodeIds, ['n1', 'n4']);

    final other = FakeReportRepository(c.read(fakeBackendProvider), 'telefon2');
    final id = await other.submit(
      const ReportDraft(
        type: ReportType.ice,
        position: LatLng(39.9, 41.24),
        severity: 3,
      ),
    );
    await pumpEventQueue();
    expect((await c.read(routeResultProvider.future))!.noSafeRoute, isFalse);

    await c.read(reportRepositoryProvider).vote(id, stillThere: true);
    await pumpEventQueue();
    expect((await c.read(routeResultProvider.future))!.noSafeRoute, isTrue);
  });
}
