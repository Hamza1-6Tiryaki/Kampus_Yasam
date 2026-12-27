import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';
import 'ui_labels.dart';

class RoutePanel extends ConsumerStatefulWidget {
  const RoutePanel({super.key, required this.destination});

  final Place destination;

  @override
  ConsumerState<RoutePanel> createState() => _RoutePanelState();
}

class _RoutePanelState extends ConsumerState<RoutePanel> {
  late final VoiceGuide _voice = ref.read(voiceGuideProvider);
  bool _speaking = false;
  int _speechId = 0;
  bool _stepsExpanded = true;
  CampusRoute? _shownRoute;
  String? _hazardNotice;

  @override
  void didUpdateWidget(covariant RoutePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destination.id != widget.destination.id) {
      _stopVoice();
      _shownRoute = null;
      _hazardNotice = null;
    }
  }

  @override
  void dispose() {
    _stopVoice();
    super.dispose();
  }

  void _stopVoice() {
    if (!_speaking) return;
    _speechId++;
    _speaking = false;
    _voice.stop();
  }

  Future<void> _speak(String text) async {
    final id = ++_speechId;
    setState(() => _speaking = true);
    try {
      await _voice.speak(text);
    } catch (_) {
      // Ses çalışmasa da aynı bilgi ekranda yazılıdır.
    } finally {
      if (mounted && id == _speechId) setState(() => _speaking = false);
    }
  }

  void _toggleVoice(CampusRoute route) {
    if (_speaking) {
      setState(_stopVoice);
      return;
    }
    _speak(
      [
        '${widget.destination.name} için rota, toplam ${formatMeters(route.meters)}.',
        for (final step in route.steps) step.instruction,
      ].join(' '),
    );
  }

  /// Rota değişince eski anlatımı keser; sebep yoldaki onaylı bir tehlikeyse
  /// hem ekranda hem sesli uyarır.
  void _onRouteResult(AsyncValue<RouteResult?> next) {
    final result = next.valueOrNull;
    if (next.isLoading || result == null) return;
    final old = _shownRoute;
    final route = result.route;
    _shownRoute = route;
    if (old == null || listEquals(old.edgeIds, route?.edgeIds)) return;

    setState(_stopVoice);
    final now = DateTime.now().toUtc();
    final hazard = (ref.read(reportsProvider).valueOrNull ?? const <Report>[])
        .where(
          (r) =>
              r.type.affectsRoute &&
              r.verified &&
              r.isActiveAt(now) &&
              old.edgeIds.contains(r.nearestEdgeId),
        )
        .firstOrNull;
    if (hazard == null) {
      setState(() => _hazardNotice = null);
      return;
    }
    final notice =
        'Dikkat! Yolunda ${hazard.type == ReportType.ice ? 'buzlanma' : 'buz sarkıtı'} var. '
        '${route == null ? 'Uygun başka yol bulunamadı.' : 'Rota değiştirildi.'}';
    setState(() => _hazardNotice = notice);
    _speak(notice);
  }

  void _close() => ref.read(destinationProvider.notifier).state = null;

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(routeOptionsProvider);
    final routeAsync = ref.watch(routeResultProvider);
    if (!routeAsync.isLoading) _shownRoute ??= routeAsync.valueOrNull?.route;
    ref.listen(routeResultProvider, (_, next) => _onRouteResult(next));
    final maxHeight = MediaQuery.sizeOf(context).height * 0.48;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Material(
        color: WinterColors.surface,
        elevation: 6,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          side: BorderSide(color: WinterColors.border, width: 1.5),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.navigation_rounded,
                    color: WinterColors.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.destination.name,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Rotayı kapat',
                    child: IconButton(
                      onPressed: _close,
                      tooltip: 'Kapat',
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _RouteOptionToggle(
                    label: 'Sıcak',
                    icon: Icons.wb_sunny_rounded,
                    value: options.warm,
                    onChanged: (value) {
                      ref.read(routeOptionsProvider.notifier).state = options
                          .copyWith(warm: value);
                    },
                  ),
                  _RouteOptionToggle(
                    label: 'Engelsiz',
                    icon: Icons.accessible_rounded,
                    value: options.accessible,
                    onChanged: (value) {
                      ref.read(routeOptionsProvider.notifier).state = options
                          .copyWith(accessible: value);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_hazardNotice case final notice?) ...[
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: WinterColors.hazardSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: WinterColors.hazard,
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      notice,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: WinterColors.ink,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              routeAsync.when(
                skipLoadingOnReload: true,
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      SizedBox(width: 12),
                      Expanded(child: Text('Rota hesaplanıyor...')),
                    ],
                  ),
                ),
                error: (_, _) => Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: WinterColors.hazardSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: WinterColors.hazard, width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Rota şu an hesaplanamıyor.',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: WinterColors.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () => ref.invalidate(routeResultProvider),
                        child: const Text('Tekrar dene'),
                      ),
                    ],
                  ),
                ),
                data: (result) {
                  if (result == null) return const SizedBox.shrink();
                  if (result.noSafeRoute) {
                    return Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: WinterColors.hazardSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: WinterColors.hazard,
                            width: 1.5,
                          ),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.block_rounded,
                              color: WinterColors.hazard,
                              size: 22,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Seçtiğin koşullara uygun güvenli yol bulunamadı. Güvensiz rota önerilmez.',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: WinterColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final route = result.route!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: WinterColors.primarySoft,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: WinterColors.primary,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              'Mesafe: ${formatMeters(route.meters)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: WinterColors.ink,
                              ),
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: () => _toggleVoice(route),
                            icon: Icon(
                              _speaking
                                  ? Icons.stop_rounded
                                  : Icons.volume_up_rounded,
                            ),
                            label: Text(_speaking ? 'Durdur' : 'Sesli okut'),
                          ),
                        ],
                      ),
                      if (route.steps.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(
                              () => _stepsExpanded = !_stepsExpanded,
                            ),
                            icon: Icon(
                              _stepsExpanded
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                            ),
                            label: Text(
                              _stepsExpanded
                                  ? 'Adımları gizle (${route.steps.length})'
                                  : 'Adımları göster (${route.steps.length})',
                            ),
                          ),
                        ),
                        if (_stepsExpanded)
                          Column(
                            children: [
                              for (var i = 0; i < route.steps.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        constraints: const BoxConstraints(
                                          minWidth: 28,
                                          minHeight: 28,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: WinterColors.ink,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          '${i + 1}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(route.steps[i].instruction),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        formatMeters(route.steps[i].meters),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: WinterColors.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteOptionToggle extends StatelessWidget {
  const _RouteOptionToggle({
    required this.label,
    required this.icon,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    label: '$label rota seçeneği',
    child: Material(
      color: value ? WinterColors.primarySoft : WinterColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: value ? WinterColors.primary : WinterColors.border,
          width: value ? 2 : 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: WinterColors.ink),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: WinterColors.ink,
                  ),
                ),
                const SizedBox(width: 4),
                Switch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
