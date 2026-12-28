import 'dart:async';

import '../contracts/contracts.dart';
import 'live_backend.dart';

/// Mekânların kendisi [_local] içinden, yorumlar sunucudan gelir.
class LivePlaceRepository implements PlaceRepository {
  LivePlaceRepository(this._local, this._backend) {
    _changes = _backend.watchChanges().listen(_refresh);
    _refresh(LiveTable.reviews);
  }

  final PlaceRepository _local;
  final LiveBackend _backend;
  final _updates = StreamController<void>.broadcast();
  late final StreamSubscription<LiveTable> _changes;
  int _latestRequest = 0;
  int _latestSuccess = 0;
  Map<String, List<Review>> _reviews = const {};

  Future<void> _refresh(LiveTable table) async {
    if (table != LiveTable.reviews) return;
    final request = ++_latestRequest;
    final List<Map<String, dynamic>> rows;
    try {
      rows = await _backend.fetch(table);
    } catch (_) {
      return; // Son bilinen değerler kalır.
    }
    // Geç gelen eski cevap yenisini ezmesin.
    if (_updates.isClosed || request < _latestSuccess) return;
    _latestSuccess = request;
    final reviews = <String, List<Review>>{};
    for (final row in rows) {
      (reviews[row['place_id'] as String] ??= []).add(_parseReview(row));
    }
    _reviews = reviews;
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
  Stream<List<Place>> watchPlaces() => _local.watchPlaces();

  @override
  Stream<List<Review>> watchReviews(String placeId) => _combine(
    _local.watchReviews(placeId),
    (local) => [...?_reviews[placeId], ...local],
  );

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
