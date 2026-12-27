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

/// Karoların yüklenmesini izler, 1x1 boş görüntü verir.
class _RecordingTiles extends TileProvider {
  /// İndirilmesi başlayan ve iptal edilmeyen karolar.
  final alive = <Object, TileCoordinates>{};

  @override
  bool get supportsCancelLoading => true;

  @override
  ImageProvider getImageWithCancelLoadingSupport(
    TileCoordinates coordinates,
    TileLayer options,
    Future<void> cancelLoading,
  ) {
    final request = Object();
    cancelLoading.then((_) => alive.remove(request));
    return _TrackedImage(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
        'WjR9awAAAABJRU5ErkJggg==',
      ),
      onLoad: () => alive[request] = coordinates,
    );
  }
}

/// Harita görüntüyü gerçekten yüklemeye başlayınca haber verir.
class _TrackedImage extends MemoryImage {
  const _TrackedImage(super.bytes, {required this.onLoad});

  final VoidCallback onLoad;

  @override
  ImageStreamCompleter loadImage(MemoryImage key, ImageDecoderCallback decode) {
    onLoad();
    return super.loadImage(key, decode);
  }
}

void main() {
  testWidgets(
    'hedef seçilip harita yaklaşınca o yakınlığın karoları yüklenir',
    (tester) async {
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
      expect(tiles.alive.values.map((t) => t.z), contains(before));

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
      expect(tiles.alive.values.map((t) => t.z), contains(zoom()));
    },
  );
}
