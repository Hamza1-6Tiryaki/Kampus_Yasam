import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/ui/sheets/account_sheet.dart';
import 'package:kampus_yasam/ui/widgets/gamification_card.dart';

class _GamificationBackend implements LiveBackend {
  final changes = StreamController<LiveTable>.broadcast();
  Map<String, Object?> stats = {
    'points': 20,
    'hazardReportCount': 1,
    'totalReportCount': 1,
    'confirmVoteCount': 0,
    'reviewCount': 0,
  };
  int statsCalls = 0;

  @override
  String? get userId => 'u1';

  @override
  Future<List<Map<String, dynamic>>> fetch(LiveTable table) async => const [];

  @override
  Future<Object?> call(String function, Map<String, Object?> params) async {
    if (function == 'my_gamification_stats') {
      statsCalls++;
      return stats;
    }
    return null;
  }

  @override
  Stream<LiveTable> watchChanges() => changes.stream;

  @override
  Stream<bool> watchConnected() => Stream.value(true);
}

void main() {
  testWidgets(
    'AccountSheet üye kullanıcıya Kampüs Puanı ve 3 rozeti dar ekranda taşmadan gösterir',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountProvider.overrideWith(
              (_) =>
                  Stream.value(const Account(email: 'mirac@ogr.atauni.edu.tr')),
            ),
            userGamificationStatsProvider.overrideWith(
              (_) async => const UserGamificationStats(
                points: 55,
                hazardReportCount: 1,
                totalReportCount: 1,
                confirmVoteCount: 1,
                reviewCount: 1,
              ),
            ),
          ],
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(2.0),
              ),
              child: const Scaffold(body: AccountSheet()),
            ),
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

  testWidgets('AccountSheet misafir kullanıcıda puan kartını gizler', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountProvider.overrideWith((_) => Stream.value(const Account())),
        ],
        child: const MaterialApp(home: Scaffold(body: AccountSheet())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Giriş yap'), findsOneWidget);
    expect(find.text('Kayıt ol'), findsOneWidget);
    expect(find.text('Çıkış yap'), findsOneWidget);
    expect(find.text('Kampüs Puanı & Rozetler'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'GamificationCard canlı ihbar ve yorum değişikliklerinde puanı yeniler ve kapanınca aboneliği iptal eder',
    (tester) async {
      final backend = _GamificationBackend();
      addTearDown(backend.changes.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveBackendProvider.overrideWithValue(backend),
            accountProvider.overrideWith(
              (_) =>
                  Stream.value(const Account(email: 'mirac@ogr.atauni.edu.tr')),
            ),
            reportsProvider.overrideWith((_) => Stream.value(const [])),
            placesProvider.overrideWith((_) => Stream.value(const [])),
          ],
          child: const MaterialApp(home: Scaffold(body: GamificationCard())),
        ),
      );
      await tester.pumpAndSettle();

      final initialCalls = backend.statsCalls;
      expect(initialCalls, greaterThanOrEqualTo(1));
      expect(find.text('20 Puan'), findsOneWidget);
      expect(find.text('İhbar: 1 · Onay: 0 · Yorum: 0'), findsOneWidget);
      expect(backend.changes.hasListener, isTrue);

      // İlgisiz tablo değişikliği gereksiz yeniden çekme yapmaz.
      backend.changes.add(LiveTable.events);
      await tester.pumpAndSettle();
      expect(backend.statsCalls, initialCalls);

      // Yeni yorum gelince puan ve yorum sayısı anında yenilenir.
      backend.stats = {
        'points': 55,
        'hazardReportCount': 1,
        'totalReportCount': 1,
        'confirmVoteCount': 0,
        'reviewCount': 3,
      };
      backend.changes.add(LiveTable.reviews);
      await tester.pumpAndSettle();

      expect(backend.statsCalls, initialCalls + 1);
      expect(find.text('55 Puan'), findsOneWidget);
      expect(find.text('İhbar: 1 · Onay: 0 · Yorum: 3'), findsOneWidget);

      // İhbar onayı gelince puan ve onay sayısı anında yenilenir.
      backend.stats = {
        'points': 65,
        'hazardReportCount': 1,
        'totalReportCount': 1,
        'confirmVoteCount': 1,
        'reviewCount': 3,
      };
      backend.changes.add(LiveTable.reports);
      await tester.pumpAndSettle();

      expect(backend.statsCalls, initialCalls + 2);
      expect(find.text('65 Puan'), findsOneWidget);
      expect(find.text('İhbar: 1 · Onay: 1 · Yorum: 3'), findsOneWidget);

      // Kart kapandığında canlı akış aboneliği temizlenir.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(backend.changes.hasListener, isFalse);
    },
  );
}
