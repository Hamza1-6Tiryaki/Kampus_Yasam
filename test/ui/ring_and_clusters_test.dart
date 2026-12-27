import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:latlong2/latlong.dart';

import '../support/sample_campus.dart';

Report _report(String id, double lat, {int confirms = 1}) {
  final now = DateTime.now().toUtc();
  return Report(
    id: id,
    type: ReportType.ice,
    position: LatLng(lat, 41.242),
    severity: 3,
    createdBy: 'x',
    createdAt: now,
    expiresAt: now.add(const Duration(hours: 4)),
    confirmCount: confirms,
  );
}

Future<ProviderContainer> _open(
  WidgetTester tester, {
  List<Report> reports = const [],
  List<Override> overrides = const [],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        reportsProvider.overrideWith((ref) => Stream.value(reports)),
        ...overrides,
      ],
      child: const KampusYasamApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(FlutterMap)));
}

void main() {
  setUp(rootBundle.clear);

  testWidgets('üst üste binen ihbarlar tek balonda sayılır, dokununca açılır', (
    tester,
  ) async {
    await _open(
      tester,
      reports: [
        for (var i = 0; i < 12; i++) _report('r$i', 39.9010 + i * 0.00001),
      ],
    );
    final group = find.bySemanticsLabel(RegExp('^12 ihbar'));
    expect(group, findsOneWidget);
    await tester.tap(group);
    await tester.pumpAndSettle();
    expect(group, findsNothing, reason: 'yaklaşınca ayrı ayrı görünür');
  });

  testWidgets('uzak ihbarlar birleştirilmez', (tester) async {
    await _open(
      tester,
      reports: [_report('a', 39.9000), _report('b', 39.9030)],
    );
    expect(find.bySemanticsLabel(RegExp(r'^\d+ ihbar')), findsNothing);
  });

  testWidgets('görevli ihbar açamaz, öğrenci açabilir', (tester) async {
    final container = await _open(tester);
    expect(find.text('İhbar et'), findsOneWidget);
    container.read(demoRoleProvider.notifier).state = UserRole.staff;
    await tester.pumpAndSettle();
    expect(find.text('İhbar et'), findsNothing);
    await tester.longPressAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle();
    expect(find.text('Yeni ihbar'), findsNothing);
  });

  testWidgets('ring aranır, güzergâhı açılır, saatleri kaynağıyla yazar', (
    tester,
  ) async {
    final container = await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'ring');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Öğrenci Ring Servisi'));
    await tester.pumpAndSettle();
    final line = container.read(selectedBusLineProvider)!;
    expect(line.stopIds.length, greaterThan(15));
    expect(line.path.length, greaterThan(50));

    await tester.tap(find.text('Saatleri ve durakları gör'));
    await tester.pumpAndSettle();
    expect(find.textContaining('07:40'), findsOneWidget);
    expect(find.textContaining('Ekim 2024'), findsOneWidget);
    expect(find.text('1. Yurtlar'), findsOneWidget);
  });

  test('ihbar onaylandıkça yaşar, tek kişi süresini uzatamaz', () async {
    var now = DateTime.utc(2026, 12, 28, 8);
    final store = SharedCampusStore(clock: () => now);
    CampusReportRepository phone(String id) => CampusReportRepository(
      session: SessionServiceImpl(userId: id),
      store: store,
    );
    final a = phone('a'), b = phone('b'), c = phone('c');
    final id = await a.submit(
      const ReportDraft(
        type: ReportType.ice,
        position: LatLng(39.9, 41.24),
        severity: 3,
      ),
    );
    Duration left() => store.reportById(id)!.expiresAt.difference(now);
    expect(left(), const Duration(hours: 4));
    await a.vote(id, stillThere: true);
    expect(left(), const Duration(hours: 4));
    await b.vote(id, stillThere: true);
    expect(left(), const Duration(hours: 12));
    now = now.add(const Duration(hours: 11));
    await b.vote(id, stillThere: true);
    expect(left(), const Duration(hours: 1));
    await c.vote(id, stillThere: true);
    expect(left(), const Duration(hours: 12));
  });
}
