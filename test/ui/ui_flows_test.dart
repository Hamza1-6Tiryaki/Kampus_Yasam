import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:kampus_yasam/ui/screens/home_screen.dart';
import 'package:kampus_yasam/ui/sheets/demo_panel_sheet.dart';
import 'package:kampus_yasam/ui/sheets/place_sheet.dart';
import 'package:kampus_yasam/ui/sheets/report_detail_sheet.dart';
import 'package:kampus_yasam/ui/sheets/report_sheet.dart';
import 'package:kampus_yasam/ui/theme/winter_theme.dart';
import 'package:latlong2/latlong.dart';

import '../support/fake_services.dart';
import '../support/sample_campus.dart';

const _testGraph = CampusGraph(
  nodes: [
    GraphNode(id: 'n1', name: 'Örnek Yurt', position: LatLng(39.9000, 41.2400)),
    GraphNode(
      id: 'n4',
      name: 'Örnek Kütüphane',
      position: LatLng(39.9030, 41.2460),
    ),
  ],
  edges: [
    GraphEdge(
      id: 'e1',
      from: 'n1',
      to: 'n4',
      meters: 320,
      exposure: 0.5,
      stairs: false,
      ramp: true,
    ),
  ],
);

const _sampleRoute = CampusRoute(
  nodeIds: ['n1', 'n4'],
  edgeIds: ['e1'],
  points: [LatLng(39.9000, 41.2400), LatLng(39.9030, 41.2460)],
  meters: 320,
  steps: [
    RouteStep(
      instruction: 'Ana yürüyüş yolundan kütüphaneye doğru ilerle.',
      position: LatLng(39.9000, 41.2400),
      meters: 200,
    ),
    RouteStep(
      instruction: 'Rampadan sağa dönüp girişe ulaş.',
      position: LatLng(39.9030, 41.2460),
      meters: 120,
    ),
  ],
);

class _FakeRoutePlanner implements RoutePlanner {
  _FakeRoutePlanner({
    this.duplicateToReturn,
    this.edgeIdToReturn = 'e1',
    this.onPlan,
  });

  final Report? duplicateToReturn;
  final String? edgeIdToReturn;
  final CampusRoute? Function(RouteOptions options)? onPlan;

  RouteOptions? lastOptions;

  @override
  CampusRoute? plan({
    required String fromNodeId,
    required String toNodeId,
    required RouteOptions options,
    required List<Report> reports,
    required DateTime now,
  }) {
    lastOptions = options;
    if (onPlan != null) return onPlan!(options);
    return _sampleRoute;
  }

  @override
  List<RouteBlocker> findBlockers({
    required String fromNodeId,
    required String toNodeId,
    required RouteOptions options,
    required List<Report> reports,
    required DateTime now,
  }) => const [
    RouteBlocker(
      edgeId: 'e1',
      kind: BlockerKind.stairs,
      points: [LatLng(39.9000, 41.2400), LatLng(39.9030, 41.2460)],
    ),
  ];

  @override
  String nearestNodeId(LatLng position) => 'n1';

  @override
  String? nearestEdgeId(LatLng position, {double maxMeters = 30}) =>
      edgeIdToReturn;

  @override
  Report? findDuplicate({
    required ReportType type,
    required LatLng position,
    required List<Report> reports,
    required DateTime now,
    double radiusMeters = 30,
  }) => duplicateToReturn;
}

class _CountingPhotoCapture implements PhotoCapture {
  _CountingPhotoCapture([
    this.result = const PhotoResult(PhotoCheck.accepted, path: 'tmp/ice.jpg'),
  ]);

  final PhotoResult result;
  int calls = 0;

  @override
  Future<PhotoResult> captureAndCheck() async {
    calls++;
    return result;
  }
}

Widget _wrapApp({
  required Widget home,
  List<Override> overrides = const [],
  double textScale = 1.0,
}) => ProviderScope(
  key: UniqueKey(),
  overrides: [
    ...sampleOverrides,
    tilesEnabledProvider.overrideWith((ref) => false),
    campusGraphProvider.overrideWith((ref) async => _testGraph),
    ...overrides,
  ],
  child: MaterialApp(
    theme: winterTheme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: home,
  ),
);

