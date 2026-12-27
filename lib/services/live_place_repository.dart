import 'dart:async';

import '../contracts/contracts.dart';
import 'dining_attendance_support.dart';
import 'live_backend.dart';

/// Mekânların kendisi [_seed] içinden, durum, yeni yorumlar ve yemekhane
/// katılım sayacı sunucudan gelir.
class LivePlaceRepository implements PlaceRepository, DiningAttendanceSupport {
  LivePlaceRepository(this._seed, this._backend) {
    _changes = _backend.watchChanges().listen(_refresh);
    _refresh(LiveTable.pulses);
    _refresh(LiveTable.reviews);
    _refresh(LiveTable.dining);
  }

  final PlaceRepository _seed;
  final LiveBackend _backend;
  final _updates = StreamController<void>.broadcast();
  late final StreamSubscription<LiveTable> _changes;
  Map<String, PlacePulse> _pulses = const {};
  Map<String, List<Review>> _reviews = const {};
  Map<String, int> _diningCounts = const {};
  Set<String> _myDiningPlaces = const {};

  Future<void> _refresh(LiveTable table) async {
    if (table == LiveTable.reports) return;
    final List<Map<String, dynamic>> rows;
    try {
      rows = await _backend.fetch(table);
    } catch (_) {
      return; // Son bilinen değerler kalır.
    }
    if (_updates.isClosed) return;
    if (table == LiveTable.pulses) {
      _pulses = {
        for (final row in rows) row['place_id'] as String: _parsePulse(row),
      };
    } else if (table == LiveTable.dining) {
      final counts = <String, int>{};
      final mine = <String>{};
      for (final row in rows) {
        final placeId = row['place_id'] as String?;
        if (placeId == null) continue;
        counts[placeId] = (row['attend_count'] as num?)?.toInt() ?? 0;
        if (row['me_attending'] == true) mine.add(placeId);
      }
      _diningCounts = counts;
      _myDiningPlaces = mine;
    } else {
      final reviews = <String, List<Review>>{};
      for (final row in rows) {
        (reviews[row['place_id'] as String] ??= []).add(_parseReview(row));
      }
      _reviews = reviews;
    }
    _updates.add(null);
  }

  /// Yerel akışın son değerini, sunucudan yeni veri geldikçe yeniden işler.
  Stream<T> _combine<T>(Stream<T> source, T Function(T) merge) =>
      Stream.multi((out) {
        T? latest;
        void emit() {
          if (latest case final value?) out.add(merge(value));
        }

        final a = source.listen((value) {
          latest = value;
          emit();
        }, onError: out.addError);
        final b = _updates.stream.listen((_) => emit(), onDone: out.close);
        out.onCancel = () {
          a.cancel();
          b.cancel();
        };
      });

  @override
  Stream<List<Place>> watchPlaces() => _combine(
    _seed.watchPlaces(),
    (places) => [
      for (final p in places)
        Place(
          id: p.id,
          name: p.name,
          category: p.category,
          position: p.position,
          nodeId: p.nodeId,
          avgRating: p.avgRating,
          dailyMenu: p.dailyMenu,
          hourlyEstimate: p.hourlyEstimate,
          pulse: _pulses[p.id],
        ),
    ],
  );

  @override
  Stream<List<Review>> watchReviews(String placeId) => _combine(
    _seed.watchReviews(placeId),
    (seed) => [...?_reviews[placeId], ...seed],
  );

  @override
  Future<void> submitPulse(String placeId, PlacePulse pulse) async {
    await _backend.call('submit_pulse', {
      'p_place_id': placeId,
      'p_occupancy_percent': pulse.occupancyPercent,
      'p_has_free_outlets': pulse.hasFreeOutlets,
      'p_is_quiet': pulse.isQuiet,
      'p_queue_minutes': pulse.queueMinutes,
    });
    await _refresh(LiveTable.pulses);
  }

  @override
  Future<void> addReview(String placeId, ReviewDraft draft) async {
    await _backend.call('add_review', {
      'p_place_id': placeId,
      'p_text': draft.text,
      'p_rating': draft.rating,
      'p_tags': draft.tags,
    });
    await _refresh(LiveTable.reviews);
  }

  @override
  Stream<int> watchDiningAttendance(String placeId) => Stream.multi((out) {
    out.add(_diningCounts[placeId] ?? 0);
    final sub = _updates.stream.listen(
      (_) => out.add(_diningCounts[placeId] ?? 0),
      onDone: out.close,
    );
    out.onCancel = sub.cancel;
  });

  @override
  bool hasMarkedDiningAttendance(String placeId) =>
      _myDiningPlaces.contains(placeId);

  @override
  Future<int> markDiningAttendance(String placeId) async {
    final result = await _backend.call('mark_dining_attendance', {
      'p_place_id': placeId,
    });
    final count = (result as num?)?.toInt() ?? (_diningCounts[placeId] ?? 0);
    _diningCounts = {..._diningCounts, placeId: count};
    _myDiningPlaces = {..._myDiningPlaces, placeId};
    if (!_updates.isClosed) _updates.add(null);
    return count;
  }

  static PlacePulse _parsePulse(Map<String, dynamic> row) => PlacePulse(
    updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
    occupancyPercent: row['occupancy_percent'] as int?,
    hasFreeOutlets: row['has_free_outlets'] as bool?,
    isQuiet: row['is_quiet'] as bool?,
    queueMinutes: row['queue_minutes'] as int?,
  );

  static Review _parseReview(Map<String, dynamic> row) => Review(
    id: row['id'] as String,
    text: row['text'] as String,
    rating: row['rating'] as int,
    tags: (row['tags'] as List).cast<String>(),
    createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
  );

  Future<void> dispose() async {
    await _changes.cancel();
    await _updates.close();
  }
}
