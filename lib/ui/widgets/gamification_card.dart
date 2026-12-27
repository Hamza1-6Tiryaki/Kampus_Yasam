import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../../services/services.dart';
import '../theme/winter_theme.dart';

/// Kullanıcının güncel Kampüs Puanı ve 3 temel rozetini sağlar.
/// Supabase bağlıysa sunucudan (`my_gamification_stats`), çevrimdışıysa yerel
/// aktif ihbar verisinden çökmeden hesaplar.
final userGamificationStatsProvider =
    FutureProvider.autoDispose<UserGamificationStats>((ref) async {
      // Hesap, ihbar ya da mekân verisi güncellenince puanlar yeniden hesaplanır.
      ref.watch(accountProvider);
      final reports =
          ref.watch(reportsProvider).valueOrNull ?? const <Report>[];
      ref.watch(placesProvider);

      final backend = ref.watch(liveBackendProvider);
      if (backend != null) {
        final live = await GamificationStatsLoader.fetchLive(backend);
        if (live != null) return live;
      }

      final userId = backend?.userId ?? ref.watch(sessionProvider).userId;
      return GamificationStatsLoader.deriveLocal(
        userId: userId,
        activeReports: reports,
      );
    });

/// Hesap kartında Kampüs Puanı ve 3 temel rozeti (Buz Avcısı, Kampüs Rehberi,
/// Kış Kahramanı) yüksek kontrastlı ve taşmasız biçimde gösterir.
class GamificationCard extends ConsumerWidget {
  const GamificationCard({super.key});

  static IconData _badgeIcon(String badgeId) => switch (badgeId) {
    GamificationService.badgeBuzAvcisi => Icons.ac_unit_rounded,
    GamificationService.badgeKampusRehberi => Icons.explore_rounded,
    GamificationService.badgeKisKahramani => Icons.emoji_events_rounded,
    _ => Icons.verified_rounded,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(userGamificationStatsProvider);
    final stats = statsAsync.valueOrNull;
    final text = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: WinterColors.snowSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WinterColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: WinterColors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Kampüs Puanı & Rozetler',
                      style: text.titleMedium,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: WinterColors.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  stats == null ? '...' : '${stats.points} Puan',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          if (stats != null) ...[
            const SizedBox(height: 6),
            Text(
              '${stats.totalReportCount} ihbar · '
              '${stats.confirmVoteCount} onay · '
              '${stats.placeContributionCount} mekân/yorum',
              style: text.bodySmall,
            ),
            const SizedBox(height: 10),
            for (final badge in stats.badges)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _BadgeRow(badge: badge, icon: _badgeIcon(badge.id)),
              ),
          ] else if (statsAsync.isLoading) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
          ],
        ],
      ),
    );
  }
}

class _BadgeRow extends StatelessWidget {
  const _BadgeRow({required this.badge, required this.icon});

  final CampusBadge badge;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final unlocked = badge.unlocked;
    return Semantics(
      label:
          '${badge.title} rozeti: ${unlocked ? 'Kazanıldı' : 'Henüz kazanılmadı'}. ${badge.description}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: unlocked ? WinterColors.safeSoft : WinterColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: unlocked ? WinterColors.safe : WinterColors.borderSoft,
            width: 1.2,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              size: 20,
              color: unlocked ? WinterColors.safe : WinterColors.inkMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        badge.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: WinterColors.ink,
                        ),
                      ),
                      Text(
                        unlocked ? 'Kazanıldı' : 'Kilitli',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: unlocked
                              ? WinterColors.safe
                              : WinterColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    badge.description,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
