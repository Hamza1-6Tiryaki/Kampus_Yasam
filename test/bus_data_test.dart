import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:latlong2/latlong.dart';

/// tool/otobus_hatlari.py çıktısını denetler.
void main() {
  final network = BusNetwork.fromJson(
    jsonDecode(File(AppConfig.busLinesAsset).readAsStringSync())
        as Map<String, dynamic>,
  );

  test('hatlar benzersiz, durakları kayıtlı ve Erzurum çevresinde', () {
    expect(network.lines.length, greaterThan(30));
    expect(
      network.lines.map((l) => l.code).toSet().length,
      network.lines.length,
    );
    for (final stop in network.stops.values) {
      expect(stop.position.latitude, inInclusiveRange(39.7, 40.1));
      expect(stop.position.longitude, inInclusiveRange(40.9, 41.6));
      expect(stop.name, isNotEmpty);
    }
    for (final line in network.lines) {
      expect(line.stopIds.length, greaterThan(5), reason: line.code);
      expect(
        network.stops.keys,
        containsAll(line.stopIds.toSet()),
        reason: line.code,
      );
    }
  });

  test('güzergâh duraklarının yanından geçer', () {
    const distance = Distance(roundResult: false);
    for (final line in network.lines) {
      for (final id in line.stopIds.toSet()) {
        final stop = network.stops[id]!.position;
        const cos = 0.767; // 39,9 derece enlem
        var best = double.infinity;
        for (var i = 1; i < line.path.length; i++) {
          final a = line.path[i - 1], b = line.path[i];
          final dx = (b.longitude - a.longitude) * cos;
          final dy = b.latitude - a.latitude;
          final length = dx * dx + dy * dy;
          final t = length == 0
              ? 0.0
              : (((stop.longitude - a.longitude) * cos * dx +
                            (stop.latitude - a.latitude) * dy) /
                        length)
                    .clamp(0.0, 1.0);
          final nearest = LatLng(
            a.latitude + t * dy,
            a.longitude + t * (b.longitude - a.longitude),
          );
          final meters = distance(stop, nearest);
          if (meters < best) best = meters;
        }
        expect(best, lessThan(80), reason: '${line.code} $id');
      }
    }
  });

  test('kampüsten geçen hatlar var', () {
    final campus = network.stops.values.where(
      (s) => const Distance()(s.position, const LatLng(39.8995, 41.245)) < 1200,
    );
    final codes = {
      for (final stop in campus) ...network.linesAt(stop.id).map((l) => l.code),
    };
    expect(codes, contains('G1'));
    printOnFailure('$codes');
  });
}
