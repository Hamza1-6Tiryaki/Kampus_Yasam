import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/routing/transit_planner.dart';
import 'package:latlong2/latlong.dart';

BusNetwork _load(String asset) => BusNetwork.fromJson(
  jsonDecode(File(asset).readAsStringSync()) as Map<String, dynamic>,
);

/// Doğudan batıya dört durak; ~850 m arayla. Hat aynı yoldan geri döner.
final _network = BusNetwork(
  stops: [
    for (var i = 0; i < 4; i++)
      BusStop(id: '$i', name: 'Durak $i', position: LatLng(40, 41 + i * 0.01)),
  ],
  lines: const [
    BusLine(
      code: 'A',
      name: 'Hat',
      stopIds: ['0', '1', '2', '3', '2', '1', '0'],
      path: [LatLng(40, 41), LatLng(40, 41.03), LatLng(40, 41)],
    ),
  ],
);

TransitPlan? _plan(
  LatLng from,
  LatLng to, {
  BusNetwork? network,
  double? direct,
  WalkLeg? Function(BusStop?, BusStop?)? walk,
}) => TransitPlanner(network ?? _network, TravelMode.bus).plan(
  from: from,
  to: to,
  directWalkMeters: direct ?? TransitPlanner.estimateWalk(from, to).meters,
  walk:
      walk ??
      (a, b) =>
          TransitPlanner.estimateWalk(a?.position ?? from, b?.position ?? to),
);

void main() {
  const west = LatLng(40.001, 41);
  const east = LatLng(40.001, 41.03);

  test('durağa yürüme, yolculuk ve inince yürüme toplanır', () {
    final plan = _plan(west, east)!;
    expect(plan.board.id, '0');
    expect(plan.alight.id, '3');
    expect(plan.stopCount, 3);
    expect(plan.rideMeters, closeTo(2558, 30));
    expect(plan.walkMeters, closeTo(2 * 111 * 1.35, 5));
    expect(
      plan.minutes,
      closeTo(
        plan.walkTo.minutes + plan.rideMinutes + plan.walkFrom.minutes,
        1e-9,
      ),
    );
    expect(plan.rideMinutes, closeTo(2558 / 333.3 + 1.5, 0.3));
  });

  test('dönüş yönünde hattın ikinci geçişi kullanılır', () {
    final plan = _plan(east, west)!;
    expect(plan.board.id, '3');
    expect(plan.alight.id, '0');
    expect(plan.stopCount, 3);
    expect(plan.rideMeters, closeTo(2558, 30));
    expect(plan.ridePoints.first.longitude, closeTo(41.03, 1e-4));
    expect(plan.ridePoints.last.longitude, closeTo(41, 1e-4));
  });

  test('yakın hedefte, uzak durakta ve güvenli yürüyüş yokken önerilmez', () {
    expect(_plan(west, const LatLng(40.001, 41.0005)), isNull);
    expect(_plan(const LatLng(40.1, 41), east), isNull);
    expect(_plan(west, east, walk: (_, _) => null), isNull);
  });

  group('gerçek veri', () {
    const yemekhane = LatLng(39.898068, 41.246658);
    const mimarlik = LatLng(39.893207, 41.231099);
    const sehir = LatLng(39.9062, 41.2706); // Gürcükapı çevresi

    test('yemekhaneden Mimarlık için ring önerilir', () {
      final plan = _plan(
        yemekhane,
        mimarlik,
        network: _load(AppConfig.ringLinesAsset),
      )!;
      expect(plan.alight.name, contains('Mimarlık'));
      expect(plan.minutes, inInclusiveRange(5, 45));
    });

    test('şehirden kampüse otobüs önerilir, süre makul', () {
      final plan = _plan(
        sehir,
        yemekhane,
        network: _load(AppConfig.busLinesAsset),
      )!;
      printOnFailure(
        '${plan.line.code} ${plan.board.name} -> ${plan.alight.name} '
        '${plan.rideMeters.round()} m ${plan.minutes.round()} dk',
      );
      expect(plan.rideMeters, lessThan(9000));
      expect(plan.minutes, inInclusiveRange(5, 50));
    });

    test('hatların durakları çizgi üzerinde sırayla bulunur', () {
      for (final asset in [AppConfig.busLinesAsset, AppConfig.ringLinesAsset]) {
        final network = _load(asset);
        var found = 0, total = 0;
        for (final line in network.lines) {
          final offsets = TransitPlanner.stopOffsets(line, network);
          total += offsets.length;
          found += offsets.nonNulls.length;
          final known = offsets.nonNulls.toList();
          expect(known, [...known]..sort(), reason: line.code);
        }
        expect(found / total, greaterThan(0.95), reason: asset);
      }
    });
  });
}
