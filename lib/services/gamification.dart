import '../contracts/contracts.dart';
import 'live_backend.dart';

class CampusBadge {
  const CampusBadge({
    required this.title,
    required this.description,
    required this.unlocked,
  });

  final String title;
  final String description;
  final bool unlocked;
}

/// Kullanıcının Kampüs Puanı ve rozetleri. Asıl hesap sunucudadır:
/// 0008_puan_ve_rozetler.sql
class UserGamificationStats {
  const UserGamificationStats({
    this.points = 0,
    this.hazardReportCount = 0,
    this.totalReportCount = 0,
    this.confirmVoteCount = 0,
    this.reviewCount = 0,
  });

  /// Sunucusuz çalışırken ya da bağlantı yokken eldeki ihbarlardan özet.
  factory UserGamificationStats.fromReports(
    String userId,
    List<Report> reports, {
    int reviewCount = 0,
  }) {
    final mine = reports.where((r) => r.createdBy == userId);
    return UserGamificationStats(
      points: mine.length * 20 + reviewCount * 15,
      reviewCount: reviewCount,
      totalReportCount: mine.length,
      hazardReportCount: mine
          .where((r) => r.type != ReportType.ringSighting)
          .length,
    );
  }

  /// Oturum yoksa ya da sunucuya ulaşılamıyorsa null.
  static Future<UserGamificationStats?> fetch(LiveBackend backend) async {
    if (backend.userId == null) return null;
    try {
      final raw = await backend.call('my_gamification_stats', const {});
      if (raw is! Map) return null;
      int count(String key) => (raw[key] as num?)?.toInt() ?? 0;
      return UserGamificationStats(
        points: count('points'),
        hazardReportCount: count('hazardReportCount'),
        totalReportCount: count('totalReportCount'),
        confirmVoteCount: count('confirmVoteCount'),
        reviewCount: count('reviewCount'),
      );
    } catch (_) {
      return null;
    }
  }

  final int points;
  final int hazardReportCount;
  final int totalReportCount;
  final int confirmVoteCount;
  final int reviewCount;

  List<CampusBadge> get badges => [
    CampusBadge(
      title: 'Buz Avcısı',
      description: 'İlk tehlike veya arıza ihbarını paylaş',
      unlocked: hazardReportCount >= 1,
    ),
    CampusBadge(
      title: 'Kampüs Rehberi',
      description: '3 mekân yorumu paylaş',
      unlocked: reviewCount >= 3,
    ),
    CampusBadge(
      title: 'Kış Kahramanı',
      description: '50 ve üzeri Kampüs Puanı topla',
      unlocked: points >= 50,
    ),
  ];
}
