import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../config/app_config.dart';
import '../contracts/contracts.dart';
import 'live_backend.dart';
import 'media_service.dart';
import 'report_outbox.dart';

/// Bütün telefonların paylaştığı ihbarlar. Bağlantı kesilirse son bilinen
/// liste kalır; yeni ihbar [ReportOutbox] içinde bekler, diğer yazma işlemleri
/// hata verir.
class LiveReportRepository implements ReportRepository {
  LiveReportRepository(
    this._backend, {
    DateTime Function()? clock,
    this.outbox,
    this.media,
  }) : _now = clock ?? (() => DateTime.now().toUtc()) {
    _changes = _backend
        .watchChanges()
        .where((t) => t == LiveTable.reports)
        .listen((_) => _refresh());
    _refresh();
  }

  final LiveBackend _backend;
  final ReportOutbox? outbox;
  final MediaService? media;
  final DateTime Function() _now;
  final _updates = StreamController<void>.broadcast();
  final _outboxResults = StreamController<String>.broadcast();
  bool _flushing = false;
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
      unawaited(_sendQueued(fresh));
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
    // Gönderirken hesap değişirse ihbar yeni hesaba yazılmasın.
    final userId = _backend.userId;
    final String id;
    try {
      id = await _send(draft);
    } on NotAllowedException {
      rethrow;
    } on PostgrestException {
      rethrow; // Sunucuya ulaşıldı; beklemek sonucu değiştirmez.
    } on Exception {
      if (outbox == null || userId == null) rethrow;
      await outbox!.add(
        QueuedReport(draft: draft, userId: userId, queuedAt: _now()),
      );
      throw const ReportQueuedException();
    }
    await _refresh();
    return id;
  }

  /// Bekleyen ihbarların sonucu; kullanıcıya gösterilir.
  Stream<String> watchOutboxResults() => _outboxResults.stream;

  /// Sunucuya ulaşıldığında sıradaki bekleyen ihbarı gönderir. [current]
  /// sunucudan yeni okunan ihbarlardır.
  Future<void> _sendQueued(List<Report> current) async {
    final outbox = this.outbox;
    if (outbox == null || _flushing) return;
    _flushing = true;
    String? result;
    QueuedReport? item;
    try {
      item = (await outbox.itemsOf(_backend.userId)).firstOrNull;
      if (item == null) return;
      result = await _sendQueuedItem(item, current);
      await outbox.remove(item);
    } on NotAllowedException catch (e) {
      // Beklerken oturum kapandıysa ihbar sahibini beklesin.
      if (item == null || _backend.userId != item.userId) return;
      await outbox.remove(item);
      result = 'Bekleyen ihbarın gönderilemedi: ${e.message}';
    } catch (_) {
      // Bağlantı yine koptu; sonraki tazelemede denenir.
    } finally {
      _flushing = false;
    }
    if (result == null || _updates.isClosed) return;
    _outboxResults.add(result);
    await _refresh(); // Sıradaki varsa onu da gönderir.
  }

  Future<String> _sendQueuedItem(
    QueuedReport item,
    List<Report> current,
  ) async {
    final now = _now();
    final draft = item.draft;
    if (now.difference(item.queuedAt) > item.maxAge) {
      return 'Bekleyen ihbarın eskidiği için gönderilmedi.';
    }
    for (final report in current) {
      if (report.type != draft.type ||
          !report.isActiveAt(now) ||
          const Distance()(report.position, draft.position) >
              AppConfig.deduplicationRadiusMeters) {
        continue;
      }
      // Cevabı kaybolan ilk deneme sunucuya ulaşmış olabilir.
      if (report.createdBy != item.userId) {
        await _backend.call('vote_report', {
          'p_report_id': report.id,
          'p_still_there': true,
        });
        return 'Bekleyen ihbarın aynı yerdeki ihbara onay olarak eklendi.';
      }
      return 'Bekleyen ihbarın gönderildi.';
    }
    final photo = draft.photoPath;
    final upload = photo == null || photo.startsWith('https://')
        ? null
        : await media?.uploadPhoto(photo);
    if (_backend.userId != item.userId) {
      throw const NotAllowedException('Hesap değişti.');
    }
    await _send(
      upload == null ? draft : draft.withPhoto(upload.urlOrLocalPath),
    );
    return 'Bekleyen ihbarın gönderildi.';
  }

  Future<String> _send(ReportDraft draft) async {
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
    await _outboxResults.close();
  }
}
