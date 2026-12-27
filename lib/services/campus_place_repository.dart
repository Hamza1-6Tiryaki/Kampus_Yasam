import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';
import '../contracts/contracts.dart';
import 'firestore_sync_adapter.dart';
import 'gamification_service.dart';

/// [PlaceRepository] uygulaması.
///
/// - Başlangıç verilerini `assets/data/seed_places.json` ve
///   `assets/data/seed_reviews.json` dosyalarından yükler
///   ([loadFromAssetBundle] veya saf testler için [loadFromJsonStrings]).
/// - [ReviewDraft.maxLength] (140 karakter) kuralını ve puan aralığını (1..5)
///   zorunlu kılar, yeni yorum eklendikçe [Place.avgRating] değerini günceller.
/// - [PlacePulse.ttl] (45 dk) süresi dolan nabız verilerini otomatik olarak
///   gösterimden düşürür.
/// - Yemekhane israf önleme ("Bugün Yemekhaneye Gideceğim") sayacını yönetir.
/// - Mekan nabzı ve yorum aksiyonlarında [GamificationService] puanı yazar.
class CampusPlaceRepository implements PlaceRepository {
  CampusPlaceRepository({
    SessionService? session,
    DateTime Function()? clock,
    RemoteSyncAdapter? syncAdapter,
    GamificationService? gamification,
    List<Place> initialPlaces = const [],
    Map<String, List<Review>> initialReviews = const {},
  }) : _session = session,
       _clock = clock ?? (() => DateTime.now().toUtc()),
       _syncAdapter = syncAdapter ?? const OfflineNoopSyncAdapter(),
       _gamification = gamification {
    for (final place in initialPlaces) {
      _places[place.id] = place;
    }
    for (final entry in initialReviews.entries) {
      _reviews[entry.key] = List<Review>.from(entry.value)
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
  }

  final SessionService? _session;
  final DateTime Function() _clock;
  final RemoteSyncAdapter _syncAdapter;
  final GamificationService? _gamification;

  final StreamController<void> _changes = StreamController<void>.broadcast(
    sync: true,
  );
  final Map<String, Place> _places = {};
  final Map<String, List<Review>> _reviews = {};

  /// `placeId -> { 'yyyy-MM-dd:userId' }` şeklinde günlük tekil yemekhane
  /// katılım kayıtları (israf önleme sayacı).
  final Map<String, Set<String>> _diningAttendanceByPlace = {};

  int _nextReviewId = 1;

  DateTime _nowUtc() => _clock().toUtc();

  String get _currentUserId => _session?.userId ?? 'anonim';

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

  /// Uzak sunucudan güncel mekân ve yorumları çekip yerel durumla birleştirir.
  Future<void> syncFromRemote() async {
    if (!_syncAdapter.isConfigured) return;
    final remotePlaces = await _syncAdapter.fetchPlaces();
    var changed = false;
    for (final remote in remotePlaces) {
      _places[remote.id] = remote;
      changed = true;
    }
    if (changed) {
      _notify();
    }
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
  Future<void> submitPulse(String placeId, PlacePulse pulse) async {
    final existing = _places[placeId];
    if (existing == null) {
      throw StateError('Mekân bulunamadı: $placeId');
    }

    final normalizedPulse = PlacePulse(
      updatedAt: pulse.updatedAt.toUtc(),
      occupancyPercent: pulse.occupancyPercent?.clamp(0, 100),
      hasFreeOutlets: pulse.hasFreeOutlets,
      isQuiet: pulse.isQuiet,
      queueMinutes: pulse.queueMinutes != null && pulse.queueMinutes! < 0
          ? 0
          : pulse.queueMinutes,
    );

    _places[placeId] = _copyPlace(existing, pulse: normalizedPulse);
    _notify();

    _gamification?.recordPlacePulse(_currentUserId);
    await _syncAdapter.upsertPlacePulse(placeId, normalizedPulse);
  }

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

    _gamification?.recordReview(_currentUserId);
    await _syncAdapter.addReview(placeId, review);
  }

  /// Yemekhane israf önleme sayacına bugünkü kullanıcı katılımını ekler.
  /// Aynı kullanıcı aynı UTC gününde yalnızca bir kez sayılır.
  Future<int> markDiningAttendance(String placeId, {String? userId}) async {
    if (!_places.containsKey(placeId)) {
      throw StateError('Mekân bulunamadı: $placeId');
    }

    final uid = userId ?? _currentUserId;
    final dayKey = _dayKey(_nowUtc());
    final bucket = _diningAttendanceByPlace.putIfAbsent(
      placeId,
      () => <String>{},
    );
    final entryKey = '$dayKey:$uid';
    if (bucket.add(entryKey)) {
      _notify();
    }
    return diningAttendanceCount(placeId);
  }

  /// Belirli yemekhanede bugün "Gideceğim" diyen tekil kullanıcı sayısını
  /// canlı olarak yayınlar.
  Stream<int> watchDiningAttendance(String placeId) => Stream.multi((out) {
    out.add(diningAttendanceCount(placeId));
    if (_changes.isClosed) {
      out.close();
      return;
    }
    final sub = _changes.stream.listen(
      (_) => out.add(diningAttendanceCount(placeId)),
      onDone: out.close,
    );
    out.onCancel = sub.cancel;
  });

  /// Bugün (UTC) için yemekhane katılım sayısını döndürür.
  int diningAttendanceCount(String placeId) {
    final dayPrefix = '${_dayKey(_nowUtc())}:';
    final bucket = _diningAttendanceByPlace[placeId];
    if (bucket == null) return 0;
    return bucket.where((key) => key.startsWith(dayPrefix)).length;
  }

  /// Kullanıcının bugün ilgili yemekhane için katılım işaretleyip
  /// işaretlemediğini döndürür.
  bool hasMarkedDiningAttendance(String placeId, {String? userId}) {
    final uid = userId ?? _currentUserId;
    final entryKey = '${_dayKey(_nowUtc())}:$uid';
    return _diningAttendanceByPlace[placeId]?.contains(entryKey) ?? false;
  }

  List<Place> _snapshotPlaces() {
    final now = _nowUtc();
    return [for (final place in _places.values) _projectPlaceAt(place, now)];
  }

  List<Review> _snapshotReviews(String placeId) =>
      List<Review>.unmodifiable(_reviews[placeId] ?? const []);

  /// [PlacePulse.ttl] (45 dk) süresini aşan nabız bilgisini null döndürür.
  Place _projectPlaceAt(Place place, DateTime now) {
    final pulse = place.pulse;
    if (pulse == null || pulse.isFreshAt(now)) {
      return place;
    }
    return Place(
      id: place.id,
      name: place.name,
      category: place.category,
      position: place.position,
      nodeId: place.nodeId,
      avgRating: place.avgRating,
      dailyMenu: place.dailyMenu,
      hourlyEstimate: place.hourlyEstimate,
      pulse: null,
    );
  }

  Place _copyPlace(Place source, {double? avgRating, PlacePulse? pulse}) =>
      Place(
        id: source.id,
        name: source.name,
        category: source.category,
        position: source.position,
        nodeId: source.nodeId,
        avgRating: avgRating ?? source.avgRating,
        dailyMenu: source.dailyMenu,
        hourlyEstimate: source.hourlyEstimate,
        pulse: pulse ?? source.pulse,
      );

  static String _dayKey(DateTime utc) {
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static Place _parsePlaceJson(Map<String, dynamic> json) {
    final categoryName = json['category'] as String;
    final category = PlaceCategory.values.firstWhere(
      (c) => c.name == categoryName,
      orElse: () => PlaceCategory.building,
    );

    PlacePulse? pulse;
    final rawPulse = json['pulse'];
    if (rawPulse is Map<String, dynamic>) {
      final updatedAtRaw = rawPulse['updatedAt'] as String?;
      if (updatedAtRaw != null && updatedAtRaw.isNotEmpty) {
        pulse = PlacePulse(
          updatedAt: DateTime.parse(updatedAtRaw).toUtc(),
          occupancyPercent: (rawPulse['occupancyPercent'] as num?)?.toInt(),
          hasFreeOutlets: rawPulse['hasFreeOutlets'] as bool?,
          isQuiet: rawPulse['isQuiet'] as bool?,
          queueMinutes: (rawPulse['queueMinutes'] as num?)?.toInt(),
        );
      }
    }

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
      hourlyEstimate: [
        for (final item in (json['hourlyEstimate'] as List? ?? const []))
          (item as num).toInt(),
      ],
      pulse: pulse,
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
    _syncAdapter.close();
  }
}
