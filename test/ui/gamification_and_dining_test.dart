import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:kampus_yasam/ui/sheets/account_sheet.dart';
import 'package:kampus_yasam/ui/sheets/place_sheet.dart';
import 'package:kampus_yasam/ui/theme/winter_theme.dart';
import 'package:kampus_yasam/ui/widgets/gamification_card.dart';
import 'package:latlong2/latlong.dart';

import '../support/sample_campus.dart';

class _MemberAuth implements AuthService {
  const _MemberAuth(this.email);
  final String email;

  @override
  Stream<Account?> watchAccount() => Stream.value(Account(email: email));

  @override
  Future<void> saveProfileEmail(String email) async {}

  @override
  Future<void> continueAsGuest() async {}

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets(
    'AccountSheet içinde Kampüs Puanı ve 3 rozet taşmasız gösterilir',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      const stats = UserGamificationStats(
        userId: 'u1',
        points: 55,
        hazardReportCount: 1,
        totalReportCount: 1,
        confirmVoteCount: 1,
        placePulseCount: 2,
        reviewCount: 1,
        staffResolvedBonusCount: 1,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...sampleOverrides,
            authServiceProvider.overrideWithValue(
              const _MemberAuth('ayse@ogr.atauni.edu.tr'),
            ),
            userGamificationStatsProvider.overrideWith((ref) async => stats),
          ],
          child: MaterialApp(
            theme: winterTheme(),
            home: const Scaffold(body: AccountSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kampüs Puanı & Rozetler'), findsOneWidget);
      expect(find.text('55 Puan'), findsOneWidget);
      expect(find.text('Buz Avcısı'), findsOneWidget);
      expect(find.text('Kampüs Rehberi'), findsOneWidget);
      expect(find.text('Kış Kahramanı'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PlaceSheet yemekhanede Bugün yemekhaneye gideceğim sayacını artırır ve tekilleştirir',
    (tester) async {
      final placeRepo = CampusPlaceRepository(
        session: SessionServiceImpl(userId: 'ogrenci1'),
      );
      addTearDown(placeRepo.dispose);
      placeRepo.loadFromJsonStrings(
        File(AppConfig.seedPlacesAsset).readAsStringSync(),
        File(AppConfig.seedReviewsAsset).readAsStringSync(),
      );
      const dining = Place(
        id: 'p_merkezi_yemekhane',
        name: 'Merkezi Yemekhane (Mediko Sosyal)',
        category: PlaceCategory.dining,
        position: LatLng(39.898068, 41.246658),
        nodeId: 'n_merkezi_yemekhane',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...sampleOverrides,
            placeRepositoryProvider.overrideWithValue(placeRepo),
          ],
          child: MaterialApp(
            theme: winterTheme(),
            home: const Scaffold(body: PlaceSheet(place: dining)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Yemekhane katılımı (israf önleme)'), findsOneWidget);
      expect(find.text('Bugün henüz bildiren olmadı.'), findsOneWidget);

      final button = find.text('Bugün yemekhaneye gideceğim');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.text('Bugün 1 kişi gideceğini bildirdi.'), findsOneWidget);
      expect(find.text('Katılımın kaydedildi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
