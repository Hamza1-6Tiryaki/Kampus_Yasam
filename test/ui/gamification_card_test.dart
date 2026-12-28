import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/ui/sheets/account_sheet.dart';
import 'package:kampus_yasam/ui/widgets/gamification_card.dart';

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
                userId: 'u1',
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
}
