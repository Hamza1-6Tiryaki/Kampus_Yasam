import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Salon Wi-Fi kesildiğinde kullanıcıyı sakin biçimde bilgilendiren üst şerit.
class OfflineModeBanner extends StatelessWidget {
  const OfflineModeBanner({
    super.key,
    this.message =
        'Çevrimdışı Mod — Yerel harita, Dijkstra rotası, ML Kit ve TTS aktif',
    this.onRetry,
    this.isRetrying = false,
  });

  final String message;
  final VoidCallback? onRetry;
  final bool isRetrying;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: message,
      child: Material(
        color: AppColors.offlineBannerBg,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  color: AppColors.offlineBannerFg,
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(
                      color: AppColors.offlineBannerFg,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (onRetry != null)
                  TextButton(
                    onPressed: isRetrying ? null : onRetry,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.offlineBannerFg,
                      minimumSize: const Size(
                        AppTouchTargets.minTouchTarget,
                        AppTouchTargets.minTouchTarget,
                      ),
                    ),
                    child: isRetrying
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.offlineBannerFg,
                            ),
                          )
                        : const Text('Yenile'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CampusLoadingView extends StatelessWidget {
  const CampusLoadingView({
    super.key,
    this.message = 'Kampüs verileri yükleniyor...',
    this.subtitle,
    this.compact = false,
  });

  final String message;
  final String? subtitle;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(strokeWidth: 3),
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class CampusEmptyView extends StatelessWidget {
  const CampusEmptyView({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: scheme.primary, size: 28),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.md),
              ElevatedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Ham Firebase/ağ istisnalarını kullanıcıdan gizleyip anlaşılır Türkçe mesaj gösterir.
class CampusErrorView extends StatelessWidget {
  const CampusErrorView({
    super.key,
    this.title = 'Veriler şu an alınamadı',
    this.message,
    this.rawError,
    this.onRetry,
    this.retryLabel = 'Tekrar Dene',
    this.compact = false,
  });

  final String title;
  final String? message;
  final Object? rawError;
  final VoidCallback? onRetry;
  final String retryLabel;
  final bool compact;

  static String sanitizeError(Object? error) {
    if (error == null) {
      return 'Kampüs bağlantısı geçici olarak kurulamadı. Yerel harita ve rotalar çevrimdışı kullanılabilir.';
    }
    final text = error.toString().toLowerCase();
    if (text.contains('socket') ||
        text.contains('network') ||
        text.contains('unavailable') ||
        text.contains('offline')) {
      return 'İnternet bağlantısı zayıf görünüyor. Yerel harita ve kampüs rotaları çevrimdışı olarak kullanılabilir.';
    }
    if (text.contains('permission') ||
        text.contains('denied') ||
        text.contains('unauthenticated')) {
      return 'Oturum doğrulanırken kısa bir sorun oluştu. Lütfen tekrar deneyin.';
    }
    if (text.contains('location') || text.contains('gps')) {
      return 'Konum bilgisine erişilemedi. Konum iznini kontrol edebilir veya başlangıç noktasını elle seçebilirsiniz.';
    }
    return 'Geçici bir bağlantı sorunu oluştu. Lütfen tekrar deneyin; yerel kampüs özellikleri çalışmaya devam eder.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolvedMessage = message ?? sanitizeError(rawError);
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: AppColors.hazardRed,
              size: 40,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              resolvedMessage,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.md),
              ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(retryLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Sunum Modu ve/veya Kampüs Görevlisi Modu aktifken ekranda görünen kompakt rozet.
class DemoModeStatusPill extends StatelessWidget {
  const DemoModeStatusPill({
    super.key,
    required this.isPresentationMode,
    required this.isStaffMode,
    this.activeWaypointLabel,
    this.onTap,
  });

  final bool isPresentationMode;
  final bool isStaffMode;
  final String? activeWaypointLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (!isPresentationMode && !isStaffMode) {
      return const SizedBox.shrink();
    }
    final label = isPresentationMode && isStaffMode
        ? 'Sunum + Görevli Modu'
        : isStaffMode
        ? 'Kampüs Görevlisi Modu'
        : 'Sunum Modu';
    final bg = isStaffMode ? AppColors.staffTeal : AppColors.presentationIndigo;
    final detail = activeWaypointLabel != null ? ' • $activeWaypointLabel' : '';

    return Semantics(
      button: onTap != null,
      label: '$label$detail',
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isStaffMode
                      ? Icons.verified_user_rounded
                      : Icons.present_to_all_rounded,
                  color: AppColors.pureWhite,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '$label$detail',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.pureWhite,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
