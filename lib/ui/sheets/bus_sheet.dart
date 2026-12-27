import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';

/// Durağın adı, numarası ve oradan geçen hatlar. Hatta dokununca güzergâhı
/// haritada açılır.
class BusStopSheet extends ConsumerWidget {
  const BusStopSheet({super.key, required this.stop});

  final BusStop stop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final ring = ref.watch(ringNetworkProvider).valueOrNull;
    final isRing = ring?.stops[stop.id] == stop;
    final network = isRing ? ring : ref.watch(busNetworkProvider).valueOrNull;
    final lines = network?.linesAt(stop.id) ?? const <BusLine>[];
    final planner = ref.watch(routePlannerProvider).valueOrNull;
    final canWalk = planner?.nearestEdgeId(stop.position) != null;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isRing
                    ? Icons.airport_shuttle_rounded
                    : Icons.directions_bus_rounded,
                color: WinterColors.ring,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(stop.name, style: text.titleLarge)),
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                tooltip: 'Kapat',
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          Text(
            isRing ? 'Ring durağı (yeri yaklaşık)' : 'Durak no: ${stop.id}',
            style: text.bodySmall,
          ),
          if (canWalk) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                ref.read(selectedBusLineProvider.notifier).state = null;
                ref.read(destinationProvider.notifier).state = Place(
                  id: 'durak_${stop.id}',
                  name: stop.name,
                  category: PlaceCategory.ringStop,
                  position: stop.position,
                  nodeId: planner!.nearestNodeId(stop.position),
                );
                Navigator.of(context).pop();
              },
              icon: const Icon(Icons.directions_walk_rounded),
              label: const Text('Durağa yol tarifi'),
            ),
          ],
          const SizedBox(height: 16),
          Text('Geçen hatlar', style: text.titleMedium),
          const SizedBox(height: 4),
          if (lines.isEmpty) const Text('Hat bilgisi yok.'),
          for (final line in lines)
            BusLineTile(
              line: line,
              onTap: () {
                showBusLine(ref, line);
                Navigator.of(context).pop();
              },
            ),
          for (final line in lines)
            if (line.departures.isNotEmpty) DepartureTimes(line: line),
          if (!isRing) ...[
            const SizedBox(height: 8),
            Text(
              'Güzergâhlar bilgi amaçlıdır; kalkış saatleri için Erzurum Kart '
              'uygulamasına bak.',
              style: text.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// Hattı haritada açar; yürüme rotası varsa kapatır.
void showBusLine(WidgetRef ref, BusLine line) {
  ref.read(destinationProvider.notifier).state = null;
  final isRing =
      ref.read(ringNetworkProvider).valueOrNull?.lines.contains(line) ?? false;
  final layers = ref.read(visibleLayersProvider);
  ref.read(visibleLayersProvider.notifier).state = {
    ...layers,
    isRing ? MapLayer.ring : MapLayer.bus,
  };
  ref.read(selectedBusLineProvider.notifier).state = line;
}

class DepartureTimes extends StatelessWidget {
  const DepartureTimes({super.key, required this.line});

  final BusLine line;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Text('Sefer saatleri', style: text.titleMedium),
        const SizedBox(height: 4),
        Text(line.departures.join(' · '), style: text.bodyLarge),
        if (line.note case final note?) ...[
          const SizedBox(height: 4),
          Text(note, style: text.bodySmall),
        ],
      ],
    );
  }
}

/// Hattın durakları ve varsa saatleri.
class BusLineSheet extends StatelessWidget {
  const BusLineSheet({super.key, required this.line, required this.stops});

  final BusLine line;
  final List<BusStop> stops;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BusLineBadge(code: line.code),
              const SizedBox(width: 10),
              Expanded(child: Text(line.name, style: text.titleLarge)),
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                tooltip: 'Kapat',
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          if (line.departures.isNotEmpty) DepartureTimes(line: line),
          const SizedBox(height: 16),
          Text('Duraklar', style: text.titleMedium),
          const SizedBox(height: 8),
          for (final (index, stop) in stops.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text('${index + 1}. ${stop.name}'),
            ),
        ],
      ),
    );
  }
}

class BusLineTile extends StatelessWidget {
  const BusLineTile({super.key, required this.line, required this.onTap});

  final BusLine line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    minTileHeight: 48,
    leading: BusLineBadge(code: line.code),
    title: Text(line.name, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text('${line.stopIds.length} durak'),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

class BusLineBadge extends StatelessWidget {
  const BusLineBadge({super.key, required this.code});

  final String code;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 48),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: WinterColors.ring,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      code,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
    ),
  );
}

/// Haritada açık olan hattın adı ve kapatma düğmesi.
class SelectedBusLineBar extends ConsumerWidget {
  const SelectedBusLineBar({super.key, required this.line});

  final BusLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.only(left: 10),
    decoration: BoxDecoration(
      color: WinterColors.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: WinterColors.ring, width: 1.5),
    ),
    child: Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () {
              final stops = {
                ...?ref.read(busNetworkProvider).valueOrNull?.stops,
                ...?ref.read(ringNetworkProvider).valueOrNull?.stops,
              };
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => BusLineSheet(
                  line: line,
                  stops: [for (final id in line.stopIds) ?stops[id]],
                ),
              );
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  BusLineBadge(code: line.code),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          line.departures.isEmpty
                              ? 'Durakları gör'
                              : 'Saatleri ve durakları gör',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: () =>
              ref.read(selectedBusLineProvider.notifier).state = null,
          tooltip: 'Hattı kapat',
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );
}
