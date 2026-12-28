import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../../map/campus_map.dart';
import 'assistant_screen.dart';
import '../sheets/account_sheet.dart';
import '../sheets/bus_sheet.dart';
import '../sheets/place_sheet.dart';
import '../sheets/report_detail_sheet.dart';
import '../sheets/report_sheet.dart';
import '../sheets/settings_sheet.dart';
import '../theme/winter_theme.dart';
import '../widgets/community_widgets.dart';
import '../widgets/member_gate.dart';
import '../widgets/route_panel.dart';
import '../widgets/ui_labels.dart';
import '../widgets/common.dart';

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

  void _snack(String message) {
    if (mounted) showSnack(context, message);
  }

  Future<void> _openPlaceSheet(Place place) async {
    _searchFocus.unfocus();
    await openSheet<void>(context, PlaceSheet(place: place));
  }

  Future<void> _openStopSheet(BusStop stop) async {
    _searchFocus.unfocus();
    await openSheet<void>(context, BusStopSheet(stop: stop));
  }

  Future<void> _openAccount() async {
    _searchFocus.unfocus();
    await openSheet<void>(context, const AccountSheet());
  }

  Future<void> _openReportSheet(LatLng position) async {
    _searchFocus.unfocus();
    if (!await ensureMember(context) || !mounted) return;
    final message = await openSheet<String>(
      context,
      ReportSheet(position: position),
    );
    if (message != null && mounted) {
      _snack(message);
    }
  }

  Future<void> _openReportDetailSheet(Report report) async {
    _searchFocus.unfocus();
    final message = await openSheet<String>(
      context,
      ReportDetailSheet(report: report),
    );
    if (message != null && mounted) {
      _snack(message);
    }
  }

  Future<void> _openSettings() async {
    _searchFocus.unfocus();
    await openSheet<void>(context, const SettingsSheet());
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  void _startReportAtUserLocation() {
    final position = ref.read(positionProvider).valueOrNull;
    if (position == null) {
      _snack(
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
      if (next.valueOrNull case final message?) _snack(message);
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
          ref.read(routeStartProvider.notifier).state = null;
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
                        style: campusMapStyle(),
                        layers: visibleLayers,
                        onPlaceTap: _openPlaceSheet,
                        onReportTap: _openReportDetailSheet,
                        onLongPress: canReport ? _openReportSheet : (_) {},
                        onStopTap: _openStopSheet,
                      ),
                    ),
                    // Yükseklik sınırsız: dar ekranda taşma yerine altta kesilir.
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
                              _buildTopBar(hasQuery: hasQuery),
                              if (hasQuery)
                                _buildResults(searchResults, lineResults),
                              const SizedBox(height: 8),
                              _buildLayers(visibleLayers),
                              if (destination == null) const AnnouncementBar(),
                              if (selectedLine != null)
                                SelectedBusLineBar(line: selectedLine),
                              if (shownEvent != null && destination == null)
                                ShownEventBar(shown: shownEvent),
                              if (offline || queued > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: NoticeBox(
                                    [
                                      if (offline)
                                        'Canlı ihbarlara ulaşılamıyor. '
                                            'Görünenler eski olabilir.',
                                      if (queued > 0)
                                        '$queued ihbarın gönderilmeyi bekliyor.',
                                    ].join(' '),
                                    tone: NoticeTone.warning,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (destination == null)
                      _buildAssistantButton(aboveReport: canReport),
                    if (canReport) _buildReportButton(),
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

  Widget _buildTopBar({required bool hasQuery}) => Row(
    children: [
      Expanded(
        child: Semantics(
          textField: true,
          label: 'Mekân ya da otobüs hattı ara',
          child: TextField(
            controller: _searchController,
            focusNode: _searchFocus,
            textInputAction: TextInputAction.search,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Mekân ya da hat ara...',
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: WinterColors.ink,
              ),
              suffixIcon: hasQuery
                  ? IconButton(
                      onPressed: _clearSearch,
                      tooltip: 'Aramayı temizle',
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
          ),
        ),
      ),
      for (final (tooltip, icon, onPressed) in [
        if (ref.watch(authServiceProvider) != null)
          ('Hesabım', Icons.person_rounded, _openAccount),
        ('Ayarlar', Icons.settings_rounded, _openSettings),
      ]) ...[
        const SizedBox(width: 8),
        Material(
          color: WinterColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: WinterColors.border, width: 1.5),
          ),
          child: IconButton(
            onPressed: onPressed,
            tooltip: tooltip,
            icon: Icon(icon),
          ),
        ),
      ],
    ],
  );

  Widget _buildResults(List<Place> places, List<BusLine> lines) => Container(
    margin: const EdgeInsets.only(top: 6),
    constraints: const BoxConstraints(maxHeight: 220),
    child: Material(
      color: WinterColors.surface,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: WinterColors.border, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: places.isEmpty && lines.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(14),
              child: Text('Eşleşen mekân ya da hat bulunamadı.'),
            )
          : ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: places.length + lines.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: WinterColors.borderSoft),
              itemBuilder: (_, i) => i < places.length
                  ? _placeResult(places[i])
                  : _lineResult(lines[i - places.length]),
            ),
    ),
  );

  Widget _placeResult(Place place) => ListTile(
    minTileHeight: 48,
    leading: Icon(
      placeCategoryIcon(place.category),
      color: WinterColors.primary,
    ),
    title: Text(
      place.name,
      style: const TextStyle(fontWeight: FontWeight.w700),
    ),
    subtitle: Text(placeCategoryLabel(place.category)),
    onTap: () {
      _clearSearch();
      _openPlaceSheet(place);
    },
  );

  Widget _lineResult(BusLine line) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: BusLineTile(
      line: line,
      onTap: () {
        _clearSearch();
        _searchFocus.unfocus();
        showBusLine(ref, line);
      },
    ),
  );

  Widget _buildLayers(Set<MapLayer> visible) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final layer in MapLayer.values)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SelectionButton(
              label: mapLayerLabel(layer),
              icon: mapLayerIcon(layer),
              semanticLabel: '${mapLayerLabel(layer)} katmanı',
              selected: visible.contains(layer),
              onTap: () => _toggleLayer(layer),
              elevation: 2,
            ),
          ),
      ],
    ),
  );

  /// Sol altta harita uyarıları çıktığı için sağda, ihbar düğmesinin üstünde.
  Widget _buildAssistantButton({required bool aboveReport}) => Positioned(
    right: 0,
    bottom: 0,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, aboveReport ? 96 : 32),
        child: FloatingActionButton(
          heroTag: 'asistan',
          onPressed: () {
            _searchFocus.unfocus();
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AssistantScreen()),
            );
          },
          tooltip: 'AtaAsistan\'a sor',
          backgroundColor: WinterColors.primary,
          foregroundColor: Colors.white,
          shape: const CircleBorder(
            side: BorderSide(color: Colors.white, width: 2),
          ),
          child: const Icon(Icons.support_agent_rounded, size: 30),
        ),
      ),
    ),
  );

  Widget _buildReportButton() => Positioned(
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
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Colors.white, width: 2),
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
  );
}
