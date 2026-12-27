import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:latlong2/latlong.dart';

import '../support/fake_services.dart';
import '../support/sample_campus.dart';

/// Sunucunun küçük taklidi. Asıl kurallar supabase/tests/ içinde sınanır.
class _Server {
  final reports = <String, Map<String, dynamic>>{};
  final votes = <String, Map<String, bool>>{};
  final pulses = <String, Map<String, dynamic>>{};
  final reviews = <Map<String, dynamic>>[];
  final changes = StreamController<LiveTable>.broadcast();
}

class _Phone implements LiveBackend {
  _Phone(this.server, this.userId, {this.isStaff = false});

  final _Server server;
  @override
  final String userId;
  final bool isStaff;
  final _connected = StreamController<bool>.broadcast();
  final calls = <(String, Map<String, Object?>)>[];
  bool online = true;

  void _checkOnline() {
    _connected.add(online);
    if (!online) throw TimeoutException('ağ yok');
  }

  @override
  Future<List<Map<String, dynamic>>> fetch(LiveTable table) async {
    _checkOnline();
    return switch (table) {
      LiveTable.reports => [
        for (final r in server.reports.values)
          if (r['status'] == 'active') {...r},
      ],
      LiveTable.pulses => [...server.pulses.values],
      LiveTable.reviews => [...server.reviews],
    };
  }

  @override
  Future<Object?> call(String function, Map<String, Object?> p) async {
    _checkOnline();
    calls.add((function, p));
    final now = DateTime.now().toUtc();
    final id = p['p_report_id'] as String? ?? 'r${server.reports.length}';
    switch (function) {
      case 'submit_report':
        server.votes[id] = {userId: true};
        server.reports[id] = {
          'id': id,
          'type': p['p_type'],
          'lat': p['p_lat'],
          'lng': p['p_lng'],
          'severity': p['p_severity'],
          'nearest_edge_id': p['p_nearest_edge_id'],
          'photo_url': p['p_photo_url'],
          'created_by': userId,
          'created_at': now.toIso8601String(),
          'expires_at': now.add(const Duration(hours: 12)).toIso8601String(),
          'confirm_count': 1,
          'dismiss_count': 0,
          'status': 'active',
        };
        server.changes.add(LiveTable.reports);
        return id;
      case 'vote_report':
        final votes = server.votes[id]!..[userId] = p['p_still_there']! as bool;
        server.reports[id]!['confirm_count'] = votes.values
            .where((v) => v)
            .length;
        server.changes.add(LiveTable.reports);
      case 'resolve_report':
        if (!isStaff) {
          throw const NotAllowedException('Bu işlem için görevli olmalısın.');
        }
        server.reports[id]!['status'] = 'resolved';
        server.changes.add(LiveTable.reports);
      case 'submit_pulse':
        server.pulses['${p['p_place_id']}'] = {
          'place_id': p['p_place_id'],
          'occupancy_percent': p['p_occupancy_percent'],
          'has_free_outlets': p['p_has_free_outlets'],
          'is_quiet': p['p_is_quiet'],
          'queue_minutes': p['p_queue_minutes'],
          'updated_at': now.toIso8601String(),
        };
        server.changes.add(LiveTable.pulses);
      case 'add_review':
        server.reviews.insert(0, {
          'id': 'y${server.reviews.length}',
          'place_id': p['p_place_id'],
          'text': p['p_text'],
          'rating': p['p_rating'],
          'tags': p['p_tags'],
          'created_at': now.toIso8601String(),
        });
        server.changes.add(LiveTable.reviews);
    }
    return null;
  }

  @override
  Stream<LiveTable> watchChanges() => server.changes.stream;

  @override
  Stream<bool> watchConnected() => _connected.stream;
}

/// Cevapların geliş sırasını testin belirlediği sunucu.
class _ManualBackend implements LiveBackend {
  final pending = <LiveTable, List<Completer<List<Map<String, dynamic>>>>>{};
  final changes = StreamController<LiveTable>.broadcast();

  @override
  String? get userId => 'a';

  @override
  Future<List<Map<String, dynamic>>> fetch(LiveTable table) {
    final answer = Completer<List<Map<String, dynamic>>>();
    (pending[table] ??= []).add(answer);
    return answer.future;
  }

  @override
  Future<Object?> call(String function, Map<String, Object?> params) async =>
      null;

  @override
  Stream<LiveTable> watchChanges() => changes.stream;

  @override
  Stream<bool> watchConnected() => const Stream.empty();
}

const _ice = ReportDraft(
  type: ReportType.ice,
  position: LatLng(39.9015, 41.2410),
  severity: 4,
  nearestEdgeId: 'e1',
  photoPath: '/data/user/0/foto.jpg',
);

