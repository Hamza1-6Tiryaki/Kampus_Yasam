import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/fakes/fake_services.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:latlong2/latlong.dart';

import 'support/sample_campus.dart';

/// Jüri demosu: ihbar, ikinci onay, rota kayması, görevlinin çözmesi.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rota ikinci onayla kayar, görevli çözünce geri döner', () async {
    final phone1 = ProviderContainer(overrides: sampleOverrides);
    addTearDown(phone1.dispose);
    phone1.listen(routeResultProvider, (_, _) {});
    phone1.read(routeOptionsProvider.notifier).state = const RouteOptions(
      warm: true,
      accessible: true,
    );
    phone1.read(destinationProvider.notifier).state = samplePlaces.firstWhere(
      (p) => p.id == 'ornek-kutuphane',
    );

    Future<List<String>> route() async {
      await pumpEventQueue();
      return (await phone1.read(routeResultProvider.future))!.route!.edgeIds;
    }

    expect(await route(), ['e1', 'e2']);

    final backend = phone1.read(fakeBackendProvider);
    final planner = await phone1.read(routePlannerProvider.future);
    const spot = LatLng(39.9015, 41.2410);
    final id = await FakeReportRepository(backend, 'telefon2').submit(
      ReportDraft(
        type: ReportType.ice,
        position: spot,
        severity: 4,
        nearestEdgeId: planner.nearestEdgeId(spot),
      ),
    );
    expect(await route(), ['e1', 'e2'], reason: 'tek ihbar rotayı değiştirmez');

    await phone1.read(reportRepositoryProvider).vote(id, stillThere: true);
    expect(await route(), ['e3', 'e4']);

    await FakeReportRepository(
      backend,
      'gorevli',
      role: UserRole.staff,
    ).resolve(id);
    expect(await route(), ['e1', 'e2']);
  });
}
