import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../sheets/bus_sheet.dart';
import '../theme/winter_theme.dart';
import 'ui_labels.dart';

String formatMinutes(double minutes) {
  final total = minutes.round();
  if (total < 1) return '1 dk';
  if (total < 60) return '$total dk';
  final rest = total % 60;
  return '${total ~/ 60} sa${rest == 0 ? '' : ' $rest dk'}';
}

/// Yürüme, ring ve otobüs seçenekleri, tahmini süreleriyle.
class TravelModeBar extends ConsumerWidget {
  const TravelModeBar({super.key, required this.walkMeters});

  /// Yürüyerek uygun yol yoksa null.
  final double? walkMeters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(travelModeProvider);
    final plans = ref.watch(transitPlansProvider).valueOrNull ?? const {};
    return Row(
      children: [
        for (final mode in TravelMode.values) ...[
          if (mode != TravelMode.values.first) const SizedBox(width: 8),
          Expanded(
            child: _ModeButton(
              mode: mode,
              selected: mode == selected,
              time: switch (mode) {
                TravelMode.walk when walkMeters != null => formatMinutes(
                  walkMeters! / walkingMetersPerMinute,
                ),
                TravelMode.walk => null,
                _ when plans[mode] != null => formatMinutes(
                  plans[mode]!.minutes,
                ),
                _ => null,
              },
              onTap: () => ref.read(travelModeProvider.notifier).state = mode,
            ),
          ),
        ],
      ],
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.mode,
    required this.selected,
    required this.time,
    required this.onTap,
  });

  final TravelMode mode;
  final bool selected;
  final String? time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = travelModeLabel(mode);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: '$label, ${time == null ? 'uygun yol yok' : 'yaklaşık $time'}',
      onTap: onTap,
      child: Material(
        color: selected ? WinterColors.primarySoft : WinterColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? WinterColors.primary : WinterColors.border,
            width: selected ? 2 : 1.5,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(travelModeIcon(mode), size: 20, color: WinterColors.ink),
                  // Dar ekranda ve büyük yazıda taşmaz, küçülür.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      time ?? 'Yok',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: WinterColors.ink,
                      ),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Seçilen ring ya da otobüs yolculuğunun adımları.
class TransitPlanView extends ConsumerWidget {
  const TransitPlanView({super.key, required this.mode});

  final TravelMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(transitPlansProvider);
    final small = Theme.of(context).textTheme.bodySmall;
    if (plans.isLoading && !plans.hasValue) {
      return const Text('Yolculuk hesaplanıyor...');
    }
    final plan = plans.valueOrNull?[mode];
    if (plan == null) {
      return Text(
        mode == TravelMode.ring
            ? 'Bu hedef için yürümeyi kısaltan bir ring yolculuğu yok.'
            : 'Bu hedef için yürümeyi kısaltan bir otobüs yolculuğu yok.',
      );
    }
    final line = plan.line;
    final steps = [
      (
        Icons.directions_walk_rounded,
        'Durağa yürü',
        '${plan.board.name}\n${formatMeters(plan.walkTo.meters)} · ${formatMinutes(plan.walkTo.minutes)}',
      ),
      (
        travelModeIcon(mode),
        mode == TravelMode.ring
            ? 'Ringe bin'
            : '${line.code} otobüsüne bin (${line.name})',
        'İneceğin durak: ${plan.alight.name}\n${plan.stopCount} durak · ${formatMinutes(plan.rideMinutes)}',
      ),
      (
        Icons.flag_rounded,
        'Hedefe yürü',
        '${formatMeters(plan.walkFrom.meters)} · ${formatMinutes(plan.walkFrom.minutes)}',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Yaklaşık ${formatMinutes(plan.minutes)} + bekleme',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 2),
        Text(
          'Aracın durağa ne zaman geleceği bilinmediği için bekleme süresi '
          'dahil değil.',
          style: small,
        ),
        const SizedBox(height: 10),
        for (final (icon, title, detail) in steps)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 22, color: WinterColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(detail, style: small),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (line.departures.isNotEmpty) DepartureTimes(line: line),
      ],
    );
  }
}
