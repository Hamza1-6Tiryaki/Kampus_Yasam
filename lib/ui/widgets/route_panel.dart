import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';
import 'travel_modes.dart';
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

  /// [hazardId] doluysa değişikliğin nedeni o ihbardır.
  ({String text, String? hazardId})? _rerouteNotice;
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
    _speak(_narration(route));
  }

  String _narration(CampusRoute route) {
    final isFar = _isFarFrom(route, ref.read(positionProvider).valueOrNull);
    final hazard = _hazardOn(route);
    return [
      '${widget.destination.name} için rota, toplam ${formatMeters(route.meters)}.',
      if (isFar) _farWarning,
      if (hazard != null) _aheadWarning(hazard),
      if (!_arrivesOnlyOnPaper(route, isFar))
        for (final step in route.steps) step.instruction,
    ].join(' ');
  }

  static const _farWarning =
      'Kampüs yollarına uzaktasın. Rota sana en yakın kampüs noktasından başlıyor.';

  /// Hedef, uzaktaki kullanıcıya en yakın noktaysa "vardınız" demek yanlıştır.
  bool _arrivesOnlyOnPaper(CampusRoute route, bool isFar) =>
      isFar && route.edgeIds.isEmpty;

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

  ({String text, String? hazardId})? _explainChange(
    CampusRoute? old,
    CampusRoute? route,
    RouteOptions before,
    RouteOptions after,
  ) {
    if (old == null) return null;
    final hazard = _hazardOn(old);
    final avoided =
        hazard == null ||
            (route?.edgeIds.contains(hazard.nearestEdgeId) ?? false)
        ? null
        : hazard;
    if (before != after) {
      if (route == null) return null;
      final reason = after.accessible && !before.accessible
          ? 'Engelsiz yol seçildi'
          : after.warm && !before.warm
          ? avoided == null
                ? 'Rüzgâra daha kapalı yol seçildi'
                : 'Tehlikeden uzak yol seçildi'
          : 'Rota güncellendi';
      return (text: '$reason${_lengthDifference(old, route)}.', hazardId: null);
    }
    if (avoided == null) return null;
    final outcome = route == null
        ? 'Uygun başka yol bulunamadı.'
        : 'Rota değiştirildi${_lengthDifference(old, route)}.';
    return (
      text: 'Dikkat! Yolunda ${_hazardName(avoided)} var. $outcome',
      hazardId: avoided.id,
    );
  }

  /// İhbar çözüldüyse ya da süresi dolduysa ona dayanan uyarı da kalkar.
  void _dropStaleNotice() {
    final id = _rerouteNotice?.hazardId;
    if (id == null) return;
    final now = DateTime.now().toUtc();
    final stillThere = (ref.read(reportsProvider).valueOrNull ?? const []).any(
      (r) => r.id == id && r.verified && r.isActiveAt(now),
    );
    if (!stillThere) _clearComparison();
  }

  void _clearComparison() {
    ref.read(previousRouteProvider.notifier).state = null;
    setState(() => _rerouteNotice = null);
  }

  String _explainBlockers(List<RouteBlocker> blockers, bool routeVisible) {
    final kinds = blockers.map((b) => b.kind).toSet();
    final names = [
      if (kinds.contains(BlockerKind.stairs)) 'merdiven',
      if (kinds.contains(BlockerKind.ice)) 'buzlu yol',
      if (kinds.contains(BlockerKind.icicle)) 'sarkıt tehlikesi olan yol',
    ].join(' ve ');
    return 'Yolu kapatan: $names. '
        '${routeVisible ? 'Haritada kırmızıyla gösterildi.' : 'Haritada görmek için Rota katmanını aç.'}'
        '${kinds.contains(BlockerKind.stairs) ? '' : ' Tehlike giderilince yol yeniden açılır.'}';
  }

  String _hazardName(Report r) =>
      r.type == ReportType.ice ? 'buzlanma' : 'buz sarkıtı';

  String _aheadWarning(Report hazard) =>
      'Dikkat! Bu yolda ${_hazardName(hazard)} var.'
      '${ref.read(routeOptionsProvider).warm ? '' : ' Daha güvenli bir yol aramak için Sıcak seçeneğini aç.'}';

  /// Rota değişince eski anlatımı keser. Tehlike yüzünden değiştiyse ya da
  /// yeni rotanın üzerinde tehlike varsa ekranda ve sesli uyarır.
  void _onRouteResult(AsyncValue<RouteResult?> next) {
    if (next.isLoading) return;
    if (next.hasError) {
      // Konumu bilinmeyen kullanıcıya eski talimatlar okunmaz.
      _shownRoute = null;
      _stopVoice();
      _clearComparison();
      return;
    }
    final result = next.valueOrNull;
    if (result == null) return;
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
    if (changed && _isProgress(old, route)) {
      final wasSpeaking = _speaking;
      _stopVoice();
      _clearComparison();
      if (wasSpeaking) {
        _speak(_narration(route!));
      } else if (aheadIsNew) {
        _speak(_aheadWarning(ahead));
      }
      return;
    }
    if (!changed) _dropStaleNotice();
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
      if (notice?.hazardId != null) notice!.text,
      if (aheadIsNew) _aheadWarning(ahead),
    ];
    // Ring ya da otobüs seçiliyken yürüme rotasının uyarısı okunmaz.
    if (messages.isNotEmpty &&
        ref.read(travelModeProvider) == TravelMode.walk) {
      _speak(messages.join(' '));
    }
  }

  void _close() => ref.read(destinationProvider.notifier).state = null;

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(routeOptionsProvider);
    final routeAsync = ref.watch(routeResultProvider);
    ref.watch(reportsProvider);
    final position = ref.watch(positionProvider);
    final routeVisible = ref
        .watch(visibleLayersProvider)
        .contains(MapLayer.route);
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
    final mode = ref.watch(travelModeProvider);
    final isWalking = mode == TravelMode.walk;
    ref.listen(travelModeProvider, (_, next) {
      if (next != TravelMode.walk) setState(_stopVoice);
    });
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
              TravelModeBar(walkMeters: routeAsync.valueOrNull?.route?.meters),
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
              if (_rerouteNotice case final notice? when isWalking) ...[
                _NoticeBox(
                  notice.text,
                  detail: routeVisible
                      ? 'Haritadaki kesikli çizgi eski yolun.'
                      : null,
                  isHazard: notice.hazardId != null,
                ),
                const SizedBox(height: 12),
              ],
              for (final warning in [
                if (hazardAhead != null && isWalking)
                  _aheadWarning(hazardAhead),
                if (isFar && isWalking) _farWarning,
              ]) ...[_NoticeBox(warning), const SizedBox(height: 12)],
              if (!isWalking)
                TransitPlanView(mode: mode)
              else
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
                      border: Border.all(
                        color: WinterColors.hazard,
                        width: 1.5,
                      ),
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
                                ? locationSourceProvider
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
                      final blockers = result.blockers;
                      return blockers.isEmpty
                          ? const _NoticeBox(
                              'Buraya giden kayıtlı bir kampüs yolu yok.',
                            )
                          : _NoticeBox(
                              'Seçtiğin koşullara uygun güvenli yol bulunamadı.',
                              detail: _explainBlockers(blockers, routeVisible),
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
                        if (options.accessible) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Haritada kayıtlı merdivenlerden geçmez. Bazı '
                            'merdiven ve bordürler kayıtlı olmayabilir.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                        if (route.steps.isNotEmpty &&
                            !_arrivesOnlyOnPaper(route, isFar)) ...[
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
                                          child: Text(
                                            route.steps[i].instruction,
                                          ),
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
