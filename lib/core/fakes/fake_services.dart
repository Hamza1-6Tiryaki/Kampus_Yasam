import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../../contracts/contracts.dart';

/// Bellekteki ortak veri. Aynı nesneye bağlı iki kullanıcı, iki telefonu
/// taklit eder: `FakeReportRepository(backend, 'telefon1')`.
class FakeBackend {
  FakeBackend({DateTime Function()? clock})
    : now = clock ?? (() => DateTime.now().toUtc());

  final DateTime Function() now;
  final _changes = StreamController<void>.broadcast(sync: true);
  final _reports = <String, Report>{};
  final _votes = <String, Map<String, bool>>{};
  final _reviews = <String, List<Review>>{};
  final _places = <String, Place>{for (final p in samplePlaces) p.id: p};
  int _nextId = 0;

  String _newId(String prefix) => '$prefix${_nextId++}';

  /// Önce güncel değeri, sonra her değişikliği yayınlar.
  Stream<T> _watch<T>(T Function() read) => Stream.multi((out) {
    out.add(read());
    final sub = _changes.stream.listen((_) => out.add(read()));
    // Future döndürmek widget testlerinde `.first` çağrısını kilitler.
    out.onCancel = () {
      sub.cancel();
    };
  });
}

class FakeReportRepository implements ReportRepository {
  FakeReportRepository(this._db, this.userId, {this.role = UserRole.student});

  final FakeBackend _db;
  final String userId;
  final UserRole role;

  @override
  Stream<List<Report>> watchActive() => Stream.multi((out) {
    Timer? expiry;
    void emit() {
      final now = _db.now();
      final active = [
        for (final r in _db._reports.values)
          if (r.isActiveAt(now)) r,
      ];
      out.add(active);
      expiry?.cancel();
      expiry = null;
      if (active.isEmpty) return;
      final next = active
          .map((r) => r.expiresAt)
          .reduce((a, b) => a.isBefore(b) ? a : b);
      expiry = Timer(next.difference(now), emit);
    }

    final sub = _db._changes.stream.listen((_) => emit());
    out.onCancel = () {
      expiry?.cancel();
      sub.cancel();
    };
    emit();
  });

  @override
  Future<String> submit(ReportDraft draft) async {
    final id = _db._newId('r');
    final now = _db.now();
    _db._votes[id] = {userId: true};
    _db._reports[id] = Report(
      id: id,
      type: draft.type,
      position: draft.position,
      severity: draft.severity,
      nearestEdgeId: draft.nearestEdgeId,
      photoUrl: draft.photoPath,
      createdBy: userId,
      createdAt: now,
      expiresAt: now.add(draft.type.ttl),
    );
    _db._changes.add(null);
    return id;
  }

  @override
  Future<void> vote(String reportId, {required bool stillThere}) async {
    final votes = _db._votes[reportId]!..[userId] = stillThere;
    final confirms = votes.values.where((v) => v).length;
    final dismisses = votes.length - confirms;
    _db._reports[reportId] = _db._reports[reportId]!.copyWith(
      confirmCount: confirms,
      dismissCount: dismisses,
      status: dismisses >= Report.verifyThreshold
          ? ReportStatus.resolved
          : null,
    );
    _db._changes.add(null);
  }

  @override
  Future<void> resolve(String reportId) async {
    if (role != UserRole.staff) {
      throw const NotAllowedException('Bu işlem için görevli olmalısın.');
    }
    _db._reports[reportId] = _db._reports[reportId]!.copyWith(
      status: ReportStatus.resolved,
    );
    _db._changes.add(null);
  }
}

class FakePlaceRepository implements PlaceRepository {
  FakePlaceRepository(this._db);

  final FakeBackend _db;

  @override
  Stream<List<Place>> watchPlaces() =>
      _db._watch(() => [..._db._places.values]);

  @override
  Stream<List<Review>> watchReviews(String placeId) =>
      _db._watch(() => [...?_db._reviews[placeId]]);

  @override
  Future<void> submitPulse(String placeId, PlacePulse pulse) async {
    final p = _db._places[placeId]!;
    _db._places[placeId] = Place(
      id: p.id,
      name: p.name,
      category: p.category,
      position: p.position,
      nodeId: p.nodeId,
      avgRating: p.avgRating,
      dailyMenu: p.dailyMenu,
      hourlyEstimate: p.hourlyEstimate,
      pulse: pulse,
    );
    _db._changes.add(null);
  }

  @override
  Future<void> addReview(String placeId, ReviewDraft draft) async {
    (_db._reviews[placeId] ??= []).insert(
      0,
      Review(
        id: _db._newId('y'),
        text: draft.text,
        rating: draft.rating,
        tags: draft.tags,
        photoUrl: draft.photoPath,
        createdAt: _db.now(),
      ),
    );
    _db._changes.add(null);
  }
}

class FakePhotoCapture implements PhotoCapture {
  const FakePhotoCapture([
    this.result = const PhotoResult(PhotoCheck.accepted, labels: ['Ice']),
  ]);

  final PhotoResult result;

  @override
  Future<PhotoResult> captureAndCheck() async => result;
}

class FakeVoiceGuide implements VoiceGuide {
  final spoken = <String>[];

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async {}
}

class FakeLocationSource implements LocationSource {
  const FakeLocationSource(this.position);

  final LatLng position;

  @override
  Stream<LatLng> watchPosition() => Stream.value(position);
}

class FakeSessionService implements SessionService {
  const FakeSessionService(this.userId, this.role);

  @override
  final String userId;
  final UserRole role;

  @override
  Stream<UserRole> watchRole() => Stream.value(role);
}

/// Yer tutucu mekânlar; konumlar gerçek değildir. Kişi 4'ün verisi gelince
/// kaldırılacak. nodeId'ler campus_graph.json örneğiyle eşleşir.
const samplePlaces = [
  Place(
    id: 'ornek-yurt',
    name: 'Örnek Yurt',
    category: PlaceCategory.dormitory,
    position: LatLng(39.9000, 41.2400),
    nodeId: 'n1',
  ),
  Place(
    id: 'ornek-kutuphane',
    name: 'Örnek Kütüphane',
    category: PlaceCategory.library,
    position: LatLng(39.9030, 41.2460),
    nodeId: 'n4',
  ),
  Place(
    id: 'ornek-yemekhane',
    name: 'Örnek Yemekhane',
    category: PlaceCategory.dining,
    position: LatLng(39.9000, 41.2440),
    nodeId: 'n3',
  ),
  Place(
    id: 'ornek-durak',
    name: 'Örnek Ring Durağı',
    category: PlaceCategory.ringStop,
    position: LatLng(39.9030, 41.2420),
    nodeId: 'n2',
  ),
];