void main() {
  setUp(rootBundle.clear);

  test('ihbar, onay ve çözüm iki telefon arasında yayılır', () async {
    final server = _Server();
    final backend2 = _Phone(server, 'b');
    final phone1 = LiveReportRepository(_Phone(server, 'a'));
    final phone2 = LiveReportRepository(backend2);
    final staff = LiveReportRepository(_Phone(server, 's', isStaff: true));
    var seen = const <Report>[];
    final sub = phone1.watchActive().listen((r) => seen = r);
    addTearDown(sub.cancel);

    final id = await phone2.submit(_ice);
    await pumpEventQueue();
    expect(seen.single.id, id);
    expect(seen.single.nearestEdgeId, 'e1');
    expect(seen.single.verified, isFalse);
    expect(
      backend2.calls.single.$2['p_photo_url'],
      isNull,
      reason: 'telefondaki dosya yolu sunucuya gitmez',
    );

    await phone1.vote(id, stillThere: true);
    await pumpEventQueue();
    expect(seen.single.verified, isTrue);

    await expectLater(phone1.resolve(id), throwsA(isA<NotAllowedException>()));
    await staff.resolve(id);
    await pumpEventQueue();
    expect(seen, isEmpty);
  });

  test('bağlantı kesilince son ihbarlar kalır, yazma hata verir', () async {
    final server = _Server();
    final backend = _Phone(server, 'a');
    final phone = LiveReportRepository(backend);
    await phone.submit(_ice);
    backend.online = false;
    server.changes.add(LiveTable.reports);
    await pumpEventQueue();
    expect(await phone.watchActive().first, hasLength(1));
    await expectLater(phone.submit(_ice), throwsA(isA<TimeoutException>()));
  });

  test('hiç bağlanamayan telefon boş listeyle açılır, takılı kalmaz', () async {
    final backend = _Phone(_Server(), 'a')..online = false;
    expect(await LiveReportRepository(backend).watchActive().first, isEmpty);
  });

  test('yeni istek hata verse de geç gelen ihbarlar kaybolmaz', () async {
    final server = _Server();
    await _Phone(server, 'b').call('submit_report', {
      'p_type': 'ice',
      'p_lat': 39.9,
      'p_lng': 41.24,
      'p_severity': 3,
    });
    final backend = _ManualBackend();
    final phone = LiveReportRepository(backend);
    backend.changes.add(LiveTable.reports);
    await pumpEventQueue();
    final [first, second] = backend.pending[LiveTable.reports]!;
    second.completeError(TimeoutException('ağ yok'));
    await pumpEventQueue();
    first.complete([...server.reports.values]);
    await pumpEventQueue();
    expect(await phone.watchActive().first, hasLength(1));
  });

  test('geç gelen eski mekân durumu yenisini ezmez', () async {
    Map<String, dynamic> pulse(int percent) => {
      'place_id': 'ornek-kutuphane',
      'occupancy_percent': percent,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    final backend = _ManualBackend();
    final phone = LivePlaceRepository(
      FakePlaceRepository(FakeBackend()),
      backend,
    );
    backend.changes.add(LiveTable.pulses);
    await pumpEventQueue();
    final [old, fresh] = backend.pending[LiveTable.pulses]!;
    fresh.complete([pulse(90)]);
    await pumpEventQueue();
    old.complete([pulse(10)]);
    await pumpEventQueue();
    final place = (await phone.watchPlaces().first).firstWhere(
      (p) => p.id == 'ornek-kutuphane',
    );
    expect(place.pulse!.occupancyPercent, 90);
  });

  test('mekân durumu ve yorum diğer telefonda görünür', () async {
    final server = _Server();
    LivePlaceRepository phone(String id) => LivePlaceRepository(
      FakePlaceRepository(FakeBackend()),
      _Phone(server, id),
    );
    final phone1 = phone('a'), phone2 = phone('b');
    await phone2.submitPulse(
      'ornek-kutuphane',
      PlacePulse(updatedAt: DateTime.now().toUtc(), occupancyPercent: 25),
    );
    await phone2.addReview(
      'ornek-kutuphane',
      const ReviewDraft(text: 'Sakin', rating: 5),
    );
    await pumpEventQueue();
    final place = (await phone1.watchPlaces().first).firstWhere(
      (p) => p.id == 'ornek-kutuphane',
    );
    expect(place.pulse!.occupancyPercent, 25);
    final reviews = await phone1.watchReviews('ornek-kutuphane').first;
    expect(reviews.single.text, 'Sakin');
  });

  testWidgets('diğer telefonun ihbarıyla rota kayar, kopunca uyarı çıkar', (
    tester,
  ) async {
    final server = _Server();
    final backend = _Phone(server, 'a');
    final other = LiveReportRepository(_Phone(server, 'b'));
    final container = ProviderContainer(
      overrides: [
        // Sahte ihbar servisi dışındaki örnekler; ihbar gerçek yoldan akar.
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        liveBackendProvider.overrideWithValue(backend),
        reportRepositoryProvider.overrideWith((ref) {
          final repository = LiveReportRepository(backend);
          ref.onDispose(repository.dispose);
          return repository;
        }),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const KampusYasamApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routeOptionsProvider.notifier).state = const RouteOptions(
      warm: true,
    );
    container.read(destinationProvider.notifier).state = samplePlaces
        .firstWhere((p) => p.id == 'ornek-kutuphane');
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 715 m'), findsOneWidget);

    final id = await other.submit(_ice);
    await tester.pumpAndSettle();
    await container.read(reportRepositoryProvider).vote(id, stillThere: true);
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 725 m'), findsOneWidget);
    expect(find.textContaining('Canlı ihbarlara ulaşılamıyor'), findsNothing);

    backend.online = false;
    server.changes.add(LiveTable.reports);
    await tester.pumpAndSettle();
    expect(find.textContaining('Canlı ihbarlara ulaşılamıyor'), findsOneWidget);
    expect(find.text('Mesafe: 725 m'), findsOneWidget);

    backend.online = true;
    server.changes.add(LiveTable.reports);
    await tester.pumpAndSettle();
    expect(find.textContaining('Canlı ihbarlara ulaşılamıyor'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });
}
