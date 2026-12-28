import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';
import '../contracts/contracts.dart';

/// Mekânlar uygulamayla gelir. Sunucu yoksa yorumlar yalnızca burada, bellekte
/// durur.
class CampusPlaceRepository implements PlaceRepository {
  CampusPlaceRepository({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  final DateTime Function() _clock;

  final StreamController<void> _changes = StreamController<void>.broadcast(
    sync: true,
  );
  final Map<String, Place> _places = {};
  final Map<String, List<Review>> _reviews = {};

  int _nextReviewId = 1;

  DateTime _nowUtc() => _clock().toUtc();

  Future<void> loadFromAssetBundle() async =>
      loadFromJson(await rootBundle.loadString(AppConfig.placesAsset));

  void loadFromJson(String json) {
    _places.clear();
    for (final item in jsonDecode(json) as List) {
      final place = _parsePlace(item as Map<String, dynamic>);
      _places[place.id] = place;
    }
    _notify();
  }

  @override
  Stream<List<Place>> watchPlaces() => Stream.multi((out) {
    out.add(_snapshotPlaces());
    if (_changes.isClosed) {
      out.close();
      return;
    }
    final sub = _changes.stream.listen(
      (_) => out.add(_snapshotPlaces()),
      onDone: out.close,
    );
    out.onCancel = sub.cancel;
  });

  @override
  Stream<List<Review>> watchReviews(String placeId) => Stream.multi((out) {
    out.add(_snapshotReviews(placeId));
    if (_changes.isClosed) {
      out.close();
      return;
    }
    final sub = _changes.stream.listen(
      (_) => out.add(_snapshotReviews(placeId)),
      onDone: out.close,
    );
    out.onCancel = sub.cancel;
  });

  @override
  Future<void> addReview(String placeId, ReviewDraft draft) async {
    if (!_places.containsKey(placeId)) {
      throw StateError('Mekân bulunamadı: $placeId');
    }

    final trimmedText = draft.text.trim();
    if (trimmedText.isEmpty) {
      throw ArgumentError.value(draft.text, 'text', 'Yorum metni boş olamaz.');
    }
    if (trimmedText.length > ReviewDraft.maxLength) {
      throw ArgumentError.value(
        draft.text,
        'text',
        'Yorum en fazla ${ReviewDraft.maxLength} karakter olabilir.',
      );
    }
    if (draft.rating < 1 || draft.rating > 5) {
      throw RangeError.range(
        draft.rating,
        1,
        5,
        'rating',
        'Yorum puanı 1 ile 5 arasında olmalıdır.',
      );
    }

    final now = _nowUtc();
    final review = Review(
      id: 'rev_${now.millisecondsSinceEpoch}_${_nextReviewId++}',
      text: trimmedText,
      rating: draft.rating,
      tags: List<String>.unmodifiable(draft.tags),
      photoUrl: draft.photoPath,
      createdAt: now,
    );

    (_reviews[placeId] ??= []).insert(0, review);
    _notify();
  }

  List<Place> _snapshotPlaces() => [..._places.values];

  List<Review> _snapshotReviews(String placeId) =>
      List<Review>.unmodifiable(_reviews[placeId] ?? const []);

  static Place _parsePlace(Map<String, dynamic> json) => Place(
    id: json['id'] as String,
    name: json['name'] as String,
    category: PlaceCategory.values.byName(json['category'] as String),
    position: LatLng(
      (json['lat'] as num).toDouble(),
      (json['lng'] as num).toDouble(),
    ),
    nodeId: json['nodeId'] as String?,
  );

  void _notify() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  void dispose() {
    if (!_changes.isClosed) {
      _changes.close();
    }
  }
}
