import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../contracts/contracts.dart';
import 'live_backend.dart';

/// Bütün telefonların paylaştığı ihbarlar. Bağlantı kesilirse son bilinen
/// liste kalır, yazma işlemleri hata verir.
class LiveReportRepository implements ReportRepository {
  LiveReportRepository(this._backend, {DateTime Function()? clock})
    : _now = clock ?? (() => DateTime.now().toUtc()) {
    _changes = _backend
        .watchChanges()
        .where((t) => t == LiveTable.reports)
        .listen((_) => _refresh());
    _refresh();
  }

  final LiveBackend _backend;
  final DateTime Function() _now;
  final _updates = StreamController<void>.broadcast();
  late final StreamSubscription<LiveTable> _changes;

  /// İlk okuma sonuçlanana kadar null.
  List<Report>? _reports;
  int _latestRequest = 0;
  int _latestSuccess = 0;

  Future<void> _refresh() async {
    final request = ++_latestRequest;
    List<Report>? fresh;
    try {
      fresh = [
        for (final row in await _backend.fetch(LiveTable.reports))
          _parseReport(row),
      ];
    } catch (_) {
      // Durum watchConnected ile ekranda gösterilir.
    }
    if (_updates.isClosed) return;
    if (fresh != null) {
      // Geç gelen eski cevap yenisini ezmesin.
      if (request < _latestSuccess) return;
      _latestSuccess = request;
      _reports = fresh;
    } else if (_reports == null && request == _latestRequest) {
      _reports = const [];
    } else {
      return;
    }
    _updates.add(null);
  }

  @override
  Stream<List<Report>> watchActive() => Stream.multi((out) {
    Timer? expiry;
    void emit() {
      final reports = _reports;
      if (reports == null) return;
      final now = _now();
      final active = [
        for (final r in reports)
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

    final sub = _updates.stream.listen((_) => emit(), onDone: out.close);
    out.onCancel = () {
      expiry?.cancel();
      sub.cancel();
    };
    emit();
  });

  @override
  Future<String> submit(ReportDraft draft) async {
    final photo = draft.photoPath;
    final id = await _backend.call('submit_report', {
      'p_type': draft.type.name,
      'p_lat': draft.position.latitude,
      'p_lng': draft.position.longitude,
      'p_severity': draft.severity,
      'p_nearest_edge_id': draft.nearestEdgeId,
      // Telefondaki dosya yolu başka telefonda açılmaz.
      'p_photo_url': photo != null && photo.startsWith('https://')
          ? photo
          : null,
    });
    await _refresh();
    return id! as String;
  }

  @override
  Future<void> vote(String reportId, {required bool stillThere}) async {
    await _backend.call('vote_report', {
      'p_report_id': reportId,
      'p_still_there': stillThere,
    });
    await _refresh();
  }

  @override
  Future<void> resolve(String reportId) async {
    await _backend.call('resolve_report', {'p_report_id': reportId});
    await _refresh();
  }

  static Report _parseReport(Map<String, dynamic> row) => Report(
    id: row['id'] as String,
    type: ReportType.values.byName(row['type'] as String),
    position: LatLng(
      (row['lat'] as num).toDouble(),
      (row['lng'] as num).toDouble(),
    ),
    severity: row['severity'] as int,
    nearestEdgeId: row['nearest_edge_id'] as String?,
    photoUrl: row['photo_url'] as String?,
    createdBy: row['created_by'] as String,
    createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
    expiresAt: DateTime.parse(row['expires_at'] as String).toUtc(),
    confirmCount: row['confirm_count'] as int,
    dismissCount: row['dismiss_count'] as int,
    status: ReportStatus.values.byName(row['status'] as String),
  );

  Future<void> dispose() async {
    await _changes.cancel();
    await _updates.close();
  }
}
