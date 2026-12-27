import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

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
  RouteOptions _shownOptions = const RouteOptions();
  ({String text, bool isHazard})? _rerouteNotice;
  String? _hazardAheadId;

  @override
  void didUpdateWidget(covariant RoutePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destination.id != widget.destination.id) {
      _stopVoice();
      _shownRoute = null;
      _rerouteNotice = null;
      _hazardAheadId = null;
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
    final hazard = _hazardOn(route);
    _speak(
      [
        '${widget.destination.name} için rota, toplam ${formatMeters(route.meters)}.',
        if (hazard != null) _aheadWarning(hazard),
        for (final step in route.steps) step.instruction,
      ].join(' '),
    );
  }

  /// Rotanın üzerindeki en şiddetli onaylı buzlanma ya da sarkıt.
  Report? _hazardOn(CampusRoute? route) {
    if (route == null) return null;
    final now = DateTime.now().toUtc();
    Report? worst;
    for (final r in ref.read(reportsProvider).valueOrNull ?? const <Report>[]) {
      if (r.type.affectsRoute &&
          r.verified &&
          r.isActiveAt(now) &&
          route.edgeIds.contains(r.nearestEdgeId) &&
          r.severity > (worst?.severity ?? 0)) {
        worst = r;
      }
    }
    return worst;
  }

  /// Yürüdükçe rotanın yalnızca başı kısalır; bu bir rota değişikliği değildir.
  bool _isProgress(CampusRoute? old, CampusRoute? route) {
    if (old == null || route == null) return false;
    final walked = old.edgeIds.length - route.edgeIds.length;
    return walked > 0 && listEquals(old.edgeIds.sublist(walked), route.edgeIds);
  }

  /// Rota en yakın kampüs noktasından başlar; kullanıcı oradan uzaksa bilmeli.
  bool _isFarFrom(CampusRoute? route, LatLng? position) =>
      route != null &&
      position != null &&
      const Distance()(position, route.points.first) > 150;

  /// Başlangıç da değiştiyse iki uzunluk karşılaştırılamaz; boş döner.
  String _lengthDifference(CampusRoute old, CampusRoute route) {
    if (old.nodeIds.first != route.nodeIds.first) return '';
    final meters = (route.meters - old.meters).round();
    if (meters == 0) return ', uzunluğu aynı';
    return ', ${formatMeters(meters.abs().toDouble())} daha ${meters > 0 ? 'uzun' : 'kısa'}';
  }

  ({String text, bool isHazard})? _explainChange(
    CampusRoute? old,
    CampusRoute? route,
    RouteOptions before,
    RouteOptions after,
  ) {
    if (old == null) return null;
    final avoided = _hazardOn(old);
    if (avoided != null) {
      final outcome = route == null
          ? 'Uygun başka yol bulunamadı.'
          : 'Rota değiştirildi${_lengthDifference(old, route)}.';
      return (
        text: 'Dikkat! Yolunda ${_hazardName(avoided)} var. $outcome',
        isHazard: true,
      );
    }
    if (route == null || before == after) return null;
    final reason = after.accessible && !before.accessible
        ? 'Merdivensiz yol seçildi'
        : after.warm && !before.warm
        ? 'Rüzgâra daha kapalı yol seçildi'
        : 'Rota güncellendi';
    return (text: '$reason${_lengthDifference(old, route)}.', isHazard: false);
  }

  String _hazardName(Report r) =>
      r.type == ReportType.ice ? 'buzlanma' : 'buz sarkıtı';

  String _aheadWarning(Report hazard) =>
      'Dikkat! Bu yolda ${_hazardName(hazard)} var.'
      '${ref.read(routeOptionsProvider).warm ? '' : ' Daha güvenli bir yol aramak için Sıcak seçeneğini aç.'}';

  /// Rota değişince eski anlatımı keser. Tehlike yüzünden değiştiyse ya da
  /// yeni rotanın üzerinde tehlike varsa ekranda ve sesli uyarır.
  void _onRouteResult(AsyncValue<RouteResult?> next) {
    final result = next.valueOrNull;
    if (next.isLoading || result == null) return;
    final old = _shownRoute;
    final route = result.route;
    final changed = !listEquals(old?.edgeIds, route?.edgeIds);
    final ahead = _hazardOn(route);
    final aheadIsNew = ahead != null && ahead.id != _hazardAheadId;
    final optionsBefore = _shownOptions;
    _shownOptions = ref.read(routeOptionsProvider);
    final previousRoute = ref.read(previousRouteProvider.notifier);
    _shownRoute = route;
    _hazardAheadId = ahead?.id;
    if (changed && !aheadIsNew && _isProgress(old, route)) {
      previousRoute.state = null;
      setState(() => _rerouteNotice = null);
      return;
    }
    if (!changed && !aheadIsNew) return;

    setState(() {
      _stopVoice();
      if (changed) {
        _rerouteNotice = _explainChange(
          old,
          route,
          optionsBefore,
          _shownOptions,
        );
        previousRoute.state = _rerouteNotice == null ? null : old;
      }
    });
    final notice = changed ? _rerouteNotice : null;
    final messages = [
      if (notice != null && notice.isHazard) notice.text,
      if (aheadIsNew) _aheadWarning(ahead),
    ];
    if (messages.isNotEmpty) _speak(messages.join(' '));
  }

  void _close() => ref.read(destinationProvider.notifier).state = null;

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(routeOptionsProvider);
    final routeAsync = ref.watch(routeResultProvider);
    ref.watch(reportsProvider);
    final position = ref.watch(positionProvider);
    final isFar = _isFarFrom(
      routeAsync.valueOrNull?.route,
      position.valueOrNull,
    );
    final hazardAhead = _hazardOn(routeAsync.valueOrNull?.route);
    if (!routeAsync.isLoading && _shownRoute == null) {
      _shownRoute = routeAsync.valueOrNull?.route;
      _shownOptions = options;
      _hazardAheadId = hazardAhead?.id;
    }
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
              if (_rerouteNotice case final notice?) ...[
                _NoticeBox(
                  notice.text,
                  detail: 'Haritadaki kesikli çizgi eski yolun.',
                  isHazard: notice.isHazard,
                ),
                const SizedBox(height: 12),
              ],
              for (final warning in [
                if (hazardAhead != null) _aheadWarning(hazardAhead),
                if (isFar)
                  'Kampüs yollarına uzaktasın. Rota sana en yakın kampüs noktasından başlıyor.',
              ]) ...[_NoticeBox(warning), const SizedBox(height: 12)],
              routeAsync.when(
                skipLoadingOnReload: routeAsync.valueOrNull != null,
                loading: () => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          position.isLoading
                              ? 'Konumun bekleniyor...'
                              : 'Rota hesaplanıyor...',
                        ),
                      ),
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
                      Text(
                        position.hasError
                            ? 'Konumuna ulaşılamıyor. Konum iznini ve GPS\'i kontrol et.'
                            : 'Rota şu an hesaplanamıyor.',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: WinterColors.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () => ref.invalidate(
                          position.hasError
                              ? positionProvider
                              : routeResultProvider,
                        ),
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
    container: true,
    excludeSemantics: true,
    toggled: value,
    label: '$label rota seçeneği',
    onTap: () => onChanged(!value),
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
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: WinterColors.ink,
                    ),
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

class _NoticeBox extends StatelessWidget {
  const _NoticeBox(this.message, {this.detail, this.isHazard = true});

  final String message;
  final String? detail;
  final bool isHazard;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isHazard ? WinterColors.hazardSoft : WinterColors.primarySoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isHazard ? WinterColors.hazard : WinterColors.primary,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: WinterColors.ink,
            ),
          ),
          if (detail case final detail?)
            Text(detail, style: const TextStyle(color: WinterColors.ink)),
        ],
      ),
    ),
  );
}
