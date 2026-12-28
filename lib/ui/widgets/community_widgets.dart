import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';
import 'ui_labels.dart';
import 'common.dart';

/// Alt menüde açık olan sayfa: 0 harita, 1 etkinlikler, 2 başvurular,
/// 3 kayıp kartlar.
final homeTabProvider = StateProvider((ref) => 0);

/// Haritayı açıp etkinliğin binasını gösterir.
void showEventOnMap(WidgetRef ref, CampusEvent event, Place place) {
  ref.read(destinationProvider.notifier).state = null;
  ref.read(selectedBusLineProvider.notifier).state = null;
  ref.read(homeTabProvider.notifier).state = 0;
  ref.read(shownEventProvider.notifier).state = ShownEvent(event, place);
}

/// Haritada gösterilen etkinliğin adı, yol tarifi ve kapatma düğmesi.
class ShownEventBar extends ConsumerWidget {
  const ShownEventBar({super.key, required this.shown});

  final ShownEvent shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShownEvent(:event, :place) = shown;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 4, 0, 10),
      decoration: BoxDecoration(
        color: WinterColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WinterColors.pending, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  event.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                onPressed: () =>
                    ref.read(shownEventProvider.notifier).state = null,
                tooltip: 'Etkinliği kapat',
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          Text(
            [
              place.name,
              if (event.locationNote.isNotEmpty) event.locationNote,
              formatEventTime(event, DateTime.now()),
            ].join(' · '),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (place.nodeId != null) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () =>
                  ref.read(destinationProvider.notifier).state = place,
              icon: const Icon(Icons.directions_walk_rounded),
              label: const Text('Yol tarifi'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Kapatılan duyuru, uygulama açık kaldığı sürece yeniden görünmez.
final _dismissedAnnouncementProvider = StateProvider<String?>((ref) => null);

/// Haritanın üstünde yönetici duyurusu.
class AnnouncementBar extends ConsumerWidget {
  const AnnouncementBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final announcement = ref.watch(announcementProvider).valueOrNull;
    if (announcement == null ||
        ref.watch(_dismissedAnnouncementProvider) == announcement.id) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        color: WinterColors.primarySoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WinterColors.primary, width: 1.5),
      ),
      child: Row(
        children: [
          const Icon(Icons.campaign_rounded, color: WinterColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                announcement.text,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          IconButton(
            onPressed: () =>
                ref.read(_dismissedAnnouncementProvider.notifier).state =
                    announcement.id,
            tooltip: 'Duyuruyu kapat',
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}

class OngoingPill extends StatelessWidget {
  const OngoingPill({super.key});

  @override
  Widget build(BuildContext context) => const InfoPill(
    label: 'Şu an sürüyor',
    background: WinterColors.safeSoft,
    border: WinterColors.safe,
  );
}

/// Etkinliğin görseli; yoksa ya da açılamazsa türünün simgesi.
class EventImage extends StatelessWidget {
  const EventImage({
    super.key,
    required this.event,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  final CampusEvent event;
  final BoxFit fit;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: WinterColors.primarySoft,
      child: Center(
        child: Icon(
          eventCategoryIcon(event.category),
          size: 32,
          color: WinterColors.primary,
        ),
      ),
    );
    final url = event.imageUrl;
    if (url == null) return placeholder;
    final ImageProvider source = url.startsWith('https://')
        ? NetworkImage(url)
        : FileImage(File(url));
    return Image(
      image: ResizeImage.resizeIfNeeded(cacheWidth, null, source),
      fit: fit,
      excludeFromSemantics: true,
      frameBuilder: (_, child, frame, isSync) => frame == null && !isSync
          ? const ColoredBox(
              color: WinterColors.primarySoft,
              child: Center(child: CircularProgressIndicator()),
            )
          : child,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}

final placesByIdProvider = Provider<Map<String, Place>>(
  (ref) => {
    for (final p in ref.watch(placesProvider).valueOrNull ?? const <Place>[])
      p.id: p,
  },
);

/// Kampüsteki yerlerden birini aratarak seçtiren alan.
class PlaceField extends StatelessWidget {
  const PlaceField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.optional = false,
  });

  final String label;
  final Place? value;
  final ValueChanged<Place?> onChanged;
  final bool optional;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
    onPressed: () async {
      // Seçimden dönünce klavye kendiliğinden yeniden açılmasın.
      FocusManager.instance.primaryFocus?.unfocus();
      final place = await openSheet<Place>(context, const _PlacePicker());
      if (place != null) onChanged(place);
    },
    child: Row(
      children: [
        const Icon(Icons.place_rounded),
        const SizedBox(width: 8),
        Expanded(child: Text(value?.name ?? label)),
        if (optional && value != null)
          IconButton(
            onPressed: () => onChanged(null),
            tooltip: 'Yeri kaldır',
            icon: const Icon(Icons.close_rounded),
          )
        else
          const Icon(Icons.expand_more_rounded),
      ],
    ),
  );
}

class _PlacePicker extends ConsumerStatefulWidget {
  const _PlacePicker();

  @override
  ConsumerState<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends ConsumerState<_PlacePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final needle = foldTurkish(_query.trim());
    final places = [
      for (final p in ref.watch(placesProvider).valueOrNull ?? const <Place>[])
        if (foldTurkish(p.name).contains(needle)) p,
    ]..sort((a, b) => foldTurkish(a.name).compareTo(foldTurkish(b.name)));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  hintText: 'Yer ara...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            Expanded(
              child: places.isEmpty
                  ? const Center(child: Text('Eşleşen yer bulunamadı.'))
                  : ListView.builder(
                      itemCount: places.length,
                      itemBuilder: (context, i) => ListTile(
                        minTileHeight: 48,
                        leading: Icon(placeCategoryIcon(places[i].category)),
                        title: Text(places[i].name),
                        onTap: () => Navigator.of(context).pop(places[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
