import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../../services/services.dart';
import '../theme/winter_theme.dart';
import '../widgets/member_gate.dart';
import '../widgets/ui_labels.dart';

final diningAttendanceProvider = StreamProvider.family.autoDispose<int, String>(
  (ref, placeId) {
    final repo = ref.watch(placeRepositoryProvider);
    if (repo is DiningAttendanceSupport) {
      return (repo as DiningAttendanceSupport).watchDiningAttendance(placeId);
    }
    return Stream.value(0);
  },
);

class PlaceSheet extends ConsumerStatefulWidget {
  const PlaceSheet({super.key, required this.place});

  final Place place;

  @override
  ConsumerState<PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends ConsumerState<PlaceSheet> {
  final _reviewController = TextEditingController();
  int _rating = 5;
  int? _occupancy;
  bool? _hasFreeOutlets;
  bool? _isQuiet;
  int? _queueMinutes;
  bool _submittingPulse = false;
  bool _submittingReview = false;
  bool _submittingDining = false;
  bool _markedDiningLocally = false;
  String? _feedback;

  late final Timer _freshnessTimer;

  @override
  void initState() {
    super.initState();
    // Kart açıkken süresi dolan bilgi "Canlı" görünmesin.
    _freshnessTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _freshnessTimer.cancel();
    _reviewController.dispose();
    super.dispose();
  }

  bool get _hasPulseSelection =>
      _occupancy != null ||
      _hasFreeOutlets != null ||
      _isQuiet != null ||
      _queueMinutes != null;

  Future<void> _submitPulse(String placeId) async {
    if (!_hasPulseSelection || _submittingPulse) return;
    if (!await ensureMember(context, ref) || !mounted) return;
    setState(() {
      _submittingPulse = true;
      _feedback = null;
    });
    try {
      await ref
          .read(placeRepositoryProvider)
          .submitPulse(
            placeId,
            PlacePulse(
              updatedAt: DateTime.now().toUtc(),
              occupancyPercent: _occupancy,
              hasFreeOutlets: _hasFreeOutlets,
              isQuiet: _isQuiet,
              queueMinutes: _queueMinutes,
            ),
          );
      if (mounted) {
        setState(() {
          _occupancy = null;
          _hasFreeOutlets = null;
          _isQuiet = null;
          _queueMinutes = null;
          _feedback = 'Mekân durumu güncellendi.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _feedback = 'Durum gönderilemedi.');
      }
    } finally {
      if (mounted) setState(() => _submittingPulse = false);
    }
  }

  Future<void> _submitReview(String placeId) async {
    final text = _reviewController.text.trim();
    if (text.isEmpty ||
        text.length > ReviewDraft.maxLength ||
        _submittingReview) {
      return;
    }
    if (!await ensureMember(context, ref) || !mounted) return;
    setState(() {
      _submittingReview = true;
      _feedback = null;
    });
    try {
      await ref
          .read(placeRepositoryProvider)
          .addReview(placeId, ReviewDraft(text: text, rating: _rating));
      if (mounted) {
        _reviewController.clear();
        setState(() {
          _rating = 5;
          _feedback = 'Yorum eklendi.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _feedback = 'Yorum eklenemedi.');
      }
    } finally {
      if (mounted) setState(() => _submittingReview = false);
    }
  }

  Future<void> _markDiningAttendance(String placeId) async {
    if (_submittingDining) return;
    final repo = ref.read(placeRepositoryProvider);
    if (repo is! DiningAttendanceSupport) return;
    final diningSupport = repo as DiningAttendanceSupport;
    if (!await ensureMember(context, ref) || !mounted) return;
    setState(() {
      _submittingDining = true;
      _feedback = null;
    });
    try {
      await diningSupport.markDiningAttendance(placeId);
      if (mounted) {
        setState(() {
          _markedDiningLocally = true;
          _feedback = 'Yemekhane katılımın kaydedildi.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _feedback = 'Katılım şu an kaydedilemedi.');
      }
    } finally {
      if (mounted) setState(() => _submittingDining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final places = ref.watch(placesProvider).valueOrNull;
    final place =
        places?.where((p) => p.id == widget.place.id).firstOrNull ??
        widget.place;
    final reviewsAsync = ref.watch(reviewsProvider(place.id));
    final reviews = reviewsAsync.valueOrNull ?? const <Review>[];

    final nowUtc = DateTime.now().toUtc();
    final localHour = DateTime.now().hour;
    final pulse = place.pulse;
    final isFresh = pulse != null && pulse.isFreshAt(nowUtc);
    final hourlyEstimate = place.hourlyEstimate.length == 24
        ? place.hourlyEstimate[localHour]
        : null;

    final double? displayRating =
        place.avgRating ??
        (reviews.isEmpty
            ? null
            : reviews.map((r) => r.rating).reduce((a, b) => a + b) /
                  reviews.length);

    final (String occupancyText, String? occupancyTag) = switch ((
      isFresh ? pulse.occupancyPercent : null,
      hourlyEstimate,
    )) {
      (final int live, _) => ('%$live', 'Canlı'),
      (null, final int est) => ('%$est', 'Tahmini'),
      (null, null) => ('Bilgi yok', null),
    };

    final outletsText = isFresh && pulse.hasFreeOutlets != null
        ? (pulse.hasFreeOutlets! ? 'Var' : 'Yok')
        : 'Bilgi yok';
    final quietText = isFresh && pulse.isQuiet != null
        ? (pulse.isQuiet! ? 'Sessiz' : 'Gürültülü')
        : 'Bilgi yok';
    final queueText = isFresh && pulse.queueMinutes != null
        ? (pulse.queueMinutes == 0 ? 'Yok' : '${pulse.queueMinutes} dk')
        : 'Bilgi yok';

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _TagPill(
                            icon: placeCategoryIcon(place.category),
                            label: placeCategoryLabel(place.category),
                            background: WinterColors.snowSurface,
                            border: WinterColors.border,
                          ),
                          _TagPill(
                            icon: Icons.star_rounded,
                            label: displayRating != null
                                ? displayRating.toStringAsFixed(1)
                                : 'Puan yok',
                            background: WinterColors.pendingSoft,
                            border: WinterColors.pending,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Mekân kartını kapat',
                  child: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: 'Kapat',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: place.nodeId == null
                  ? null
                  : () {
                      ref.read(destinationProvider.notifier).state = place;
                      Navigator.of(context).maybePop();
                    },
              icon: const Icon(Icons.directions_walk_rounded),
              label: Text(
                place.nodeId == null
                    ? 'Yol tarifi kullanılamıyor'
                    : 'Yol tarifi',
              ),
            ),
            const SizedBox(height: 16),
            if (usesSampleContent) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: WinterColors.pendingSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: WinterColors.pending, width: 1.5),
                ),
                child: const Text(
                  'Örnek içerik: puan, menü, doluluk tahmini ve hazır yorumlar '
                  'gerçek değildir.',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: WinterColors.ink,
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Mekân durumu',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (isFresh)
                  _TagPill(
                    icon: Icons.bolt_rounded,
                    label:
                        'Canlı · ${formatRelativeTime(pulse.updatedAt, nowUtc)}',
                    background: WinterColors.safeSoft,
                    border: WinterColors.safe,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MetricTile(
                  label: 'Doluluk',
                  value: occupancyText,
                  badge: occupancyTag,
                  icon: Icons.groups_rounded,
                ),
                _MetricTile(
                  label: 'Priz',
                  value: outletsText,
                  badge: isFresh && pulse.hasFreeOutlets != null
                      ? 'Canlı'
                      : null,
                  icon: Icons.power_rounded,
                ),
                _MetricTile(
                  label: 'Sessizlik',
                  value: quietText,
                  badge: isFresh && pulse.isQuiet != null ? 'Canlı' : null,
                  icon: Icons.volume_off_rounded,
                ),
                _MetricTile(
                  label: 'Kuyruk',
                  value: queueText,
                  badge: isFresh && pulse.queueMinutes != null ? 'Canlı' : null,
                  icon: Icons.schedule_rounded,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Hızlı durum bildir',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Bir seçeneğe dokun, ardından gönder.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _QuickChip(
                  label: 'Sakin (%25)',
                  selected: _occupancy == 25,
                  onTap: () =>
                      setState(() => _occupancy = _occupancy == 25 ? null : 25),
                ),
                _QuickChip(
                  label: 'Orta (%55)',
                  selected: _occupancy == 55,
                  onTap: () =>
                      setState(() => _occupancy = _occupancy == 55 ? null : 55),
                ),
                _QuickChip(
                  label: 'Kalabalık (%90)',
                  selected: _occupancy == 90,
                  onTap: () =>
                      setState(() => _occupancy = _occupancy == 90 ? null : 90),
                ),
                _QuickChip(
                  label: 'Priz var',
                  selected: _hasFreeOutlets == true,
                  onTap: () => setState(
                    () =>
                        _hasFreeOutlets = _hasFreeOutlets == true ? null : true,
                  ),
                ),
                _QuickChip(
                  label: 'Priz yok',
                  selected: _hasFreeOutlets == false,
                  onTap: () => setState(
                    () => _hasFreeOutlets = _hasFreeOutlets == false
                        ? null
                        : false,
                  ),
                ),
                _QuickChip(
                  label: 'Sessiz',
                  selected: _isQuiet == true,
                  onTap: () =>
                      setState(() => _isQuiet = _isQuiet == true ? null : true),
                ),
                _QuickChip(
                  label: 'Gürültülü',
                  selected: _isQuiet == false,
                  onTap: () => setState(
                    () => _isQuiet = _isQuiet == false ? null : false,
                  ),
                ),
                _QuickChip(
                  label: 'Kuyruk yok',
                  selected: _queueMinutes == 0,
                  onTap: () => setState(
                    () => _queueMinutes = _queueMinutes == 0 ? null : 0,
                  ),
                ),
                _QuickChip(
                  label: '10 dk kuyruk',
                  selected: _queueMinutes == 10,
                  onTap: () => setState(
                    () => _queueMinutes = _queueMinutes == 10 ? null : 10,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _hasPulseSelection && !_submittingPulse
                  ? () => _submitPulse(place.id)
                  : null,
              icon: const Icon(Icons.send_rounded),
              label: Text(
                _submittingPulse ? 'Gönderiliyor...' : 'Durumu gönder',
              ),
            ),
            if (_feedback != null) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  _feedback!,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: WinterColors.primary,
                  ),
                ),
              ),
            ],
            if (place.dailyMenu.isNotEmpty ||
                place.category == PlaceCategory.dining) ...[
              const SizedBox(height: 16),
              if (place.category == PlaceCategory.dining &&
                  ref.watch(placeRepositoryProvider)
                      is DiningAttendanceSupport) ...[
                _DiningAttendanceCard(
                  support:
                      ref.watch(placeRepositoryProvider)
                          as DiningAttendanceSupport,
                  placeId: place.id,
                  submitting: _submittingDining,
                  markedLocally: _markedDiningLocally,
                  onMark: () => _markDiningAttendance(place.id),
                ),
                const SizedBox(height: 16),
              ],
              Text(
                'Günün menüsü',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (place.dailyMenu.isEmpty)
                Text(
                  'Menü bilgisi yok.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: WinterColors.snowSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: WinterColors.borderSoft,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final item in place.dailyMenu)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text('• $item'),
                        ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 16),
            Text('Yorum ekle', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Wrap(
              spacing: 2,
              children: [
                for (var star = 1; star <= 5; star++)
                  Semantics(
                    button: true,
                    selected: _rating == star,
                    label: '$star yıldız',
                    child: IconButton(
                      onPressed: () => setState(() => _rating = star),
                      icon: Icon(
                        star <= _rating
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: star <= _rating
                            ? WinterColors.pending
                            : WinterColors.inkMuted,
                        size: 28,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _reviewController,
              maxLength: ReviewDraft.maxLength,
              maxLines: 3,
              minLines: 2,
              decoration: const InputDecoration(
                hintText: 'Kısa yorumun (en fazla 140 karakter)',
              ),
            ),
            const SizedBox(height: 6),
            FilledButton(
              onPressed: _submittingReview
                  ? null
                  : () => _submitReview(place.id),
              child: Text(
                _submittingReview ? 'Kaydediliyor...' : 'Yorumu paylaş',
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Yorumlar (${reviews.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            reviewsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => const Text('Yorumlar yüklenemedi.'),
              data: (items) {
                if (items.isEmpty) {
                  return Text(
                    'Henüz yorum yok.',
                    style: Theme.of(context).textTheme.bodySmall,
                  );
                }
                return Column(
                  children: [
                    for (final review in items)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: WinterColors.snowSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: WinterColors.borderSoft,
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '${review.rating}/5 ★',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: WinterColors.ink,
                                  ),
                                ),
                                Text(
                                  formatRelativeTime(review.createdAt, nowUtc),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(review.text),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.icon,
    this.badge,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? badge;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label: $value${badge != null ? ', $badge' : ''}',
    child: Container(
      constraints: const BoxConstraints(minWidth: 140),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: WinterColors.snowSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WinterColors.border, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: WinterColors.inkMuted),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: WinterColors.ink,
                ),
              ),
              if (badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badge == 'Canlı'
                        ? WinterColors.safeSoft
                        : WinterColors.pendingSoft,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: badge == 'Canlı'
                          ? WinterColors.safe
                          : WinterColors.pending,
                    ),
                  ),
                  child: Text(
                    badge!,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: WinterColors.ink,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _TagPill extends StatelessWidget {
  const _TagPill({
    required this.icon,
    required this.label,
    required this.background,
    required this.border,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color border;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: border, width: 1.2),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: WinterColors.ink),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: WinterColors.ink,
            ),
          ),
        ),
      ],
    ),
  );
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: Material(
      color: selected ? WinterColors.primary : WinterColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? WinterColors.primary : WinterColors.border,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : WinterColors.ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _DiningAttendanceCard extends ConsumerWidget {
  const _DiningAttendanceCard({
    required this.support,
    required this.placeId,
    required this.submitting,
    required this.markedLocally,
    required this.onMark,
  });

  final DiningAttendanceSupport support;
  final String placeId;
  final bool submitting;
  final bool markedLocally;
  final VoidCallback onMark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alreadyMarked =
        markedLocally || support.hasMarkedDiningAttendance(placeId);
    final count = ref.watch(diningAttendanceProvider(placeId)).valueOrNull ?? 0;
    final countText = count == 0
        ? 'Bugün henüz bildiren olmadı.'
        : 'Bugün $count kişi gideceğini bildirdi.';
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
          Row(
            children: [
              const Icon(
                Icons.restaurant_menu_rounded,
                color: WinterColors.primary,
                size: 20,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Yemekhane katılımı (israf önleme)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(countText, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 10),
          if (alreadyMarked)
            OutlinedButton.icon(
              onPressed: null,
              icon: const Icon(Icons.check_circle_rounded),
              label: const Text('Katılımın kaydedildi'),
            )
          else
            FilledButton.icon(
              onPressed: submitting ? null : onMark,
              icon: const Icon(Icons.how_to_reg_rounded),
              label: Text(
                submitting ? 'Kaydediliyor...' : 'Bugün yemekhaneye gideceğim',
              ),
            ),
        ],
      ),
    );
  }
}
