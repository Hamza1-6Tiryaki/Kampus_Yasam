import '../contracts/contracts.dart';
import 'gamification_service.dart';
import 'live_backend.dart';

/// Sunucudan gerçek Kampüs Puanı ve rozet özetini yükler; çevrimdışı veya
/// yerel modda eldeki veriden güvenli yerel özet üretir.
class GamificationStatsLoader {
  const GamificationStatsLoader._();

  static const String statsRpc = 'my_gamification_stats';

  /// Sunucudaki `my_gamification_stats` RPC sonucunu okur. Oturum yoksa veya
  /// ağ erişilemiyorsa çökmeden `null` döner.
  static Future<UserGamificationStats?> fetchLive(LiveBackend backend) async {
    final userId = backend.userId;
    if (userId == null || userId.isEmpty) return null;
    try {
      final raw = await backend.call(statsRpc, const {});
      if (raw is! Map) return null;
      return UserGamificationStats(
        userId: (raw['userId'] as String?) ?? userId,
        points: _asInt(raw['points']),
        hazardReportCount: _asInt(raw['hazardReportCount']),
        totalReportCount: _asInt(raw['totalReportCount']),
        confirmVoteCount: _asInt(raw['confirmVoteCount']),
        placePulseCount: _asInt(raw['placePulseCount']),
        reviewCount: _asInt(raw['reviewCount']),
        staffResolvedBonusCount: _asInt(raw['staffResolvedBonusCount']),
      );
    } catch (_) {
      return null;
    }
  }

  /// Yerel veya çevrimdışı modda mevcut ihbar ve yorumlardan puan/rozet
  /// özetini türetir.
  static UserGamificationStats deriveLocal({
    required String userId,
    required List<Report> reports,
    List<Review> reviews = const [],
  }) {
    final service = GamificationService();
    try {
      for (final report in reports) {
        if (report.createdBy != userId) continue;
        service.recordNewReport(userId, type: report.type);
        if (report.status == ReportStatus.resolved && report.dismissCount < 2) {
          service.recordStaffResolvedBonus(userId);
        }
      }
      for (final _ in reviews) {
        service.recordReview(userId);
      }
      return service.statsFor(userId);
    } finally {
      service.dispose();
    }
  }

  static int _asInt(Object? value) => switch (value) {
    final int v => v,
    final num v => v.toInt(),
    final String v => int.tryParse(v) ?? 0,
    _ => 0,
  };
}
