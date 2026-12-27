import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/routing/dijkstra_route_planner.dart';
import 'package:latlong2/latlong.dart';

const a = GraphNode(id: 'a', position: LatLng(40, 41));
const b = GraphNode(id: 'b', position: LatLng(40, 41.01));
const c = GraphNode(id: 'c', position: LatLng(40.01, 41.01), name: 'Yurt');
const warm = RouteOptions(warm: true);
const accessible = RouteOptions(accessible: true);
final now = DateTime.utc(2026, 12, 1);

GraphEdge road(
  String id,
  double meters, {
  String from = 'a',
  String to = 'b',
  double exposure = 0,
  bool stairs = false,
  bool ramp = false,
  String? kind,
  List<LatLng> points = const [],
}) => GraphEdge(
  id: id,
  from: from,
  to: to,
  meters: meters,
  exposure: exposure,
  stairs: stairs,
  ramp: ramp,
  kind: kind,
  points: points,
);

DijkstraRoutePlanner planner(
  List<GraphEdge> edges, {
  List<GraphNode> nodes = const [a, b, c],
}) => DijkstraRoutePlanner(CampusGraph(nodes: nodes, edges: edges));

Report report({
  ReportType type = ReportType.ice,
  int severity = 1,
  int count = 2,
  LatLng position = const LatLng(40, 41),
  bool expired = false,
}) => Report(
  id: type.name,
  type: type,
  position: position,
  severity: severity,
  createdBy: 'test',
  createdAt: now.subtract(type.ttl),
  expiresAt: expired ? now : now.add(type.ttl),
  nearestEdgeId: 'x',
  confirmCount: count,
);

CampusRoute? plan(
  RoutePlanner engine, {
  String from = 'a',
  String to = 'b',
  RouteOptions options = const RouteOptions(),
  List<Report> reports = const [],
}) => engine.plan(
  fromNodeId: from,
  toNodeId: to,
  options: options,
  reports: reports,
  now: now,
);

