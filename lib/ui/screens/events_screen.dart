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
import 'event_detail_screen.dart';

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

  Future<void> _open(CampusEvent event) async {
    final message = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => EventDetailScreen(event: event),
      ),
    );
    if (message != null && mounted) _snack(message);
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
                separatorBuilder: (_, _) => const SizedBox(height: 10),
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
                        onTap: () => _open(events[i]),
                      ),
              );
            },
          ),
    );
  }
}

/// Kısa özet; ayrıntılar dokununca açılan tanıtım sayfasındadır.
class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.place,
    required this.now,
    required this.onTap,
  });

  final CampusEvent event;
  final Place? place;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox.square(
                  dimension: 72,
                  child: EventImage(event: event, cacheWidth: 300),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      event.isOngoingAt(now)
                          ? 'Şu an sürüyor · ${formatClock(event.endsAt)} bitiş'
                          : formatEventTime(event, now),
                      style: textTheme.bodySmall?.copyWith(
                        color: event.isOngoingAt(now)
                            ? WinterColors.safe
                            : WinterColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      place?.name ?? 'Yeri haritada bulunamadı',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
