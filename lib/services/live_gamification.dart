import '../contracts/contracts.dart';
import 'gamification_service.dart';
import 'live_backend.dart';

/// Sunucudaki (`my_gamification_stats` RPC) veya çevrimdışı yerel ihbar/puan
/// verilerinden [UserGamificationStats] üreten yardımcı servis.
class GamificationStatsLoader {
  GamificationStatsLoader._();

  /// Supabase canlı oturumundan puan ve rozet sayaçlarını okur.
  /// Çevrimdışıysa veya sunucu hatası olursa `null` döner (ekran çökmez).
  static Future<UserGamificationStats?> fetchLive(LiveBackend backend) async {
    final userId = backend.userId;
    if (userId == null) return null;
    try {
      final raw = await backend.call('my_gamification_stats', const {});
      if (raw is! Map) return null;
      return UserGamificationStats(
        userId: userId,
        points: (raw['points'] as num?)?.toInt() ?? 0,
        hazardReportCount: (raw['hazardReportCount'] as num?)?.toInt() ?? 0,
        totalReportCount: (raw['totalReportCount'] as num?)?.toInt() ?? 0,
        confirmVoteCount: (raw['confirmVoteCount'] as num?)?.toInt() ?? 0,
        placePulseCount: (raw['placePulseCount'] as num?)?.toInt() ?? 0,
        reviewCount: (raw['reviewCount'] as num?)?.toInt() ?? 0,
        staffResolvedBonusCount:
            (raw['staffResolvedBonusCount'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  /// Sunucu kapalıyken / yerel modda aktif ihbar listesinden anlık puan ve
  /// rozet özetini hesaplar.
  static UserGamificationStats deriveLocal({
    required String userId,
    required List<Report> activeReports,
    int placePulseCount = 0,
    int reviewCount = 0,
  }) {
    final service = GamificationService();
    for (final report in activeReports) {
      if (report.createdBy == userId) {
        service.recordNewReport(userId, type: report.type);
      }
    }
    for (var i = 0; i < placePulseCount; i++) {
      service.recordPlacePulse(userId);
    }
    for (var i = 0; i < reviewCount; i++) {
      service.recordReview(userId);
    }
    final stats = service.statsFor(userId);
    service.dispose();
    return stats;
  }
}
