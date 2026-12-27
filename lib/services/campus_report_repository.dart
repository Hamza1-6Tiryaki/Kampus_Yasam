import 'dart:async';

import '../config/app_config.dart';
import '../contracts/contracts.dart';
import 'firestore_sync_adapter.dart';
import 'gamification_service.dart';
import 'session_service_impl.dart';

/// İki farklı [CampusReportRepository] örneğinin (ör. Telefon 1 ve Telefon 2)
/// bellek içi ortak durumu paylaşmasını ve isteğe bağlı olarak
/// [RemoteSyncAdapter] ile canlı senkronize olmasını sağlayan depo.
class SharedCampusStore {
  SharedCampusStore({
    DateTime Function()? clock,
    RemoteSyncAdapter? syncAdapter,
    this.gamification,
  }) : _clock = clock ?? (() => DateTime.now().toUtc()),
       syncAdapter = syncAdapter ?? const OfflineNoopSyncAdapter();

  final DateTime Function() _clock;
  final RemoteSyncAdapter syncAdapter;
  final GamificationService? gamification;

  final StreamController<void> _changes = StreamController<void>.broadcast(
    sync: true,
  );
  final Map<String, Report> _reports = {};
  final Map<String, Map<String, bool>> _votes = {};
  final Map<String, Set<String>> _creditedConfirmVoters = {};

  int _nextId = 1;
  Timer? _pollTimer;

  /// Her zaman UTC zaman damgası döndürür.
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

  /// Belirli bir kullanıcının ihbar üzerindeki mevcut oyunu döndürür
  /// (`true`: Var, `false`: Temizlendi, `null`: Oy vermedi).
  bool? userVoteFor(String reportId, String userId) =>
      _votes[reportId]?[userId];

  /// İhbarın mevcut tüm oylarının kopyasını döndürür.
  Map<String, bool> votesFor(String reportId) =>
      Map<String, bool>.unmodifiable(_votes[reportId] ?? const {});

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

  /// Uzak Firestore REST API'sinden güncel ihbarları çekip yerel durumla
  /// birleştirir. Adaptör yapılandırılmamışsa veya çevrimdışıysa sessizce
  /// çıkar.
  Future<void> syncFromRemote() async {
    if (!syncAdapter.isConfigured) return;
    final remoteRecords = await syncAdapter.fetchActiveReports();
    if (remoteRecords.isEmpty) return;

    var changed = false;
    for (final record in remoteRecords) {
      final remote = record.report;
      final existing = _reports[remote.id];
      final mergedVotes = <String, bool>{
        ...?_votes[remote.id],
        ...record.votes,
      };
      if (mergedVotes.isEmpty) {
        mergedVotes[remote.createdBy] = true;
      }

      final confirms = mergedVotes.values.where((v) => v).length;
      final dismisses = mergedVotes.length - confirms;
      final resolved =
          remote.status == ReportStatus.resolved ||
          existing?.status == ReportStatus.resolved ||
          dismisses >= AppConfig.dismissResolveThreshold;

      final merged = remote.copyWith(
        confirmCount: confirms > remote.confirmCount
            ? confirms
            : remote.confirmCount,
        dismissCount: dismisses > remote.dismissCount
            ? dismisses
            : remote.dismissCount,
        status: resolved ? ReportStatus.resolved : ReportStatus.active,
      );

      _votes[remote.id] = mergedVotes;
      _reports[remote.id] = merged;
      changed = true;
    }

    if (changed) {
      _notify();
    }
  }

  /// Canlı iki-telefon senkronizasyonu için periyodik uzak yoklamayı başlatır.
  void startRemotePolling({Duration interval = const Duration(seconds: 4)}) {
    if (!syncAdapter.isConfigured) return;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(interval, (_) {
      unawaited(syncFromRemote());
    });
  }

  void stopRemotePolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// Süresi dolmuş ihbarları bellekten temizler ve dinleyicilere bildirir.
  void purgeExpired() {
    final now = nowUtc();
    final expiredIds = [
      for (final entry in _reports.entries)
        if (!now.isBefore(entry.value.expiresAt)) entry.key,
    ];
    if (expiredIds.isEmpty) return;
    for (final id in expiredIds) {
      _reports.remove(id);
      _votes.remove(id);
      _creditedConfirmVoters.remove(id);
    }
    _notify();
  }

  /// Demo sunumu arasında tüm ihbarları ve oy geçmişini temizler.
  void resetDemoReports() {
    _reports.clear();
    _votes.clear();
    _creditedConfirmVoters.clear();
    _notify();
  }

  void _notify() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  void dispose() {
    stopRemotePolling();
    if (!_changes.isClosed) {
      _changes.close();
    }
    syncAdapter.close();
  }
}

