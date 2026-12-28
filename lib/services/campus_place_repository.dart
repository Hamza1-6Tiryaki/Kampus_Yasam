import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';
import '../contracts/contracts.dart';

/// Mekânlar ve hazır yorumlar uygulamayla gelir. Sunucu yoksa yeni yorumlar da
/// yalnızca burada, bellekte durur.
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

  /// Flutter [AssetBundle] üzerinden başlangıç mekân ve yorum verilerini yükler.
  Future<void> loadFromAssetBundle({
    AssetBundle? bundle,
    String placesAssetPath = AppConfig.seedPlacesAsset,
    String reviewsAssetPath = AppConfig.seedReviewsAsset,
  }) async {
    final targetBundle = bundle ?? rootBundle;
    final placesJson = await targetBundle.loadString(placesAssetPath);
    final reviewsJson = await targetBundle.loadString(reviewsAssetPath);
    loadFromJsonStrings(placesJson, reviewsJson);
  }

  /// Widget binding gerektirmeden JSON metinlerinden mekân ve yorumları yükler.
  void loadFromJsonStrings(String placesJson, String reviewsJson) {
    final decodedPlaces = jsonDecode(placesJson);
    if (decodedPlaces is! List) {
      throw const FormatException(
        'seed_places.json bir JSON dizisi olmalıdır.',
      );
    }

    final decodedReviews = jsonDecode(reviewsJson);
    if (decodedReviews is! List) {
      throw const FormatException(
        'seed_reviews.json bir JSON dizisi olmalıdır.',
      );
    }

    _places.clear();
    _reviews.clear();

    for (final item in decodedPlaces) {
      if (item is! Map<String, dynamic>) continue;
      final place = _parsePlaceJson(item);
      _places[place.id] = place;
    }

    for (final item in decodedReviews) {
      if (item is! Map<String, dynamic>) continue;
      final placeId = item['placeId'] as String?;
      if (placeId == null || placeId.isEmpty) continue;
      final review = _parseReviewJson(item);
      (_reviews[placeId] ??= []).add(review);
    }

    for (final list in _reviews.values) {
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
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
    final existing = _places[placeId];
    if (existing == null) {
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

    final list = _reviews[placeId] ??= [];
    list.insert(0, review);

    final sum = list.fold<int>(0, (acc, item) => acc + item.rating);
    final updatedAvg = double.parse((sum / list.length).toStringAsFixed(1));
    _places[placeId] = _copyPlace(existing, avgRating: updatedAvg);
    _notify();
  }

  List<Place> _snapshotPlaces() => [..._places.values];

  List<Review> _snapshotReviews(String placeId) =>
      List<Review>.unmodifiable(_reviews[placeId] ?? const []);

  Place _copyPlace(Place source, {double? avgRating}) => Place(
    id: source.id,
    name: source.name,
    category: source.category,
    position: source.position,
    nodeId: source.nodeId,
    avgRating: avgRating ?? source.avgRating,
    dailyMenu: source.dailyMenu,
  );

  static Place _parsePlaceJson(Map<String, dynamic> json) {
    final categoryName = json['category'] as String;
    final category = PlaceCategory.values.firstWhere(
      (c) => c.name == categoryName,
      orElse: () => PlaceCategory.building,
    );

    return Place(
      id: json['id'] as String,
      name: json['name'] as String,
      category: category,
      position: LatLng(
        (json['lat'] as num).toDouble(),
        (json['lng'] as num).toDouble(),
      ),
      nodeId: json['nodeId'] as String?,
      avgRating: (json['avgRating'] as num?)?.toDouble(),
      dailyMenu: [
        for (final item in (json['dailyMenu'] as List? ?? const []))
          item.toString(),
      ],
    );
  }

  static Review _parseReviewJson(Map<String, dynamic> json) => Review(
    id: json['id'] as String,
    text: json['text'] as String,
    rating: (json['rating'] as num).toInt(),
    createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
    tags: [
      for (final tag in (json['tags'] as List? ?? const [])) tag.toString(),
    ],
    photoUrl: json['photoUrl'] as String?,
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
