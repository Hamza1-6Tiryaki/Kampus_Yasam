import 'dart:async';

import '../config/app_config.dart';
import '../contracts/contracts.dart';

/// Altın Kesme Kuralı kapsamındaki 3 temel rozetten biri.
class CampusBadge {
  const CampusBadge({
    required this.id,
    required this.title,
    required this.description,
    required this.unlocked,
  });

  final String id;
  final String title;
  final String description;
  final bool unlocked;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CampusBadge &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          description == other.description &&
          unlocked == other.unlocked;

  @override
  int get hashCode => Object.hash(id, title, description, unlocked);
}

/// Bir kullanıcının anlık Kampüs Puanı ve rozet durumu.
class UserGamificationStats {
  const UserGamificationStats({
    required this.userId,
    this.points = 0,
    this.hazardReportCount = 0,
    this.totalReportCount = 0,
    this.confirmVoteCount = 0,
    this.placePulseCount = 0,
    this.reviewCount = 0,
    this.staffResolvedBonusCount = 0,
  });

  final String userId;
  final int points;
  final int hazardReportCount;
  final int totalReportCount;
  final int confirmVoteCount;
  final int placePulseCount;
  final int reviewCount;
  final int staffResolvedBonusCount;

  int get placeContributionCount => placePulseCount + reviewCount;

  Set<String> get unlockedBadgeIds => {
    if (hazardReportCount >= GamificationService.buzAvcisiThreshold)
      GamificationService.badgeBuzAvcisi,
    if (placeContributionCount >= GamificationService.kampusRehberiThreshold)
      GamificationService.badgeKampusRehberi,
    if (points >= GamificationService.kisKahramaniPointThreshold)
      GamificationService.badgeKisKahramani,
  };

  bool hasBadge(String badgeId) => unlockedBadgeIds.contains(badgeId);

  List<CampusBadge> get badges => [
    CampusBadge(
      id: GamificationService.badgeBuzAvcisi,
      title: 'Buz Avcısı',
      description: 'İlk tehlike veya arıza ihbarını paylaş',
      unlocked: hasBadge(GamificationService.badgeBuzAvcisi),
    ),
    CampusBadge(
      id: GamificationService.badgeKampusRehberi,
      title: 'Kampüs Rehberi',
      description: '3 mekan durumu bildirimi veya yorum paylaş',
      unlocked: hasBadge(GamificationService.badgeKampusRehberi),
    ),
    CampusBadge(
      id: GamificationService.badgeKisKahramani,
      title: 'Kış Kahramanı',
      description: '50 ve üzeri Kampüs Puanı topla',
      unlocked: hasBadge(GamificationService.badgeKisKahramani),
    ),
  ];

  UserGamificationStats copyWith({
    int? points,
    int? hazardReportCount,
    int? totalReportCount,
    int? confirmVoteCount,
    int? placePulseCount,
    int? reviewCount,
    int? staffResolvedBonusCount,
  }) => UserGamificationStats(
    userId: userId,
    points: points ?? this.points,
    hazardReportCount: hazardReportCount ?? this.hazardReportCount,
    totalReportCount: totalReportCount ?? this.totalReportCount,
    confirmVoteCount: confirmVoteCount ?? this.confirmVoteCount,
    placePulseCount: placePulseCount ?? this.placePulseCount,
    reviewCount: reviewCount ?? this.reviewCount,
    staffResolvedBonusCount:
        staffResolvedBonusCount ?? this.staffResolvedBonusCount,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserGamificationStats &&
          runtimeType == other.runtimeType &&
          userId == other.userId &&
          points == other.points &&
          hazardReportCount == other.hazardReportCount &&
          totalReportCount == other.totalReportCount &&
          confirmVoteCount == other.confirmVoteCount &&
          placePulseCount == other.placePulseCount &&
          reviewCount == other.reviewCount &&
          staffResolvedBonusCount == other.staffResolvedBonusCount;

  @override
  int get hashCode => Object.hash(
    userId,
    points,
    hazardReportCount,
    totalReportCount,
    confirmVoteCount,
    placePulseCount,
    reviewCount,
    staffResolvedBonusCount,
  );
}

/// Saf Dart Kampüs Puanı ve 3 temel rozet takip servisi.
class GamificationService {
  static const String badgeBuzAvcisi = 'buz_avcisi';
  static const String badgeKampusRehberi = 'kampus_rehberi';
  static const String badgeKisKahramani = 'kis_kahramani';

