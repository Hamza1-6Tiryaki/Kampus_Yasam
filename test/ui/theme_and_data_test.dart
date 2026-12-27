import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/routing/dijkstra_route_planner.dart';
import 'package:kampus_yasam/ui/theme/app_theme.dart';
import 'package:kampus_yasam/ui/widgets/state_views.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test(
    'gerçek Atatürk Üniversitesi grafiği DijkstraRoutePlanner ile rota kaymasını doğrular',
    () {
      final raw =
          jsonDecode(
                File('assets/data/campus_graph_atauni.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      final graph = CampusGraph.fromJson(raw);
      expect(graph.nodes.length, greaterThanOrEqualTo(45));
      expect(graph.edges.length, greaterThanOrEqualTo(60));

      final planner = DijkstraRoutePlanner(graph);
      final now = DateTime.utc(2026, 12, 27, 12);

      // Demo 1 & 2: Fuat Sezgin -> Garaj (Sıcak + Engelsiz rota)
      final baseRoute = planner.plan(
        fromNodeId: 'n_fuat_sezgin',
        toNodeId: 'n_garaj_okuma',
        options: const RouteOptions(warm: true, accessible: true),
        reports: const [],
        now: now,
      );
      expect(baseRoute, isNotNull);
      expect(baseRoute!.edgeIds, isNotEmpty);

      // Tek kullanıcılı (doğrulanmamış) ihbar rotayı DEĞİŞTİRMEZ (AGENTS.md kuralı)
      final blockedEdgeId = baseRoute.edgeIds[baseRoute.edgeIds.length ~/ 2];
      final unverified = Report(
        id: 'r1',
        type: ReportType.ice,
        position: const LatLng(39.8990, 41.2460),
        severity: 5,
        nearestEdgeId: blockedEdgeId,
        createdBy: 'telefon2',
        createdAt: now,
        expiresAt: now.add(ReportType.ice.ttl),
        confirmCount: 1,
      );
      final routeAfterUnverified = planner.plan(
        fromNodeId: 'n_fuat_sezgin',
        toNodeId: 'n_garaj_okuma',
        options: const RouteOptions(warm: true, accessible: true),
        reports: [unverified],
        now: now,
      );
      expect(routeAfterUnverified!.edgeIds, baseRoute.edgeIds);

      // 2 farklı kullanıcı doğrulayınca rota canlı olarak alternatif güvenli yola kayar
      final verified = unverified.copyWith(confirmCount: 2);
      final rerouted = planner.plan(
        fromNodeId: 'n_fuat_sezgin',
        toNodeId: 'n_garaj_okuma',
        options: const RouteOptions(warm: true, accessible: true),
        reports: [verified],
        now: now,
      );
      expect(rerouted, isNotNull);
      expect(rerouted!.edgeIds, isNot(contains(blockedEdgeId)));
      expect(rerouted.edgeIds, isNot(equals(baseRoute.edgeIds)));
    },
  );

  test(
    'seed_places.json ve seed_reviews.json şemaya ve grafiğe tam uyumludur',
    () {
      final graph = CampusGraph.fromJson(
        jsonDecode(
              File('assets/data/campus_graph_atauni.json').readAsStringSync(),
            )
            as Map<String, dynamic>,
      );
      final nodeIds = {for (final n in graph.nodes) n.id};

      for (final wp in AppConfig.demoWaypoints) {
        expect(nodeIds, contains(wp.nodeId));
        expect(AppConfig.isInsideCampusGeofence(wp.position), isTrue);
      }

      final places =
          jsonDecode(File('assets/data/seed_places.json').readAsStringSync())
              as List<dynamic>;
      expect(places.length, greaterThanOrEqualTo(12));
      final placeIds = <String>{};
      for (final item in places) {
        final map = item as Map<String, dynamic>;
        placeIds.add(map['id'] as String);
        expect(nodeIds, contains(map['nodeId']));
        expect((map['hourlyEstimate'] as List<dynamic>).length, 24);
      }

      final reviews =
          jsonDecode(File('assets/data/seed_reviews.json').readAsStringSync())
              as List<dynamic>;
      expect(reviews.length, greaterThanOrEqualTo(16));
      for (final item in reviews) {
        final map = item as Map<String, dynamic>;
        expect(placeIds, contains(map['placeId']));
        expect(
          (map['text'] as String).length,
          lessThanOrEqualTo(ReviewDraft.maxLength),
        );
      }
    },
  );

  testWidgets(
    'Erzurum kış teması, MapStyle ve durum bileşenleri taşmasız çizilir',
    (tester) async {
      final style = AppTheme.buildWinterMapStyle(
        routeOptions: const RouteOptions(warm: true, accessible: true),
      );
      expect(style.routeWidth, greaterThanOrEqualTo(5));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.highContrastLightTheme,
          darkTheme: AppTheme.darkWinterTheme,
          home: const Scaffold(
            body: Column(
              children: [
                OfflineModeBanner(),
                DemoModeStatusPill(
                  isPresentationMode: true,
                  isStaffMode: true,
                  activeWaypointLabel: 'Fuat Sezgin',
                ),
                Expanded(
                  child: CampusErrorView(
                    rawError: 'FirebaseException: permission-denied',
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(OfflineModeBanner), findsOneWidget);
      expect(find.byType(DemoModeStatusPill), findsOneWidget);
      expect(find.textContaining('FirebaseException'), findsNothing);
    },
  );
}
