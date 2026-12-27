import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:latlong2/latlong.dart';

import 'support/fake_services.dart';

const _draft = ReportDraft(
  type: ReportType.ice,
  position: LatLng(39.9, 41.24),
  severity: 4,
);

void main() {
  late DateTime now;
  late FakeBackend backend;
  late FakeReportRepository phone1, phone2, staff;

  setUp(() {
    now = DateTime.utc(2026, 12, 27, 12);
    backend = FakeBackend(clock: () => now);
    phone1 = FakeReportRepository(backend, 'telefon1');
    phone2 = FakeReportRepository(backend, 'telefon2');
    staff = FakeReportRepository(backend, 'gorevli', role: UserRole.staff);
  });

  test('ihbar ikinci telefonun onayıyla doğrulanır', () async {
    final seen = <List<Report>>[];
    final sub = phone1.watchActive().listen(seen.add);
    final id = await phone2.submit(_draft);
    await pumpEventQueue();
    expect(seen.last.single.verified, isFalse);

    await phone2.vote(id, stillThere: true);
    await pumpEventQueue();
    expect(
      seen.last.single.verified,
      isFalse,
      reason: 'kendi ihbarını onaylayamaz',
    );

    await phone1.vote(id, stillThere: true);
    await pumpEventQueue();
    expect(seen.last.single.verified, isTrue);
    await sub.cancel();
  });

  test('yalnızca görevli ihbarı çözebilir', () async {
    final id = await phone2.submit(_draft);
    await expectLater(phone1.resolve(id), throwsA(isA<NotAllowedException>()));
    expect(await phone1.watchActive().first, hasLength(1));
    await staff.resolve(id);
    expect(await phone1.watchActive().first, isEmpty);
  });

  test('süresi dolan ihbar listeden düşer', () async {
    await phone2.submit(_draft);
    now = now.add(const Duration(hours: 12));
    expect(await phone1.watchActive().first, isEmpty);
  });

  test('gerçek harita şemaya uyar ve mekânlar düğümlere bağlıdır', () {
    final graph = CampusGraph.fromJson(
      jsonDecode(File(AppConfig.campusGraphAsset).readAsStringSync())
          as Map<String, dynamic>,
    );
    final ids = graph.nodes.map((n) => n.id).toSet();
    expect(ids, hasLength(graph.nodes.length));
    expect(ids, containsAll(['n_fuat_sezgin', 'n_garaj_okuma']));
    expect(graph.edges.map((e) => e.id).toSet(), hasLength(graph.edges.length));
    for (final e in graph.edges) {
      expect(ids, containsAll([e.from, e.to]), reason: e.id);
    }
    final places =
        (jsonDecode(File(AppConfig.seedPlacesAsset).readAsStringSync()) as List)
            .cast<Map<String, dynamic>>();
    expect(places.length, greaterThanOrEqualTo(35));
    for (final p in places) {
      expect(ids, contains(p['nodeId']), reason: '${p['name']}');
    }
  });
}