void main() {
  test('bozuk grafikleri reddeder', () {
    for (final nodes in <List<GraphNode>>[
      [],
      [a, a],
      [const GraphNode(id: 'p', position: LatLng(91, 0))],
      [const GraphNode(id: 'p', position: LatLng(0, double.nan))],
    ]) {
      expect(() => planner([], nodes: nodes), throwsFormatException);
    }
    for (final edges in [
      [road('x', 1), road('x', 2)],
      [road('x', 1, to: 'yok')],
      for (final value in [-1.0, double.infinity, double.nan])
        [road('x', value)],
      for (final value in [-0.1, 1.1, double.nan, double.infinity])
        [road('x', 1, exposure: value)],
    ]) {
      expect(() => planner(edges), throwsFormatException);
    }
  });

  test('iki yönde adımlar, dönüşler ve varış', () {
    final engine = planner([
      road('x', 100),
      road('y', 80, from: 'b', to: 'c'),
      road('z', 190, to: 'c'),
    ]);
    final route = plan(engine, to: 'c')!;
    expect(route.nodeIds, ['a', 'b', 'c']);
    expect(route.points, [a.position, b.position, c.position]);
    expect(route.edgeIds, ['x', 'y']);
    expect(route.meters, 180);
    expect(route.steps.map((s) => s.meters), [100, 80, 0]);
    expect(route.steps[1].instruction, contains('Sola dönün'));
    expect(route.steps[1].instruction, contains('80 metre'));
    expect(route.steps.last.instruction, contains('Yurt'));
    final back = plan(engine, from: 'c', to: 'a')!;
    expect(back.edgeIds, ['y', 'x']);
    expect(back.steps[1].instruction, contains('Sağa dönün'));
  });

  test('sıfır mesafe, eşit paralel yollar, aynı ve kopuk hedef', () {
    final engine = planner([road('x', 0), road('y', 0)]);
    for (var i = 0; i < 3; i++) {
      expect(plan(engine)!.edgeIds, ['x']);
    }
    expect(plan(engine, to: 'c'), isNull);
    final same = plan(engine, to: 'a')!;
    expect(same.nodeIds, ['a']);
    expect(same.edgeIds, isEmpty);
    expect(same.meters, 0);
    expect(same.steps.single.instruction, contains('vardınız'));
  });

  test('sıcak maliyeti açıklığı çarpar, gerçek mesafe değişmez', () {
    final engine = planner([road('x', 100, exposure: .5), road('y', 149)]);
    expect(plan(engine, reports: [report()])!.edgeIds, ['x']);
    final route = plan(engine, options: warm)!;
    expect(route.edgeIds, ['y']);
    expect(route.meters, 149);
    expect(
      plan(
        planner([road('x', 100, exposure: .5), road('y', 151)]),
        options: warm,
      )!.edgeIds,
      ['x'],
    );
  });

  test('yalnızca iki onaylı etkin tehlike rotayı kaydırır', () {
    final engine = planner([road('x', 100), road('y', 349)]);
    final pending = report(count: 1);
    final verified = pending.copyWith(confirmCount: 2);
    String chosen(Report r) =>
        plan(engine, options: warm, reports: [r])!.edgeIds.single;
    expect(chosen(pending), 'x');
    expect(chosen(verified), 'y');
    expect(chosen(verified.copyWith(status: ReportStatus.resolved)), 'x');
    expect(chosen(report(expired: true)), 'x');
    expect(chosen(report(type: ReportType.fault)), 'x');
    expect(chosen(report(type: ReportType.ringSighting)), 'x');
    expect(chosen(report(type: ReportType.icicle)), 'y');
  });

  test('en yüksek şiddet başına 250 ekler, cezaları toplamaz', () {
    final reports = [report(severity: 2), report(type: ReportType.icicle)];
    for (final other in [599.0, 601.0]) {
      final engine = planner([road('x', 100), road('y', other)]);
      final route = plan(engine, options: warm, reports: reports)!;
      expect(route.edgeIds.single, other < 600 ? 'y' : 'x');
    }
  });

  test('engelsizde merdiven ve tehlikeli yol kapalıdır', () {
    final engine = planner([road('s', 1, stairs: true), road('x', 2)]);
    expect(
      plan(engine, options: accessible, reports: [report(count: 1)])!.edgeIds,
      ['x'],
    );
    expect(plan(engine, options: accessible, reports: [report()]), isNull);
    expect(
      plan(
        engine,
        options: accessible,
        reports: [report(expired: true)],
      )!.edgeIds,
      ['x'],
    );
  });

  test('sıcak ve engelsiz birlikte uygulanır', () {
    final engine = planner([
      road('s', 1, stairs: true),
      road('x', 100, exposure: 1),
      road('y', 150),
    ]);
    const both = RouteOptions(warm: true, accessible: true);
    expect(plan(engine, options: both)!.edgeIds, ['y']);
  });

  test(
    'en yakın düğüm ve yol parçasının ortası, uçları ve 30 metre sınırı',
    () {
      final engine = planner([road('x', 850)]);
      const mid = LatLng(40, 41.005);
      const distance = Distance(roundResult: false);
      expect(engine.nearestNodeId(const LatLng(40, 41.009)), 'b');
      expect(engine.nearestEdgeId(mid), 'x');
      expect(engine.nearestEdgeId(distance.offset(mid, 29.99, 0)), 'x');
      expect(engine.nearestEdgeId(distance.offset(mid, 30.01, 0)), isNull);
      expect(engine.nearestEdgeId(distance.offset(b.position, 31, 90)), isNull);
      expect(engine.nearestEdgeId(mid, maxMeters: 0), 'x');
      expect(planner([road('p', 0, to: 'a')]).nearestEdgeId(a.position), 'p');
    },
  );

  test('tekrar için aynı tür, etkinlik ve yarıçap aranır, onay gerekmez', () {
    final engine = planner([]);
    final near = report(count: 1, position: const LatLng(40.0002, 41));
    Report? duplicate(double radius) => engine.findDuplicate(
      type: ReportType.ice,
      position: a.position,
      now: now,
      radiusMeters: radius,
      reports: [
        report(type: ReportType.fault),
        report(expired: true),
        report().copyWith(status: ReportStatus.resolved),
        report(position: b.position),
        near,
      ],
    );
    expect(duplicate(30), same(near));
    expect(duplicate(20), isNull);
  });

  test('rota yolun kıvrımını iki yönde de izler', () {
    const bend = LatLng(40.002, 41.005);
    final engine = planner([
      road('x', 900, points: [bend]),
    ]);
    expect(plan(engine)!.points, [a.position, bend, b.position]);
    expect(plan(engine, from: 'b', to: 'a')!.points, [
      b.position,
      bend,
      a.position,
    ]);
    expect(engine.nearestEdgeId(bend), 'x');
    expect(engine.nearestEdgeId(const LatLng(40, 41.005)), isNull);
  });

  test('düz giden aynı yolun parçaları tek adımda anlatılır', () {
    const mid = GraphNode(id: 'm', position: LatLng(40, 41.005));
    final engine = planner(
      [
        road('x', 400, to: 'm', kind: 'walkway'),
        road('y', 400, from: 'm', kind: 'walkway'),
        road('z', 80, from: 'b', to: 'c', kind: 'street'),
      ],
      nodes: [a, mid, b, c],
    );
    final steps = plan(engine, to: 'c')!.steps;
    expect(steps.map((s) => s.meters), [800, 80, 0]);
    expect(steps.first.instruction, 'Yaya yolundan 800 metre ilerleyin.');
  });

  test('kapı bağlantısı yalnızca rotanın başında ve sonunda kullanılır', () {
    const west = LatLng(40, 40.999);
    const east = LatLng(40, 41.011);
    const hall = GraphNode(id: 'h', position: west, name: 'Yemekhane');
    final engine = planner(
      [
        // Binanın içinden geçmek çok kısa olurdu.
        road('w', 5, from: 'h', to: 'a', kind: 'access', points: [west]),
        road('e', 5, from: 'h', to: 'b', kind: 'access', points: [east]),
        road('x', 900, kind: 'street'),
      ],
      nodes: [a, b, hall],
    );
    expect(plan(engine)!.edgeIds, ['x']);
    final out = plan(engine, from: 'h', to: 'b')!;
    expect(out.edgeIds, ['e']);
    expect(out.points.first, east, reason: 'o cephedeki kapıdan başlar');
    expect(engine.nearestEdgeId(east, maxMeters: 200), 'x');
  });

  test('kaldırımı doğrulanan sokak öyle anlatılır', () {
    final engine = planner([road('x', 50, kind: 'sidewalk')]);
    expect(
      plan(engine)!.steps.first.instruction,
      'Kaldırımdan 50 metre ilerleyin.',
    );
  });
}
