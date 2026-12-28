import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../sheets/event_form_sheet.dart';
import '../theme/winter_theme.dart';
import '../widgets/community_widgets.dart';
import '../widgets/member_gate.dart';
import '../widgets/ui_labels.dart';

/// Öğrencilerin eklediği etkinlikler; görevlide bu sayfa yoktur.
class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  // "Şu an" etiketi ve biten etkinlikler sayfa açıkken de güncellensin.
  late final Timer _clock = Timer.periodic(
    const Duration(minutes: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  void _snack(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _add() async {
    if (!await ensureMember(context, ref) || !mounted) return;
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const EventFormSheet(),
    );
    if (message != null && mounted) _snack(message);
  }

  Future<void> _remove(CampusEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Etkinlik kaldırılsın mı?'),
        content: Text('"${event.title}" herkesin listesinden silinir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Kaldır'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    String message;
    try {
      await ref.read(eventRepositoryProvider).remove(event.id);
      final shown = ref.read(shownEventProvider);
      if (shown?.event.id == event.id) {
        ref.read(shownEventProvider.notifier).state = null;
      }
      message = 'Etkinlik kaldırıldı.';
    } on NotAllowedException catch (e) {
      message = e.message;
    } catch (_) {
      message = 'Etkinlik kaldırılamadı. İnternetini kontrol et.';
    }
    if (mounted) _snack(message);
  }

  @override
  Widget build(BuildContext context) {
    final places = {
      for (final p in ref.watch(placesProvider).valueOrNull ?? const <Place>[])
        p.id: p,
    };
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Etkinlikler')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: WinterColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Etkinlik ekle'),
      ),
      body: ref
          .watch(eventsProvider)
          .when(
            skipError: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => PageMessage(
              icon: Icons.cloud_off_rounded,
              title: 'Etkinlikler yüklenemedi',
              message: 'Bağlantı gelince kendiliğinden yenilenir.',
              onRetry: () => ref.invalidate(eventRepositoryProvider),
            ),
            data: (all) {
              final events = [
                for (final e in all)
                  if (now.isBefore(e.endsAt)) e,
              ];
              if (events.isEmpty) {
                return const PageMessage(
                  icon: Icons.event_busy_rounded,
                  title: 'Yaklaşan etkinlik yok',
                  message: 'İlk etkinliği aşağıdaki düğmeyle ekleyebilirsin.',
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: events.length + 1,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, i) => i == events.length
                    ? Text(
                        'Etkinlikleri öğrenciler ekler; bilgileri uygulama '
                        'doğrulamaz.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      )
                    : _EventCard(
                        event: events[i],
                        place: places[events[i].placeId],
                        now: now,
                        onShow: (place) =>
                            showEventOnMap(ref, events[i], place),
                        onRemove: events[i].isMine
                            ? () => _remove(events[i])
                            : null,
                      ),
              );
            },
          ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.place,
    required this.now,
    required this.onShow,
    required this.onRemove,
  });

  final CampusEvent event;
  final Place? place;
  final DateTime now;
  final ValueChanged<Place> onShow;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final place = this.place;
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: WinterColors.inkMuted),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                InfoPill(
                  icon: eventCategoryIcon(event.category),
                  label: eventCategoryLabel(event.category),
                ),
                if (event.isOngoingAt(now))
                  const InfoPill(
                    label: 'Şu an sürüyor',
                    background: WinterColors.safeSoft,
                    border: WinterColors.safe,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(event.title, style: textTheme.titleLarge),
            line(Icons.schedule_rounded, formatEventTime(event, now)),
            line(
              Icons.place_rounded,
              [
                place?.name ?? 'Yeri haritada bulunamadı',
                if (event.locationNote.isNotEmpty) event.locationNote,
              ].join(' · '),
            ),
            line(Icons.groups_rounded, event.organizer),
            if (event.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(event.description),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: place == null ? null : () => onShow(place),
              icon: const Icon(Icons.map_rounded),
              label: const Text('Haritada göster'),
            ),
            if (onRemove != null) ...[
              const SizedBox(height: 4),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: WinterColors.hazard,
                ),
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Etkinliği kaldır'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
