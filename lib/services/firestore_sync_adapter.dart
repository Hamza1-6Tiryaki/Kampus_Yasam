import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';

import '../contracts/contracts.dart';

/// Uzak senkronizasyondan dönen ihbar ve oy haritası.
class RemoteReportRecord {
  const RemoteReportRecord({required this.report, this.votes = const {}});

  final Report report;
  final Map<String, bool> votes;
}

/// İhbar ve mekân verilerini uzak sunucuya (ör. Firestore REST API) eşitleyen
/// soyut adaptör. Çevrimdışı/uçak modunda hata fırlatmadan sessizce devam eder.
abstract interface class RemoteSyncAdapter {
  bool get isConfigured;

  Future<List<RemoteReportRecord>> fetchActiveReports();

  Future<void> upsertReport(Report report, Map<String, bool> votes);

  Future<void> upsertVote(
    String reportId,
    String userId, {
    required bool stillThere,
    required DateTime updatedAt,
  });

  Future<void> markReportResolved(
    String reportId, {
    required String resolvedBy,
    required DateTime resolvedAt,
  });

  Future<List<Place>> fetchPlaces();

  Future<void> upsertPlacePulse(String placeId, PlacePulse pulse);

  Future<List<Review>> fetchReviews(String placeId);

  Future<void> addReview(String placeId, Review review);

  void close();
}

/// Firebase proje kimliği verilmediğinde veya uçak modunda kullanılan güvenli
/// işlem-yapmaz adaptör. Asla yakalanmamış ağ hatası üretmez.
class OfflineNoopSyncAdapter implements RemoteSyncAdapter {
  const OfflineNoopSyncAdapter();

  @override
  bool get isConfigured => false;

  @override
  Future<List<RemoteReportRecord>> fetchActiveReports() async => const [];

  @override
  Future<void> upsertReport(Report report, Map<String, bool> votes) async {}

  @override
  Future<void> upsertVote(
    String reportId,
    String userId, {
    required bool stillThere,
    required DateTime updatedAt,
  }) async {}

  @override
  Future<void> markReportResolved(
    String reportId, {
    required String resolvedBy,
    required DateTime resolvedAt,
  }) async {}

  @override
  Future<List<Place>> fetchPlaces() async => const [];

  @override
  Future<void> upsertPlacePulse(String placeId, PlacePulse pulse) async {}

  @override
  Future<List<Review>> fetchReviews(String placeId) async => const [];

  @override
  Future<void> addReview(String placeId, Review review) async {}

  @override
  void close() {}
}

/// Ek pubspec paketi gerektirmeden saf `dart:io` [HttpClient] üzerinden
/// Firestore REST API v1 ile canlı senkronizasyon yapan adaptör.
///
/// İki telefon aynı `FIREBASE_PROJECT_ID` ile derlendiğinde HTTPS üzerinden
/// ihbar, oy, mekân nabzı ve yorumları eşitleyebilir. Ağ kapalıysa tüm
/// çağrılar güvenli biçimde yerel moda düşer.
class FirestoreRestSyncAdapter implements RemoteSyncAdapter {
  FirestoreRestSyncAdapter({
    required this.projectId,
    this.apiKey,
    String? Function()? idTokenProvider,
    this.timeout = const Duration(seconds: 6),
    HttpClient? httpClient,
    this.onError,
  }) : _idTokenProvider = idTokenProvider,
       _httpClient = httpClient ?? HttpClient(),
       _ownsClient = httpClient == null;

  /// `--dart-define=FIREBASE_PROJECT_ID=...` verilmişse canlı REST adaptörü,
  /// aksi hâlde [OfflineNoopSyncAdapter] döndürür.
  static RemoteSyncAdapter fromEnvironment({
    String? Function()? idTokenProvider,
    void Function(Object error, StackTrace stackTrace)? onError,
  }) {
    const projectId = String.fromEnvironment(
      'FIREBASE_PROJECT_ID',
      defaultValue: '',
    );
    const apiKey = String.fromEnvironment('FIREBASE_API_KEY', defaultValue: '');
    if (projectId.trim().isEmpty) {
      return const OfflineNoopSyncAdapter();
    }
    return FirestoreRestSyncAdapter(
      projectId: projectId.trim(),
      apiKey: apiKey.trim().isEmpty ? null : apiKey.trim(),
      idTokenProvider: idTokenProvider,
      onError: onError,
    );
  }

  final String projectId;
  final String? apiKey;
  final String? Function()? _idTokenProvider;
  final Duration timeout;
  final HttpClient _httpClient;
  final bool _ownsClient;
  final void Function(Object error, StackTrace stackTrace)? onError;

  @override
  bool get isConfigured => projectId.trim().isNotEmpty;

  String get _baseDocumentsUrl =>
      'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents';

