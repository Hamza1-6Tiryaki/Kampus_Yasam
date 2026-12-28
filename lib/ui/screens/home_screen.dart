import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../../map/campus_map.dart';
import '../sheets/account_sheet.dart';
import '../sheets/bus_sheet.dart';
import '../sheets/demo_panel_sheet.dart';
import '../sheets/place_sheet.dart';
import '../sheets/report_detail_sheet.dart';
import '../sheets/report_sheet.dart';
import '../theme/winter_theme.dart';
import '../widgets/community_widgets.dart';
import '../widgets/member_gate.dart';
import '../widgets/route_panel.dart';
import '../widgets/ui_labels.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openPlaceSheet(Place place) async {
    _searchFocus.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PlaceSheet(place: place),
    );
  }

  Future<void> _openStopSheet(BusStop stop) async {
    _searchFocus.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BusStopSheet(stop: stop),
    );
  }

  Future<void> _openAccount() async {
    _searchFocus.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const AccountSheet(),
    );
  }

  Future<void> _openReportSheet(LatLng position) async {
    _searchFocus.unfocus();
    if (!await ensureMember(context, ref) || !mounted) return;
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ReportSheet(position: position),
    );
    if (message != null && mounted) {
      _showSnack(message);
    }
  }

  Future<void> _openReportDetailSheet(Report report) async {
    _searchFocus.unfocus();
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ReportDetailSheet(report: report),
    );
    if (message != null && mounted) {
      _showSnack(message);
    }
  }

  Future<void> _openDemoPanel() async {
    _searchFocus.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const DemoPanelSheet(),
    );
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  void _startReportAtUserLocation() {
    final position = ref.read(positionProvider).valueOrNull;
    if (position == null) {
      _showSnack(
        'Konum henüz alınamadı. Haritada bir noktaya uzun basarak ihbar verebilirsin.',
      );
      return;
    }
    _openReportSheet(position);
  }

  void _toggleLayer(MapLayer layer) {
    final current = ref.read(visibleLayersProvider);
    final next = {...current};
    if (!next.remove(layer)) {
      next.add(layer);
    }
    ref.read(visibleLayersProvider.notifier).state = next;
  }

  List<Place> _filterPlaces(List<Place> places) {
    final needle = foldTurkish(_query.trim());
    if (needle.isEmpty) return const [];
    return [
      for (final place in places)
        if (foldTurkish(place.name).contains(needle) ||
            foldTurkish(placeCategoryLabel(place.category)).contains(needle))
          place,
    ];
  }

  /// Hat kodu tam yazılınca o hat en üstte çıkar: "g1", G10'dan önce gelir.
  List<BusLine> _filterLines(List<BusLine> lines) {
    final needle = foldTurkish(_query.trim());
    if (needle.isEmpty) return const [];
    final exact = <BusLine>[], others = <BusLine>[];
    for (final line in lines) {
      final code = foldTurkish(line.code);
      if (code == needle) {
        exact.add(line);
      } else if (code.startsWith(needle) ||
          needle.length > 2 && foldTurkish(line.name).contains(needle)) {
        others.add(line);
      }
    }
    return [...exact, ...others];
  }

  @override
  Widget build(BuildContext context) {
    final visibleLayers = ref.watch(visibleLayersProvider);
    final destination = ref.watch(destinationProvider);
    final places = ref.watch(placesProvider).valueOrNull ?? const <Place>[];
    final searchResults = _filterPlaces(places);
    final network = ref.watch(busNetworkProvider).valueOrNull;
    final ring = ref.watch(ringNetworkProvider).valueOrNull;
    final lineResults = _filterLines([...?ring?.lines, ...?network?.lines]);
    final selectedLine = ref.watch(selectedBusLineProvider);
    final shownEvent = ref.watch(shownEventProvider);
    // Görevli ihbar açmaz; gelenleri doğrular ve çözer.
    final canReport = ref.watch(userRoleProvider).valueOrNull != UserRole.staff;
    // Geri tuşu başka sekmedeyken haritadaki seçimi silmesin.
    final tab = ref.watch(homeTabProvider);
    final onMap = tab == 0 || tab == 1 && !canReport;
    final hasQuery = _query.trim().isNotEmpty;
    final offline = ref.watch(connectedProvider).valueOrNull == false;
    final queued = ref.watch(queuedReportCountProvider).valueOrNull ?? 0;
    ref.listen(outboxResultProvider, (_, next) {
      if (next.valueOrNull case final message?) _showSnack(message);
    });

    return PopScope(
      canPop:
          destination == null &&
          selectedLine == null &&
          shownEvent == null &&
          !hasQuery,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !onMap) return;
        if (hasQuery) {
          _clearSearch();
        } else if (selectedLine != null) {
          ref.read(selectedBusLineProvider.notifier).state = null;
        } else if (destination == null) {
          ref.read(shownEventProvider.notifier).state = null;
        } else {
          ref.read(destinationProvider.notifier).state = null;
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Column(
          children: [
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeBottom: destination != null,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CampusMap(
                        style: campusMapStyle(context),
                        layers: visibleLayers,
                        onPlaceTap: _openPlaceSheet,
                        onReportTap: _openReportDetailSheet,
                        onLongPress: canReport ? _openReportSheet : (_) {},
                        onStopTap: _openStopSheet,
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Semantics(
                                      textField: true,
                                      label: 'Mekân ya da otobüs hattı ara',
                                      child: TextField(
                                        controller: _searchController,
                                        focusNode: _searchFocus,
                                        textInputAction: TextInputAction.search,
                                        onChanged: (value) =>
                                            setState(() => _query = value),
                                        decoration: InputDecoration(
                                          hintText: 'Mekân ya da hat ara...',
                                          prefixIcon: const Icon(
                                            Icons.search_rounded,
                                            color: WinterColors.ink,
                                          ),
                                          suffixIcon: hasQuery
                                              ? Semantics(
                                                  button: true,
                                                  label: 'Aramayı temizle',
                                                  child: IconButton(
                                                    onPressed: _clearSearch,
                                                    tooltip: 'Temizle',
                                                    icon: const Icon(
                                                      Icons.close_rounded,
                                                    ),
                                                  ),
                                                )
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (ref.watch(authServiceProvider) !=
                                      null) ...[
                                    const SizedBox(width: 8),
                                    Semantics(
                                      button: true,
                                      label: 'Hesabım',
                                      child: Material(
                                        color: WinterColors.surface,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          side: const BorderSide(
                                            color: WinterColors.border,
                                            width: 1.5,
                                          ),
                                        ),
                                        child: IconButton(
                                          onPressed: _openAccount,
                                          tooltip: 'Hesabım',
                                          icon: const Icon(
                                            Icons.person_rounded,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 8),
                                  Semantics(
                                    button: true,
                                    label: 'Sunum panelini aç',
                                    child: Material(
                                      color: WinterColors.surface,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        side: const BorderSide(
                                          color: WinterColors.border,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: IconButton(
                                        onPressed: _openDemoPanel,
                                        tooltip: 'Sunum paneli',
                                        icon: const Icon(Icons.tune_rounded),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (hasQuery) ...[
                                const SizedBox(height: 6),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxHeight: 220,
                                  ),
                                  child: Material(
                                    color: WinterColors.surface,
                                    elevation: 4,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: const BorderSide(
                                        color: WinterColors.border,
                                        width: 1.5,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child:
                                        searchResults.isEmpty &&
                                            lineResults.isEmpty
                                        ? const Padding(
                                            padding: EdgeInsets.all(14),
                                            child: Text(
                                              'Eşleşen mekân ya da hat bulunamadı.',
                                            ),
                                          )
                                        : ListView.separated(
                                            shrinkWrap: true,
                                            padding: EdgeInsets.zero,
                                            itemCount:
                                                searchResults.length +
                                                lineResults.length,
                                            separatorBuilder: (_, _) =>
                                                const Divider(
                                                  height: 1,
                                                  color:
                                                      WinterColors.borderSoft,
                                                ),
                                            itemBuilder: (context, index) {
                                              if (index >=
                                                  searchResults.length) {
                                                final line =
                                                    lineResults[index -
                                                        searchResults.length];
                                                return Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                      ),
                                                  child: BusLineTile(
                                                    line: line,
                                                    onTap: () {
                                                      _clearSearch();
                                                      _searchFocus.unfocus();
                                                      showBusLine(ref, line);
                                                    },
                                                  ),
                                                );
                                              }
                                              final place =
                                                  searchResults[index];
                                              return ListTile(
                                                minTileHeight: 48,
                                                leading: Icon(
                                                  placeCategoryIcon(
                                                    place.category,
                                                  ),
                                                  color: WinterColors.primary,
                                                ),
                                                title: Text(
                                                  place.name,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                subtitle: Text(
                                                  placeCategoryLabel(
                                                    place.category,
                                                  ),
                                                ),
                                                onTap: () {
                                                  _clearSearch();
                                                  _openPlaceSheet(place);
                                                },
                                              );
                                            },
                                          ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final layer in MapLayer.values)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 8,
                                        ),
                                        child: _LayerChip(
                                          layer: layer,
                                          selected: visibleLayers.contains(
                                            layer,
                                          ),
                                          onTap: () => _toggleLayer(layer),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (destination == null) const AnnouncementBar(),
                              if (selectedLine != null)
                                SelectedBusLineBar(line: selectedLine),
                              if (shownEvent != null && destination == null)
                                ShownEventBar(shown: shownEvent),
                              if (offline || queued > 0)
                                Semantics(
                                  liveRegion: true,
                                  child: Container(
                                    margin: const EdgeInsets.only(top: 8),
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: WinterColors.pendingSoft,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: WinterColors.pending,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Text(
                                      [
                                        if (offline)
                                          'Canlı ihbarlara ulaşılamıyor. '
                                              'Görünenler eski olabilir.',
                                        if (queued > 0)
                                          '$queued ihbarın gönderilmeyi '
                                              'bekliyor.',
                                      ].join(' '),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: WinterColors.ink,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (canReport)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
                            child: Semantics(
                              button: true,
                              label: 'Yeni tehlike veya ring ihbarı ver',
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: WinterColors.hazard,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(48, 52),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: const BorderSide(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  elevation: 4,
                                ),
                                onPressed: _startReportAtUserLocation,
                                icon: const Icon(Icons.add_alert_rounded),
                                label: const Text('İhbar et'),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (destination != null)
              SafeArea(top: false, child: RoutePanel(destination: destination)),
          ],
        ),
      ),
    );
  }
}

class _LayerChip extends StatelessWidget {
  const _LayerChip({
    required this.layer,
    required this.selected,
    required this.onTap,
  });

  final MapLayer layer;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: '${mapLayerLabel(layer)} katmanı',
    child: Material(
      color: selected ? WinterColors.primary : WinterColors.surface,
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? Colors.white : WinterColors.border,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  mapLayerIcon(layer),
                  size: 18,
                  color: selected ? Colors.white : WinterColors.ink,
                ),
                const SizedBox(width: 6),
                Text(
                  mapLayerLabel(layer),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : WinterColors.ink,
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
