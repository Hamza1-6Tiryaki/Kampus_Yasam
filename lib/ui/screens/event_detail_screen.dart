import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';
import '../widgets/community_widgets.dart';
import '../widgets/ui_labels.dart';

/// Etkinliğin tanıtım sayfası. Kaldırılırsa mesajla kapanır.
class EventDetailScreen extends ConsumerWidget {
  const EventDetailScreen({super.key, required this.event});

  final CampusEvent event;

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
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
    if (confirmed != true || !context.mounted) return;
    String error;
    try {
      await ref.read(eventRepositoryProvider).remove(event.id);
      if (!context.mounted) return;
      if (ref.read(shownEventProvider)?.event.id == event.id) {
        ref.read(shownEventProvider.notifier).state = null;
      }
      Navigator.of(context).pop('Etkinlik kaldırıldı.');
      return;
    } on NotAllowedException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Etkinlik kaldırılamadı. İnternetini kontrol et.';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
    }
  }

  void _openImage(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: SizedBox.expand(
          child: InteractiveViewer(
            maxScale: 5,
            child: EventImage(event: event, fit: BoxFit.contain),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final place = (ref.watch(placesProvider).valueOrNull ?? const <Place>[])
        .where((p) => p.id == event.placeId)
        .firstOrNull;
    final now = DateTime.now();
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: WinterColors.inkMuted),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: textTheme.bodyLarge)),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Etkinlik')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (event.imageUrl != null)
              Semantics(
                button: true,
                image: true,
                label: 'Etkinlik görseli. Büyütmek için dokun.',
                child: InkWell(
                  onTap: () => _openImage(context),
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).height * 0.4,
                    child: EventImage(event: event, fit: BoxFit.contain),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
                      if (event.isOngoingAt(now)) const OngoingPill(),
                    ],
                  ),
                  const SizedBox(height: 12),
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
                    const SizedBox(height: 18),
                    Text('Etkinlik hakkında', style: textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text(event.description, style: textTheme.bodyLarge),
                  ],
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: place == null
                        ? null
                        : () {
                            showEventOnMap(ref, event, place);
                            Navigator.of(context).pop();
                          },
                    icon: const Icon(Icons.map_rounded),
                    label: const Text('Haritada göster'),
                  ),
                  if (event.isMine) ...[
                    const SizedBox(height: 4),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: WinterColors.hazard,
                      ),
                      onPressed: () => _remove(context, ref),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Etkinliği kaldır'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Bu etkinliği bir öğrenci ekledi; bilgileri uygulama '
                    'doğrulamaz.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall,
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
