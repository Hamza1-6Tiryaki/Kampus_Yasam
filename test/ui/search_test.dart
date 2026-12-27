import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:latlong2/latlong.dart';

import '../support/sample_campus.dart';

const _names = ['Mühendislik Fakültesi', 'İLAHİYAT FAKÜLTESİ', 'Çağrı Işık'];

void main() {
  setUp(rootBundle.clear);

  testWidgets('arama Türkçe karakter ve harf büyüklüğüne takılmaz', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...sampleOverrides,
          tilesEnabledProvider.overrideWith((ref) => false),
          placesProvider.overrideWith(
            (ref) => Stream.value([
              for (final name in _names)
                Place(
                  id: name,
                  name: name,
                  category: PlaceCategory.building,
                  position: const LatLng(39.9, 41.24),
                ),
            ]),
          ),
        ],
        child: const KampusYasamApp(),
      ),
    );
    await tester.pumpAndSettle();
    for (final (query, name) in const [
      ('muhendislik', 'Mühendislik Fakültesi'),
      ('MÜHENDİSLİK', 'Mühendislik Fakültesi'),
      ('ilahiyat', 'İLAHİYAT FAKÜLTESİ'),
      ('cagri isik', 'Çağrı Işık'),
    ]) {
      await tester.enterText(find.byType(TextField).first, query);
      await tester.pumpAndSettle();
      expect(find.text(name), findsOneWidget, reason: query);
      expect(find.text('Eşleşen mekân ya da hat bulunamadı.'), findsNothing);
    }
  });
}
