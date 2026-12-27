import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';

import '../support/sample_campus.dart';

final _network = BusNetwork.fromJson({
  'stops': [
    {'id': '20001', 'name': 'YURT DURAĞI', 'lat': 39.9002, 'lng': 41.2405},
    {'id': '20002', 'name': 'ÇARŞI', 'lat': 39.92, 'lng': 41.27},
  ],
  'lines': [
    {
      'code': 'G10',
      'name': 'Kayakyolu - Şehir Hst.',
      'stops': ['20001', '20002', '20001'],
      'path': [39.9002, 41.2405, 39.92, 41.27, 39.9002, 41.2405],
    },
    {
      'code': 'G1',
      'name': 'Kayakyolu - Üniversite',
      'stops': ['20001'],
      'path': [39.9002, 41.2405, 39.901, 41.241],
    },
  ],
});

Future<ProviderContainer> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        busNetworkProvider.overrideWith((ref) async => _network),
      ],
      child: const KampusYasamApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(FlutterMap)));
}

final _stop = find.bySemanticsLabel(RegExp('Otobüs durağı: YURT'));

void main() {
  setUp(rootBundle.clear);

  test('duraktan geçen hatlar, turda iki kez geçse de bir kez sayılır', () {
    expect(_network.linesAt('20001').map((l) => l.code), ['G10', 'G1']);
    expect(_network.linesAt('20002').map((l) => l.code), ['G10']);
    expect(_network.linesAt('yok'), isEmpty);
  });

  testWidgets('durağa dokununca hatlar, hatta dokununca güzergâh açılır', (
    tester,
  ) async {
    final container = await _open(tester);
    expect(_stop, findsOneWidget);
    await tester.tap(_stop);
    await tester.pumpAndSettle();
    expect(find.text('Durak no: 20001'), findsOneWidget);
    expect(find.text('Kayakyolu - Üniversite'), findsOneWidget);

    await tester.tap(find.text('Kayakyolu - Üniversite'));
    await tester.pumpAndSettle();
    expect(container.read(selectedBusLineProvider)!.code, 'G1');
    expect(find.text('Durak no: 20001'), findsNothing);

    await tester.tap(find.byTooltip('Hattı kapat'));
    await tester.pumpAndSettle();
    expect(container.read(selectedBusLineProvider), isNull);
  });

  testWidgets('duraktan yol tarifi alınır', (tester) async {
    final container = await _open(tester);
    await tester.tap(_stop);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Durağa yol tarifi'));
    await tester.pumpAndSettle();
    expect(container.read(destinationProvider)!.name, 'YURT DURAĞI');
    expect(container.read(routeResultProvider).value!.route, isNotNull);
  });

  testWidgets('aramada tam yazılan hat kodu öne geçer', (tester) async {
    final container = await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'g1');
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('G1')).dy,
      lessThan(tester.getTopLeft(find.text('G10')).dy),
    );
    await tester.tap(find.text('Kayakyolu - Üniversite'));
    await tester.pumpAndSettle();
    expect(container.read(selectedBusLineProvider)!.code, 'G1');
  });

  testWidgets('Otobüs katmanı kapanınca duraklar gizlenir', (tester) async {
    await _open(tester);
    await tester.tap(find.text('Otobüs'));
    await tester.pumpAndSettle();
    expect(_stop, findsNothing);
  });
}