  static const int buzAvcisiThreshold = 1;
  static const int kampusRehberiThreshold = 3;
  static const int kisKahramaniPointThreshold = 50;

  final Map<String, UserGamificationStats> _statsByUser = {};
  final StreamController<String?> _changes =
      StreamController<String?>.broadcast(sync: true);

  /// Kullanıcının anlık puan ve rozet özetini döndürür.
  UserGamificationStats statsFor(String userId) =>
      _statsByUser[userId] ?? UserGamificationStats(userId: userId);

  /// Dinleyen herkese önce mevcut istatistiği, ardından bu kullanıcıya ait
  /// güncellemeleri yayınlar.
  Stream<UserGamificationStats> watchStats(String userId) =>
      Stream.multi((out) {
        out.add(statsFor(userId));
        if (_changes.isClosed) {
          out.close();
          return;
        }
        final sub = _changes.stream.listen((changedUserId) {
          if (changedUserId == null || changedUserId == userId) {
            out.add(statsFor(userId));
          }
        }, onDone: out.close);
        out.onCancel = sub.cancel;
      });

  /// Yeni ihbar kaydı ekler. `ringSighting` dışındaki ihbarlar tehlike/arıza
  /// sayacını artırarak `buz_avcisi` rozetini açar.
  UserGamificationStats recordNewReport(String userId, {ReportType? type}) {
    final isHazard = type == null || type != ReportType.ringSighting;
    final current = statsFor(userId);
    final updated = current.copyWith(
      points: current.points + AppConfig.pointsNewReport,
      hazardReportCount: current.hazardReportCount + (isHazard ? 1 : 0),
      totalReportCount: current.totalReportCount + 1,
    );
    return _save(userId, updated);
  }

  /// Başka bir kullanıcının ihbarına verilen doğrulama oyunu kaydeder.
  UserGamificationStats recordConfirmVote(String userId) {
    final current = statsFor(userId);
    final updated = current.copyWith(
      points: current.points + AppConfig.pointsConfirmReport,
      confirmVoteCount: current.confirmVoteCount + 1,
    );
    return _save(userId, updated);
  }

  /// Mekân anlık durum (doluluk / kuyruk / priz) bildirimini kaydeder.
  UserGamificationStats recordPlacePulse(String userId) {
    final current = statsFor(userId);
    final updated = current.copyWith(
      points: current.points + AppConfig.pointsPlacePulse,
      placePulseCount: current.placePulseCount + 1,
    );
    return _save(userId, updated);
  }

  /// Yeni mekân yorumu puanını kaydeder.
  UserGamificationStats recordReview(String userId) {
    final current = statsFor(userId);
    final updated = current.copyWith(
      points: current.points + AppConfig.pointsNewReview,
      reviewCount: current.reviewCount + 1,
    );
    return _save(userId, updated);
  }

  /// Görevli bir ihbarı çözdüğünde ihbarı açan kullanıcıya bonus puan verir.
  UserGamificationStats recordStaffResolvedBonus(String userId) {
    final current = statsFor(userId);
    final updated = current.copyWith(
      points: current.points + AppConfig.pointsStaffResolvedBonus,
      staffResolvedBonusCount: current.staffResolvedBonusCount + 1,
    );
    return _save(userId, updated);
  }

  /// Belirli bir kullanıcının veya tüm kullanıcıların puanlarını sıfırlar.
  void reset([String? userId]) {
    if (userId != null) {
      _statsByUser.remove(userId);
      _notify(userId);
    } else {
      _statsByUser.clear();
      _notify(null);
    }
  }

  UserGamificationStats _save(String userId, UserGamificationStats next) {
    _statsByUser[userId] = next;
    _notify(userId);
    return next;
  }

  void _notify(String? userId) {
    if (!_changes.isClosed) {
      _changes.add(userId);
    }
  }

  void dispose() {
    if (!_changes.isClosed) {
      _changes.close();
    }
  }
}
