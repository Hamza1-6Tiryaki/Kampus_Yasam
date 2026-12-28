import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';
import '../widgets/member_gate.dart';
import '../widgets/ui_labels.dart';

class PlaceSheet extends ConsumerStatefulWidget {
  const PlaceSheet({super.key, required this.place});

  final Place place;

  @override
  ConsumerState<PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends ConsumerState<PlaceSheet> {
  final _reviewController = TextEditingController();
  int _rating = 5;
  bool _submittingReview = false;
  String? _feedback;

  @override
  void dispose() {
    _reviewController.dispose();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    final places = ref.watch(placesProvider).valueOrNull;
    final place =
        places?.where((p) => p.id == widget.place.id).firstOrNull ??
        widget.place;
    final reviewsAsync = ref.watch(reviewsProvider(place.id));
    final reviews = reviewsAsync.valueOrNull ?? const <Review>[];

    final nowUtc = DateTime.now().toUtc();
    final double? displayRating =
        place.avgRating ??
        (reviews.isEmpty
            ? null
            : reviews.map((r) => r.rating).reduce((a, b) => a + b) /
                  reviews.length);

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
                  'Örnek içerik: puan, menü ve hazır yorumlar '
                  'gerçek değildir.',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: WinterColors.ink,
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (place.dailyMenu.isNotEmpty ||
                place.category == PlaceCategory.dining) ...[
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
              const SizedBox(height: 16),
            ],
            Text('Yorum ekle', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Wrap(
              spacing: 2,
              children: [
                for (var star = 1; star <= 5; star++)
                  MergeSemantics(
                    child: Semantics(
                      selected: _rating == star,
                      child: IconButton(
                        tooltip: '$star yıldız',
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