  Uri _buildUri(String relativePath, [Map<String, List<String>>? query]) {
    final cleaned = relativePath.startsWith('/')
        ? relativePath.substring(1)
        : relativePath;
    final params = <String, List<String>>{...?query};
    if (apiKey != null && apiKey!.isNotEmpty) {
      params['key'] = [apiKey!];
    }
    final base = Uri.parse('$_baseDocumentsUrl/$cleaned');
    if (params.isEmpty) return base;
    final encoded = params.entries
        .expand(
          (e) => e.value.map(
            (v) =>
                '${Uri.encodeQueryComponent(e.key)}='
                '${Uri.encodeQueryComponent(v)}',
          ),
        )
        .join('&');
    return base.replace(query: encoded);
  }

  Future<Map<String, dynamic>?> _request(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
  }) async {
    if (!isConfigured) return null;
    try {
      final request = await _httpClient.openUrl(method, uri).timeout(timeout);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/json; charset=utf-8',
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final token = _idTokenProvider?.call();
      if (token != null && token.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (body != null) {
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(timeout);
      final raw = await response
          .transform(utf8.decoder)
          .join()
          .timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        onError?.call(
          HttpException(
            'Firestore REST HTTP ${response.statusCode}: $raw',
            uri: uri,
          ),
          StackTrace.current,
        );
        return null;
      }
      if (raw.trim().isEmpty) return const {};
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } on Object catch (error, stackTrace) {
      onError?.call(error, stackTrace);
      return null;
    }
  }

  @override
  Future<List<RemoteReportRecord>> fetchActiveReports() async {
    final json = await _request('GET', _buildUri('reports'));
    final docs = json?['documents'];
    if (docs is! List) return const [];

    final results = <RemoteReportRecord>[];
    for (final doc in docs) {
      if (doc is! Map<String, dynamic>) continue;
      final fields = doc['fields'];
      if (fields is! Map<String, dynamic>) continue;
      final map = fromFirestoreFields(fields);
      final name = doc['name'] as String? ?? '';
      final docId = name.isNotEmpty
          ? name.split('/').last
          : map['id'] as String?;
      if (docId == null || docId.isEmpty) continue;
      final report = _reportFromMap(docId, map);
      if (report == null) continue;

      final votes = <String, bool>{};
      final rawVotes = map['votes'];
      if (rawVotes is Map) {
        for (final entry in rawVotes.entries) {
          if (entry.key is String && entry.value is bool) {
            votes[entry.key as String] = entry.value as bool;
          }
        }
      }
      results.add(RemoteReportRecord(report: report, votes: votes));
    }
    return results;
  }

  @override
  Future<void> upsertReport(Report report, Map<String, bool> votes) async {
    final fields = toFirestoreFields({
      'id': report.id,
      'type': report.type.name,
      'lat': report.position.latitude,
      'lng': report.position.longitude,
      'severity': report.severity,
      'createdBy': report.createdBy,
      'createdAt': report.createdAt.toUtc(),
      'expiresAt': report.expiresAt.toUtc(),
      if (report.nearestEdgeId != null) 'nearestEdgeId': report.nearestEdgeId,
      if (report.photoUrl != null) 'photoUrl': report.photoUrl,
      'confirmCount': report.confirmCount,
      'dismissCount': report.dismissCount,
      'status': report.status.name,
      'votes': votes,
    });
    await _request(
      'PATCH',
      _buildUri('reports/${report.id}'),
      body: {'fields': fields},
    );
  }

  @override
  Future<void> upsertVote(
    String reportId,
    String userId, {
    required bool stillThere,
    required DateTime updatedAt,
  }) async {
    final fields = toFirestoreFields({
      'stillThere': stillThere,
      'updatedAt': updatedAt.toUtc(),
    });
    await _request(
      'PATCH',
      _buildUri('reports/$reportId/votes/$userId'),
      body: {'fields': fields},
    );
  }

  @override
  Future<void> markReportResolved(
    String reportId, {
    required String resolvedBy,
    required DateTime resolvedAt,
  }) async {
    final fields = toFirestoreFields({
      'status': ReportStatus.resolved.name,
      'resolvedBy': resolvedBy,
      'resolvedAt': resolvedAt.toUtc(),
    });
    await _request(
      'PATCH',
      _buildUri('reports/$reportId', {
        'updateMask.fieldPaths': ['status', 'resolvedBy', 'resolvedAt'],
      }),
      body: {'fields': fields},
    );
  }

  @override
  Future<List<Place>> fetchPlaces() async {
    final json = await _request('GET', _buildUri('places'));
    final docs = json?['documents'];
    if (docs is! List) return const [];

    final places = <Place>[];
    for (final doc in docs) {
      if (doc is! Map<String, dynamic>) continue;
      final fields = doc['fields'];
      if (fields is! Map<String, dynamic>) continue;
      final map = fromFirestoreFields(fields);
      final name = doc['name'] as String? ?? '';
      final docId = name.isNotEmpty
          ? name.split('/').last
          : map['id'] as String?;
      if (docId == null || docId.isEmpty) continue;
      final place = _placeFromMap(docId, map);
      if (place != null) places.add(place);
    }
    return places;
  }

  @override
  Future<void> upsertPlacePulse(String placeId, PlacePulse pulse) async {
    final pulseMap = <String, dynamic>{
      'updatedAt': pulse.updatedAt.toUtc(),
      if (pulse.occupancyPercent != null)
        'occupancyPercent': pulse.occupancyPercent,
      if (pulse.hasFreeOutlets != null) 'hasFreeOutlets': pulse.hasFreeOutlets,
      if (pulse.isQuiet != null) 'isQuiet': pulse.isQuiet,
      if (pulse.queueMinutes != null) 'queueMinutes': pulse.queueMinutes,
    };
    await _request(
      'PATCH',
      _buildUri('places/$placeId', {
        'updateMask.fieldPaths': ['pulse'],
      }),
      body: {
        'fields': toFirestoreFields({'pulse': pulseMap}),
      },
    );
  }

  @override
  Future<List<Review>> fetchReviews(String placeId) async {
    final json = await _request('GET', _buildUri('places/$placeId/reviews'));
    final docs = json?['documents'];
    if (docs is! List) return const [];

    final reviews = <Review>[];
    for (final doc in docs) {
      if (doc is! Map<String, dynamic>) continue;
      final fields = doc['fields'];
      if (fields is! Map<String, dynamic>) continue;
      final map = fromFirestoreFields(fields);
      final name = doc['name'] as String? ?? '';
      final docId = name.isNotEmpty
          ? name.split('/').last
          : map['id'] as String?;
      if (docId == null || docId.isEmpty) continue;
      final review = _reviewFromMap(docId, map);
      if (review != null) reviews.add(review);
    }
    reviews.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return reviews;
  }

  @override
  Future<void> addReview(String placeId, Review review) async {
    final fields = toFirestoreFields({
      'id': review.id,
      'placeId': placeId,
      'text': review.text,
      'rating': review.rating,
      'tags': review.tags,
      'createdAt': review.createdAt.toUtc(),
      if (review.photoUrl != null) 'photoUrl': review.photoUrl,
    });
    await _request(
      'PATCH',
      _buildUri('places/$placeId/reviews/${review.id}'),
      body: {'fields': fields},
    );
  }

  @override
  void close() {
    if (_ownsClient) {
      _httpClient.close(force: true);
    }
  }

  /// Dart değerlerini Firestore REST API v1 `fields` biçimine dönüştürür.
  static Map<String, dynamic> toFirestoreFields(Map<String, dynamic> data) => {
    for (final entry in data.entries)
      entry.key: _encodeFirestoreValue(entry.value),
  };

  /// Firestore REST API v1 `fields` nesnesini düz Dart haritasına çözer.
  static Map<String, dynamic> fromFirestoreFields(
    Map<String, dynamic> fields,
  ) => {
    for (final entry in fields.entries)
      if (entry.value is Map<String, dynamic>)
        entry.key: _decodeFirestoreValue(entry.value as Map<String, dynamic>),
  };

  static Map<String, dynamic> _encodeFirestoreValue(Object? value) {
    if (value == null) return const {'nullValue': null};
    if (value is bool) return {'booleanValue': value};
    if (value is int) return {'integerValue': value.toString()};
    if (value is double) return {'doubleValue': value};
    if (value is DateTime) {
      return {'timestampValue': value.toUtc().toIso8601String()};
    }
    if (value is String) return {'stringValue': value};
    if (value is List) {
      return {
        'arrayValue': {
          'values': [for (final item in value) _encodeFirestoreValue(item)],
        },
      };
    }
    if (value is Map) {
      return {
        'mapValue': {
          'fields': {
            for (final entry in value.entries)
              entry.key.toString(): _encodeFirestoreValue(entry.value),
          },
        },
      };
    }
    return {'stringValue': value.toString()};
  }

  static Object? _decodeFirestoreValue(Map<String, dynamic> value) {
    if (value.containsKey('nullValue')) return null;
    if (value.containsKey('booleanValue')) return value['booleanValue'] as bool;
    if (value.containsKey('integerValue')) {
      return int.tryParse(value['integerValue'].toString()) ?? 0;
    }
    if (value.containsKey('doubleValue')) {
      return (value['doubleValue'] as num).toDouble();
    }
    if (value.containsKey('timestampValue')) {
      return DateTime.parse(value['timestampValue'] as String).toUtc();
    }
    if (value.containsKey('stringValue')) return value['stringValue'] as String;
    if (value.containsKey('arrayValue')) {
      final raw = value['arrayValue'];
      if (raw is Map<String, dynamic> && raw['values'] is List) {
        return [
          for (final item in raw['values'] as List)
            if (item is Map<String, dynamic>) _decodeFirestoreValue(item),
        ];
      }
      return const <Object?>[];
    }
    if (value.containsKey('mapValue')) {
      final raw = value['mapValue'];
      if (raw is Map<String, dynamic> &&
          raw['fields'] is Map<String, dynamic>) {
        return fromFirestoreFields(raw['fields'] as Map<String, dynamic>);
      }
      return const <String, dynamic>{};
    }
    return null;
  }

  static Report? _reportFromMap(String id, Map<String, dynamic> map) {
    final typeName = map['type'] as String?;
    final lat = (map['lat'] as num?)?.toDouble();
    final lng = (map['lng'] as num?)?.toDouble();
    final severity = (map['severity'] as num?)?.toInt();
    final createdBy = map['createdBy'] as String?;
    final createdAt = _asUtcDateTime(map['createdAt']);
    final expiresAt = _asUtcDateTime(map['expiresAt']);
    if (typeName == null ||
        lat == null ||
        lng == null ||
        severity == null ||
        severity < 1 ||
        severity > 5 ||
        createdBy == null ||
        createdAt == null ||
        expiresAt == null) {
      return null;
    }

    final type = ReportType.values.cast<ReportType?>().firstWhere(
      (t) => t?.name == typeName,
      orElse: () => null,
    );
    if (type == null) return null;

    final statusName = map['status'] as String? ?? ReportStatus.active.name;
    final status = statusName == ReportStatus.resolved.name
        ? ReportStatus.resolved
        : ReportStatus.active;

    return Report(
      id: id,
      type: type,
      position: LatLng(lat, lng),
      severity: severity,
      createdBy: createdBy,
      createdAt: createdAt,
      expiresAt: expiresAt,
      nearestEdgeId: map['nearestEdgeId'] as String?,
      photoUrl: map['photoUrl'] as String?,
      confirmCount: (map['confirmCount'] as num?)?.toInt() ?? 1,
      dismissCount: (map['dismissCount'] as num?)?.toInt() ?? 0,
      status: status,
    );
  }

  static Place? _placeFromMap(String id, Map<String, dynamic> map) {
    final name = map['name'] as String?;
    final categoryName = map['category'] as String?;
    final lat = (map['lat'] as num?)?.toDouble();
    final lng = (map['lng'] as num?)?.toDouble();
    if (name == null || categoryName == null || lat == null || lng == null) {
      return null;
    }
    final category = PlaceCategory.values.cast<PlaceCategory?>().firstWhere(
      (c) => c?.name == categoryName,
      orElse: () => null,
    );
    if (category == null) return null;

    final pulseRaw = map['pulse'];
    PlacePulse? pulse;
    if (pulseRaw is Map<String, dynamic>) {
      final updatedAt = _asUtcDateTime(pulseRaw['updatedAt']);
      if (updatedAt != null) {
        pulse = PlacePulse(
          updatedAt: updatedAt,
          occupancyPercent: (pulseRaw['occupancyPercent'] as num?)?.toInt(),
          hasFreeOutlets: pulseRaw['hasFreeOutlets'] as bool?,
          isQuiet: pulseRaw['isQuiet'] as bool?,
          queueMinutes: (pulseRaw['queueMinutes'] as num?)?.toInt(),
        );
      }
    }

    return Place(
      id: id,
      name: name,
      category: category,
      position: LatLng(lat, lng),
      nodeId: map['nodeId'] as String?,
      avgRating: (map['avgRating'] as num?)?.toDouble(),
      dailyMenu: [
        for (final item in (map['dailyMenu'] as List? ?? const []))
          item.toString(),
      ],
      hourlyEstimate: [
        for (final item in (map['hourlyEstimate'] as List? ?? const []))
          if (item is num) item.toInt(),
      ],
      pulse: pulse,
    );
  }

  static Review? _reviewFromMap(String id, Map<String, dynamic> map) {
    final text = map['text'] as String?;
    final rating = (map['rating'] as num?)?.toInt();
    final createdAt = _asUtcDateTime(map['createdAt']);
    if (text == null ||
        rating == null ||
        rating < 1 ||
        rating > 5 ||
        createdAt == null) {
      return null;
    }
    return Review(
      id: id,
      text: text,
      rating: rating,
      createdAt: createdAt,
      tags: [
        for (final item in (map['tags'] as List? ?? const [])) item.toString(),
      ],
      photoUrl: map['photoUrl'] as String?,
    );
  }

  static DateTime? _asUtcDateTime(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String && raw.isNotEmpty) {
      return DateTime.tryParse(raw)?.toUtc();
    }
    return null;
  }
}
