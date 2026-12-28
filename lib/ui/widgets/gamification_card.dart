import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../services/services.dart';

/// Giriş yapmış kullanıcının Kampüs Puanı ve 3 temel rozet özeti.
/// Canlı sunucu bağlıysa `my_gamification_stats` RPC'sini kullanır;
/// çevrimdışı/yerel durumda mevcut ihbarlardan güvenli özet türetir.
final userGamificationStatsProvider =
    FutureProvider.autoDispose<UserGamificationStats>((ref) async {
      ref.watch(accountProvider);
      final backend = ref.watch(liveBackendProvider);
      final reports = ref.watch(reportsProvider).valueOrNull ?? const [];
      ref.watch(placesProvider);

      if (backend != null) {
        final sub = backend
            .watchChanges()
            .where((t) => t == LiveTable.reports || t == LiveTable.reviews)
            .listen((_) => ref.invalidateSelf());
        ref.onDispose(sub.cancel);
      }

      if (backend != null && backend.userId != null) {
        final live = await UserGamificationStats.fetch(backend);
        if (live != null) return live;
      }

      final userId = backend?.userId ?? ref.watch(sessionProvider).userId;
      return UserGamificationStats.fromReports(userId, reports);
    });

/// Hesap sayfasında Kampüs Puanı ve 3 temel rozeti (Buz Avcısı, Kampüs
/// Rehberi, Kış Kahramanı) yüksek kontrastlı biçimde gösterir.
class GamificationCard extends ConsumerWidget {
  const GamificationCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(userGamificationStatsProvider);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: statsAsync.when(
          loading: () => const Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Expanded(child: Text('Kampüs puanı yükleniyor…')),
            ],
          ),
          error: (_, _) => const Text(
            'Kampüs puanı şu an yüklenemedi. Çevrim içi olduğunda yenilenir.',
          ),
          data: (stats) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.workspace_premium_outlined,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Kampüs Puanı & Rozetler',
                          style: textTheme.titleMedium,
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
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${stats.points} Puan',
                      style: textTheme.labelLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'İhbar: ${stats.totalReportCount} · '
                'Onay: ${stats.confirmVoteCount} · '
                'Yorum: ${stats.reviewCount}',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              for (final badge in stats.badges) ...[
                _BadgeRow(badge: badge),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgeRow extends StatelessWidget {
  const _BadgeRow({required this.badge});

  final CampusBadge badge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final unlocked = badge.unlocked;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: unlocked
            ? scheme.secondaryContainer
            : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: unlocked ? scheme.secondary : scheme.outlineVariant,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            unlocked ? Icons.verified : Icons.lock_outline,
            size: 20,
            color: unlocked
                ? scheme.onSecondaryContainer
                : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  badge.title,
                  style: textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: unlocked
                        ? scheme.onSecondaryContainer
                        : scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  badge.description,
                  style: textTheme.bodySmall?.copyWith(
                    color: unlocked
                        ? scheme.onSecondaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
