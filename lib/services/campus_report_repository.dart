import 'dart:async';

import '../contracts/contracts.dart';

/// Sunucusuz çalışırken ihbarların bellekteki deposu. Testlerde birden çok
/// "telefon" aynı depoyu paylaşır.
class SharedCampusStore {
  SharedCampusStore({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  final DateTime Function() _clock;

  final StreamController<void> _changes = StreamController<void>.broadcast(
    sync: true,
  );
  final Map<String, Report> _reports = {};
  final Map<String, Map<String, bool>> _votes = {};
  final _lastConfirmer = <String, String>{};

  int _nextId = 1;

  DateTime nowUtc() => _clock().toUtc();

  String _generateReportId() =>
      'rep_${nowUtc().millisecondsSinceEpoch}_${_nextId++}';

  List<Report> activeReports() {
    final now = nowUtc();
    final active = [
      for (final report in _reports.values)
        if (report.isActiveAt(now)) report,
    ];
    active.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return active;
  }

  Report? reportById(String reportId) => _reports[reportId];

  /// Bir ihbarın süresi dolunca listeyi kendiliğinden yeniden yayınlar.
  Stream<List<Report>> watchActive() => Stream.multi((out) {
    Timer? expiry;
    void emit() {
      final active = activeReports();
      out.add(active);
      expiry?.cancel();
      expiry = null;
      if (active.isEmpty) return;
      final next = active
          .map((r) => r.expiresAt)
          .reduce((a, b) => a.isBefore(b) ? a : b);
      expiry = Timer(next.difference(nowUtc()), emit);
    }

    emit();
    if (_changes.isClosed) {
      expiry?.cancel();
      out.close();
      return;
    }
    final sub = _changes.stream.listen((_) => emit(), onDone: out.close);
    out.onCancel = () {
      expiry?.cancel();
      sub.cancel();
    };
  });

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

/// [ReportRepository]'nin sunucusuz hâli; kuralları sunucuyla aynıdır:
/// kişi başına tek oy, 2 onayla doğrulama, 2 "Temizlendi" ile kapanma, yalnızca
/// görevlinin çözmesi.
class CampusReportRepository implements ReportRepository {
  CampusReportRepository({
    required SessionService session,
    SharedCampusStore? store,
  }) : _session = session,
       _store = store ?? SharedCampusStore(),
       _ownsStore = store == null;

  final SessionService _session;
  final SharedCampusStore _store;
  final bool _ownsStore;

  SharedCampusStore get store => _store;

  @override
  Stream<List<Report>> watchActive() => _store.watchActive();

  @override
  Future<String> submit(ReportDraft draft) async {
    final uid = _session.userId;
    final now = _store.nowUtc();
    final id = _store._generateReportId();
    final initialVotes = <String, bool>{uid: true};

    final report = Report(
      id: id,
      type: draft.type,
      position: draft.position,
      severity: draft.severity,
      nearestEdgeId: draft.nearestEdgeId,
      photoUrl: draft.photoPath,
      createdBy: uid,
      createdAt: now,
      expiresAt: now.add(draft.type.pendingTtl),
      confirmCount: 1,
      dismissCount: 0,
      status: ReportStatus.active,
    );

    _store._votes[id] = initialVotes;
    _store._lastConfirmer[id] = uid;
    _store._reports[id] = report;
    _store._notify();

    return id;
  }

  @override
  Future<void> vote(String reportId, {required bool stillThere}) async {
    final existing = _store._reports[reportId];
    if (existing == null) {
      throw StateError('İhbar bulunamadı: $reportId');
    }

    final uid = _session.userId;
    final votes = _store._votes[reportId] ??= {existing.createdBy: true};
    votes[uid] = stillThere;

    final confirms = votes.values.where((v) => v).length;
    final dismisses = votes.length - confirms;
    final nextStatus =
        existing.status == ReportStatus.resolved ||
            dismisses >= Report.verifyThreshold
        ? ReportStatus.resolved
        : ReportStatus.active;

    // Onaylandıkça süresi tazelenir; aynı kişi art arda uzatamaz.
    final refreshes =
        stillThere &&
        confirms >= Report.verifyThreshold &&
        existing.type != ReportType.ringSighting &&
        _store._lastConfirmer[reportId] != uid;
    if (stillThere) _store._lastConfirmer[reportId] = uid;
    final refreshed = _store.nowUtc().add(existing.type.ttl);

    final updated = existing.copyWith(
      confirmCount: confirms,
      dismissCount: dismisses,
      status: nextStatus,
      expiresAt: refreshes && refreshed.isAfter(existing.expiresAt)
          ? refreshed
          : existing.expiresAt,
    );

    _store._reports[reportId] = updated;
    _store._notify();
  }

  @override
  Future<void> resolve(String reportId) async {
    final role = await _session.watchRole().first;
    if (role != UserRole.staff) {
      throw const NotAllowedException('Bu işlem için görevli olmalısın.');
    }

    final existing = _store._reports[reportId];
    if (existing == null) {
      throw StateError('İhbar bulunamadı: $reportId');
    }

    if (existing.status == ReportStatus.resolved) {
      return;
    }

    final resolved = existing.copyWith(status: ReportStatus.resolved);
    _store._reports[reportId] = resolved;
    _store._notify();
  }

  Future<void> dispose() async {
    if (_ownsStore) {
      _store.dispose();
    }
  }
}