/// [ReportRepository] uygulaması: Waze tarzı oylama, TTL ve görevli çözümü.
///
/// Kurallar (`docs/SOZLESME.md` ve `AGENTS.md`):
/// - Tüm zaman damgaları UTC'dir.
/// - `confirmCount` 1'den başlar (ihbarı açan kişi otomatik "Var" oyu verir).
/// - [Report.verifyThreshold] (2) hiçbir modda düşürülmez.
/// - Kullanıcı başına tek oy: tekrar oylamak eski oyu günceller; ihbarı açan
///   kişi tekrar "Var" dese de `confirmCount` 2 olmaz.
/// - 2 farklı kullanıcı "Temizlendi" (`stillThere: false`) derse ihbar kapanır.
/// - `resolve(reportId)` yalnızca [UserRole.staff] için izin verir; aksi
///   hâlde [NotAllowedException] fırlatır ve çözümde ihbar sahibine görevli
///   çözüm bonusu kazandırır.
class CampusReportRepository implements ReportRepository {
  CampusReportRepository({
    required SessionService session,
    SharedCampusStore? store,
    DateTime Function()? clock,
    RemoteSyncAdapter? syncAdapter,
    GamificationService? gamification,
  }) : _session = session,
       _store =
           store ??
           SharedCampusStore(
             clock: clock,
             syncAdapter: syncAdapter,
             gamification: gamification,
           ),
       _ownsStore = store == null,
       _gamification = gamification ?? store?.gamification {
    if (session is SessionServiceImpl) {
      _cachedRole = session.currentRole;
    }
    _roleSub = session.watchRole().listen((role) {
      _cachedRole = role;
    });
  }

  final SessionService _session;
  final SharedCampusStore _store;
  final bool _ownsStore;
  final GamificationService? _gamification;

  UserRole? _cachedRole;
  StreamSubscription<UserRole>? _roleSub;

  SharedCampusStore get store => _store;

  String get _currentUserId => _session.userId;

  Future<UserRole> _resolveCurrentRole() async {
    final session = _session;
    if (session is SessionServiceImpl) {
      return session.currentRole;
    }
    if (_cachedRole != null) {
      return _cachedRole!;
    }
    final role = await session.watchRole().first;
    _cachedRole = role;
    return role;
  }

  @override
  Stream<List<Report>> watchActive() => _store.watchActive();

  @override
  Future<String> submit(ReportDraft draft) async {
    if (draft.severity < 1 || draft.severity > 5) {
      throw RangeError.range(
        draft.severity,
        1,
        5,
        'severity',
        'İhbar şiddeti 1 ile 5 arasında olmalıdır.',
      );
    }

    final uid = _currentUserId;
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
      expiresAt: now.add(draft.type.ttl),
      confirmCount: 1,
      dismissCount: 0,
      status: ReportStatus.active,
    );

    _store._votes[id] = initialVotes;
    _store._reports[id] = report;
    _store._notify();

    _gamification?.recordNewReport(uid, type: draft.type);

    await _store.syncAdapter.upsertReport(report, initialVotes);
    await _store.syncAdapter.upsertVote(
      id,
      uid,
      stillThere: true,
      updatedAt: now,
    );

    return id;
  }

  @override
  Future<void> vote(String reportId, {required bool stillThere}) async {
    final existing = _store._reports[reportId];
    if (existing == null) {
      throw StateError('İhbar bulunamadı: $reportId');
    }

    final uid = _currentUserId;
    final now = _store.nowUtc();
    final votes = _store._votes[reportId] ??= {existing.createdBy: true};
    final previousVote = votes[uid];
    votes[uid] = stillThere;

    final confirms = votes.values.where((v) => v).length;
    final dismisses = votes.length - confirms;
    final nextStatus =
        existing.status == ReportStatus.resolved ||
            dismisses >= Report.verifyThreshold
        ? ReportStatus.resolved
        : ReportStatus.active;

    final updated = existing.copyWith(
      confirmCount: confirms,
      dismissCount: dismisses,
      status: nextStatus,
    );

    _store._reports[reportId] = updated;
    _store._notify();

    // Doğrulama puanı yalnızca başka kullanıcıların ilk "Var" oyunda verilir.
    if (stillThere && uid != existing.createdBy && previousVote != true) {
      final credited = _store._creditedConfirmVoters.putIfAbsent(
        reportId,
        () => <String>{},
      );
      if (credited.add(uid)) {
        _gamification?.recordConfirmVote(uid);
      }
    }

    await _store.syncAdapter.upsertVote(
      reportId,
      uid,
      stillThere: stillThere,
      updatedAt: now,
    );
    await _store.syncAdapter.upsertReport(updated, votes);
  }

  @override
  Future<void> resolve(String reportId) async {
    final role = await _resolveCurrentRole();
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

    final now = _store.nowUtc();
    final resolved = existing.copyWith(status: ReportStatus.resolved);
    _store._reports[reportId] = resolved;
    _store._notify();

    _gamification?.recordStaffResolvedBonus(existing.createdBy);

    await _store.syncAdapter.markReportResolved(
      reportId,
      resolvedBy: _currentUserId,
      resolvedAt: now,
    );
  }

  /// Belirli bir ihbarda aktif kullanıcının verdiği oyu döndürür.
  bool? currentUserVoteFor(String reportId) =>
      _store.userVoteFor(reportId, _currentUserId);

  /// Uzak sunucudan güncel ihbarları çeker.
  Future<void> syncFromRemote() => _store.syncFromRemote();

  /// Demo sunumu arasında tüm ihbarları sıfırlar.
  void resetDemoReports() => _store.resetDemoReports();

  Future<void> dispose() async {
    await _roleSub?.cancel();
    if (_ownsStore) {
      _store.dispose();
    }
  }
}
