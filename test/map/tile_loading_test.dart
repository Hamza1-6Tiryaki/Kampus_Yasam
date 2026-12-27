import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:latlong2/latlong.dart';

import '../support/sample_campus.dart';

/// İstenen karoları kaydeder, 1x1 boş görüntü verir.
class _RecordingTiles extends TileProvider {
  final requested = <TileCoordinates>[];

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    requested.add(coordinates);
    return MemoryImage(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
        'WjR9awAAAABJRU5ErkJggg==',
      ),
    );
  }
}

void main() {
  testWidgets('hedef seçilip harita yaklaşınca o yakınlığın karoları istenir', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1604);
    tester.view.devicePixelRatio = 1.7;
    addTearDown(tester.view.reset);
    final tiles = _RecordingTiles();
    final graph = CampusGraph.fromJson(
      jsonDecode(File(AppConfig.campusGraphAsset).readAsStringSync())
          as Map<String, dynamic>,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...sampleOverrides,
          campusGraphProvider.overrideWith((ref) async => graph),
          tileProviderProvider.overrideWithValue(tiles),
        ],
        child: const KampusYasamApp(),
      ),
    );
    await tester.pumpAndSettle();
    final map = tester.element(find.byType(PolylineLayer).first);
    int zoom() => MapCamera.of(map).zoom.round();
    final before = zoom();
    expect(tiles.requested.map((t) => t.z), contains(before));

    tiles.requested.clear();
    ProviderScope.containerOf(
      map,
    ).read(destinationProvider.notifier).state = const Place(
      id: 'p',
      name: 'Kütüphane',
      category: PlaceCategory.library,
      position: LatLng(39.901188, 41.2457),
      nodeId: 'n_fuat_sezgin',
    );
    await tester.pumpAndSettle();
    expect(zoom(), greaterThan(before));
    expect(tiles.requested.map((t) => t.z), contains(zoom()));
  });
}
