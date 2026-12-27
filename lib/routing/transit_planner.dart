import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../contracts/contracts.dart';

/// Bir ağdaki (ring ya da otobüs) en kısa süreli yolculuğu bulur.
class TransitPlanner {
  TransitPlanner(this.network, this.mode)
    : _offsets = {
        for (final line in network.lines) line: stopOffsets(line, network),
      };

  final BusNetwork network;
  final TravelMode mode;

  /// Durakların hat çizgisi üzerindeki yeri (metre); çizgiye uymayan durak null.
  final Map<BusLine, List<double?>> _offsets;

  static const _distance = Distance(roundResult: false);

  /// Durağa bundan uzun yürünmez.
  static const _maxWalk = 1500.0;

  /// Yol ağı bilinmiyorsa kuş uçuşu bu kadar uzar.
  static const _detour = 1.35;

  /// Soğukta yürümek araçta oturmaktan zahmetlidir; seçimde ağır sayılır.
  static const _walkWeight = 1.8;

  /// Yolculuk, yürüyüşü en az beşte bir azaltmıyorsa önerilmez.
  static const _maxWalkShare = 0.8;

  /// Yaklaşık hesapta öne çıkan bu kadar aday gerçek yollarla ölçülür.
  static const _refined = 6;

  /// [walk] iki nokta arasını gerçek yollardan ölçer; güvenli yol yoksa null.
  /// Uygun yolculuk yoksa ya da yürümekten daha az yürütmüyorsa null döner.
  TransitPlan? plan({
    required LatLng from,
    required LatLng to,
    required double directWalkMeters,
    required WalkLeg? Function(BusStop? from, BusStop? to) walk,
  }) {
    final candidates = <(double, BusLine, int, int)>[];
    for (final line in network.lines) {
      final offsets = _offsets[line]!;
      final near = [
        for (final id in line.stopIds)
          _distance(from, network.stops[id]!.position) * _detour,
      ];
      final far = [
        for (final id in line.stopIds)
          _distance(to, network.stops[id]!.position) * _detour,
      ];
      (double, int, int)? best;
      for (var i = 0; i < near.length; i++) {
        if (near[i] > _maxWalk || offsets[i] == null) continue;
        for (var j = i + 1; j < far.length; j++) {
          if (far[j] > _maxWalk || offsets[j] == null) continue;
          final minutes =
              _walkWeight * (near[i] + far[j]) / walkingMetersPerMinute +
              (offsets[j]! - offsets[i]!) / (20000 / 60) +
              (j - i) * 0.5;
          if (best == null || minutes < best.$1) best = (minutes, i, j);
        }
      }
      if (best != null) candidates.add((best.$1, line, best.$2, best.$3));
    }
    candidates.sort((a, b) => a.$1.compareTo(b.$1));

    TransitPlan? result;
    for (final (_, line, i, j) in candidates.take(_refined)) {
      final board = network.stops[line.stopIds[i]]!;
      final alight = network.stops[line.stopIds[j]]!;
      final walkTo = walk(null, board);
      final walkFrom = walk(alight, null);
      if (walkTo == null || walkFrom == null) continue;
      final plan = TransitPlan(
        mode: mode,
        line: line,
        board: board,
        alight: alight,
        stopCount: j - i,
        rideMeters: _offsets[line]![j]! - _offsets[line]![i]!,
        ridePoints: _slice(line.path, _offsets[line]![i]!, _offsets[line]![j]!),
        walkTo: walkTo,
        walkFrom: walkFrom,
      );
      if (plan.walkMeters > directWalkMeters * _maxWalkShare) continue;
      if (result == null || _effort(plan) < _effort(result)) result = plan;
    }
    return result;
  }

  static double _effort(TransitPlan plan) =>
      plan.rideMinutes +
      _walkWeight * (plan.walkTo.minutes + plan.walkFrom.minutes);

  /// Kampüs yol ağı dışındaki yürüyüş için kaba tahmin.
  static WalkLeg estimateWalk(LatLng from, LatLng to) =>
      WalkLeg(points: [from, to], meters: _distance(from, to) * _detour);

  static List<double?> stopOffsets(BusLine line, BusNetwork network) {
    final path = line.path;
    final result = <double?>[];
    var segment = 0, base = 0.0, last = 0.0;
    for (final id in line.stopIds) {
      final stop = network.stops[id]!.position;
      // Hat aynı yerden iki kez geçebilir: önceki duraktan sonraki ilk
      // yaklaşma aranır.
      double? found;
      var best = 60.0, walked = base, foundSegment = segment, foundBase = base;
      for (var k = segment; k + 1 < path.length; k++) {
        final length = _distance(path[k], path[k + 1]);
        final (gap, along) = _project(stop, path[k], path[k + 1], length);
        final at = walked + along;
        if (gap < best && at >= last) {
          best = gap;
          found = at;
          foundSegment = k;
          foundBase = walked;
        } else if (found != null && gap > 200) {
          break;
        }
        walked += length;
      }
      result.add(found);
      if (found != null) {
        segment = foundSegment;
        base = foundBase;
        last = found;
      }
    }
    return result;
  }

  static (double, double) _project(LatLng p, LatLng a, LatLng b, double len) {
    final scale = math.cos(a.latitudeInRad);
    final dx = (b.longitude - a.longitude) * scale;
    final dy = b.latitude - a.latitude;
    final squared = dx * dx + dy * dy;
    final t = squared == 0
        ? 0.0
        : (((p.longitude - a.longitude) * scale * dx +
                      (p.latitude - a.latitude) * dy) /
                  squared)
              .clamp(0.0, 1.0);
    return (_distance(p, _between(a, b, t)), t * len);
  }

  static LatLng _between(LatLng a, LatLng b, double t) => LatLng(
    a.latitude + (b.latitude - a.latitude) * t,
    a.longitude + (b.longitude - a.longitude) * t,
  );

  static List<LatLng> _slice(List<LatLng> path, double from, double to) {
    final result = <LatLng>[];
    var walked = 0.0;
    for (var k = 0; k + 1 < path.length; k++) {
      final length = _distance(path[k], path[k + 1]);
      final end = walked + length;
      if (length > 0 && end >= from && walked <= to) {
        if (result.isEmpty) {
          final t = ((from - walked) / length).clamp(0.0, 1.0);
          result.add(_between(path[k], path[k + 1], t));
        }
        final t = ((to - walked) / length).clamp(0.0, 1.0);
        result.add(_between(path[k], path[k + 1], t));
      }
      walked = end;
    }
    return result;
  }
}