class _OfflineReports extends FakeReportRepository {
  _OfflineReports() : super(FakeBackend(), 'bu-telefon');

  @override
  Future<String> submit(ReportDraft draft) async =>
      throw const ReportQueuedException();
}

void main() {
  testWidgets('kopya ihbarda kamera açılmaz ve Hâlâ var mı? kartı gösterilir', (
    tester,
  ) async {
    final backend = FakeBackend();
    final otherPhone = FakeReportRepository(backend, 'telefon2');
    await otherPhone.submit(
      const ReportDraft(
        type: ReportType.ice,
        position: LatLng(39.9000, 41.2400),
        severity: 4,
      ),
    );
    final existing = (await otherPhone.watchActive().first).single;
    final photoCapture = _CountingPhotoCapture();
    final planner = _FakeRoutePlanner(duplicateToReturn: existing);

    await tester.pumpWidget(
      _wrapApp(
        overrides: [
          fakeBackendProvider.overrideWithValue(backend),
          routePlannerProvider.overrideWith((ref) async => planner),
          photoCaptureProvider.overrideWithValue(photoCapture),
        ],
        home: const Scaffold(
          body: ReportSheet(position: LatLng(39.9000, 41.2400)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Devam et'));
    await tester.tap(find.text('Devam et'));
    await tester.pumpAndSettle();

    expect(photoCapture.calls, 0);
    expect(find.text('Hâlâ var mı?'), findsOneWidget);
    expect(find.text('Hâlâ var'), findsOneWidget);
    expect(find.text('Temizlendi'), findsOneWidget);

    await tester.ensureVisible(find.text('Hâlâ var'));
    await tester.tap(find.text('Hâlâ var'));
    await tester.pumpAndSettle();

    final updated = (await otherPhone.watchActive().first).single;
    expect(updated.confirmCount, 2);
    expect(updated.verified, isTrue);
  });

  testWidgets('internetsiz ihbarın beklediği söylenir', (tester) async {
    String? message;
    await tester.pumpWidget(
      _wrapApp(
        overrides: [
          routePlannerProvider.overrideWith((ref) async => _FakeRoutePlanner()),
          photoCaptureProvider.overrideWithValue(_CountingPhotoCapture()),
          reportRepositoryProvider.overrideWithValue(_OfflineReports()),
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  message = await showModalBottomSheet<String>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) =>
                        const ReportSheet(position: LatLng(39.9, 41.24)),
                  ),
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Devam et'));
    await tester.tap(find.text('Devam et'));
    await tester.pumpAndSettle();
    expect(message, contains('İhbarın telefonda bekliyor'));
  });

  testWidgets(
    'çevrimdışı ihbarda yükleme atlanır ve cihaz içi fotoğraf filtresi kullanılır',
    (tester) async {
      final filter = _CountingPhotoCapture(
        const PhotoResult(PhotoCheck.accepted, path: 'local/ice.jpg'),
      );
      final uploader = _CountingPhotoCapture();
      String? message;

      await tester.pumpWidget(
        _wrapApp(
          overrides: [
            connectedProvider.overrideWith((_) => Stream.value(false)),
            routePlannerProvider.overrideWith(
              (ref) async => _FakeRoutePlanner(),
            ),
            photoFilterProvider.overrideWithValue(filter),
            photoCaptureProvider.overrideWithValue(uploader),
            reportRepositoryProvider.overrideWithValue(_OfflineReports()),
          ],
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async =>
                    message = await showModalBottomSheet<String>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) =>
                          const ReportSheet(position: LatLng(39.9, 41.24)),
                    ),
                child: const Text('aç'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Devam et'));
      await tester.tap(find.text('Devam et'));
      await tester.pumpAndSettle();

      expect(filter.calls, 1);
      expect(uploader.calls, 0);
      expect(message, contains('İhbarın telefonda bekliyor'));
    },
  );

  testWidgets('çevrimiçi ihbarda fotoğraf yükleme akışı korunur', (
    tester,
  ) async {
    final backend = FakeBackend();
    final filter = _CountingPhotoCapture();
    final uploader = _CountingPhotoCapture();

    await tester.pumpWidget(
      _wrapApp(
        overrides: [
          fakeBackendProvider.overrideWithValue(backend),
          connectedProvider.overrideWith((_) => Stream.value(true)),
          routePlannerProvider.overrideWith((ref) async => _FakeRoutePlanner()),
          photoFilterProvider.overrideWithValue(filter),
          photoCaptureProvider.overrideWithValue(uploader),
        ],
        home: const Scaffold(
          body: ReportSheet(position: LatLng(39.9030, 41.2420)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Devam et'));
    await tester.tap(find.text('Devam et'));
    await tester.pumpAndSettle();

    expect(uploader.calls, 1);
    expect(filter.calls, 0);
  });

  testWidgets(
    'fotoğraf reddedilince anlaşılır mesaj gösterilir ve gönderilmez',
    (tester) async {
      final backend = FakeBackend();
      final photoCapture = _CountingPhotoCapture(
        const PhotoResult(PhotoCheck.rejected),
      );
      final planner = _FakeRoutePlanner();

      await tester.pumpWidget(
        _wrapApp(
          overrides: [
            fakeBackendProvider.overrideWithValue(backend),
            routePlannerProvider.overrideWith((ref) async => planner),
            photoCaptureProvider.overrideWithValue(photoCapture),
          ],
          home: const Scaffold(
            body: ReportSheet(position: LatLng(39.9000, 41.2400)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Devam et'));
      await tester.tap(find.text('Devam et'));
      await tester.pumpAndSettle();

      expect(photoCapture.calls, 1);
      expect(
        tester.getCenter(find.text('1')).dy,
        tester.getCenter(find.text('5')).dy,
        reason: 'şiddet düğmeleri yan yana durur',
      );
      expect(find.textContaining('Fotoğraf doğrulanamadı'), findsOneWidget);
      expect(
        await FakeReportRepository(backend, 'bu-telefon').watchActive().first,
        isEmpty,
      );
    },
  );

  testWidgets(
    'yeni ihbarda fotoğraf onaylanınca nearestEdgeId ile gönderilir',
    (tester) async {
      final backend = FakeBackend();
      final photoCapture = _CountingPhotoCapture();
      final planner = _FakeRoutePlanner(edgeIdToReturn: 'e2');

      await tester.pumpWidget(
        _wrapApp(
          overrides: [
            fakeBackendProvider.overrideWithValue(backend),
            routePlannerProvider.overrideWith((ref) async => planner),
            photoCaptureProvider.overrideWithValue(photoCapture),
          ],
          home: const Scaffold(
            body: ReportSheet(position: LatLng(39.9030, 41.2420)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Devam et'));
      await tester.tap(find.text('Devam et'));
      await tester.pumpAndSettle();

      expect(photoCapture.calls, 1);
      final reports = await FakeReportRepository(
        backend,
        'bu-telefon',
      ).watchActive().first;
      expect(reports, hasLength(1));
      expect(reports.single.nearestEdgeId, 'e2');
      expect(reports.single.photoUrl, 'tmp/ice.jpg');
    },
  );

  testWidgets('mekân kartında durum bilgisi ve durum bildirimi yoktur', (
    tester,
  ) async {
    for (final place in samplePlaces) {
      await tester.pumpWidget(
        _wrapApp(
          home: Scaffold(body: PlaceSheet(place: place)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(place.name), findsOneWidget);
      for (final gone in ['Mekân durumu', 'Hızlı durum', 'Priz', 'Kuyruk']) {
        expect(find.textContaining(gone), findsNothing, reason: gone);
      }
      expect(find.text('Yorumu paylaş'), findsOneWidget);
    }
  });

  testWidgets(
    'uygun yol yoksa noSafeRoute mesajı görünür ve Sıcak ile Engelsiz bağımsızdır',
    (tester) async {
      final planner = _FakeRoutePlanner(
        onPlan: (options) => options.accessible ? null : _sampleRoute,
      );

      await tester.pumpWidget(
        _wrapApp(
          overrides: [
            routePlannerProvider.overrideWith((ref) async => planner),
            destinationProvider.overrideWith((ref) => samplePlaces[1]),
          ],
          home: const HomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mesafe: 320 m'), findsOneWidget);
      expect(find.textContaining('uygun güvenli yol bulunamadı'), findsNothing);

      await tester.tap(find.text('Sıcak'));
      await tester.pumpAndSettle();
      expect(planner.lastOptions, const RouteOptions(warm: true));

      await tester.tap(find.text('Engelsiz'));
      await tester.pumpAndSettle();
      expect(
        planner.lastOptions,
        const RouteOptions(warm: true, accessible: true),
      );
      expect(
        find.textContaining('uygun güvenli yol bulunamadı'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'görevli düğmesi öğrencide görünmez, görevlide görünür ve çözer',
    (tester) async {
      final backend = FakeBackend();
      final reporter = FakeReportRepository(backend, 'telefon2');
      await reporter.submit(
        const ReportDraft(
          type: ReportType.ice,
          position: LatLng(39.9000, 41.2400),
          severity: 4,
        ),
      );
      final report = (await reporter.watchActive().first).single;

      await tester.pumpWidget(
        _wrapApp(
          overrides: [
            fakeBackendProvider.overrideWithValue(backend),
            demoRoleProvider.overrideWith((ref) => UserRole.student),
          ],
          home: Scaffold(body: ReportDetailSheet(report: report)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tuzlandı / Çözüldü'), findsNothing);
      expect(find.text('Hâlâ var'), findsOneWidget);
      expect(find.text('Temizlendi'), findsOneWidget);

      await tester.pumpWidget(
        _wrapApp(
          overrides: [
            fakeBackendProvider.overrideWithValue(backend),
            demoRoleProvider.overrideWith((ref) => UserRole.staff),
          ],
          home: Scaffold(body: ReportDetailSheet(report: report)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tuzlandı / Çözüldü'), findsOneWidget);

      await tester.ensureVisible(find.text('Tuzlandı / Çözüldü'));
      await tester.tap(find.text('Tuzlandı / Çözüldü'));
      await tester.pumpAndSettle();

      expect(await reporter.watchActive().first, isEmpty);
    },
  );

  testWidgets('360x640 ekranda ve 1.5 metin ölçeğinde taşma olmaz', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final planner = _FakeRoutePlanner();
    final backend = FakeBackend();
    final reporter = FakeReportRepository(backend, 'telefon2');
    await reporter.submit(
      const ReportDraft(
        type: ReportType.icicle,
        position: LatLng(39.9000, 41.2400),
        severity: 5,
      ),
    );
    final report = (await reporter.watchActive().first).single;

    await tester.pumpWidget(
      _wrapApp(
        textScale: 1.5,
        overrides: [
          fakeBackendProvider.overrideWithValue(backend),
          routePlannerProvider.overrideWith((ref) async => planner),
          destinationProvider.overrideWith((ref) => samplePlaces[1]),
        ],
        home: const HomeScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final richPlace = Place(
      id: 'ornek-yemekhane',
      name: 'Merkez Öğrenci Yemekhanesi',
      category: PlaceCategory.dining,
      position: const LatLng(39.9000, 41.2440),
      nodeId: 'n3',
      avgRating: 4.3,
      dailyMenu: const ['Mercimek çorbası', 'Izgara tavuk', 'Pirinç pilavı'],
    );

    await tester.pumpWidget(
      _wrapApp(
        textScale: 1.5,
        overrides: [
          fakeBackendProvider.overrideWithValue(backend),
          placesProvider.overrideWith((ref) => Stream.value([richPlace])),
        ],
        home: Scaffold(body: PlaceSheet(place: richPlace)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _wrapApp(
        textScale: 1.5,
        overrides: [
          fakeBackendProvider.overrideWithValue(backend),
          routePlannerProvider.overrideWith((ref) async => planner),
        ],
        home: const Scaffold(
          body: ReportSheet(position: LatLng(39.9000, 41.2400)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _wrapApp(
        textScale: 1.5,
        overrides: [
          fakeBackendProvider.overrideWithValue(backend),
          demoRoleProvider.overrideWith((ref) => UserRole.staff),
        ],
        home: Scaffold(body: ReportDetailSheet(report: report)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _wrapApp(
        textScale: 1.5,
        overrides: [fakeBackendProvider.overrideWithValue(backend)],
        home: const Scaffold(body: DemoPanelSheet()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Demo'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
