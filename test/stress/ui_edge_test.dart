import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:latlong2/latlong.dart';

import '../support/fake_services.dart';
import '../support/sample_campus.dart';

const _onE1 = LatLng(39.9015, 41.2410);
const _library = 'Örnek Kütüphane';

/// Okuma, durdurulana kadar sürer.
class _SlowVoice implements VoiceGuide {
  final spoken = <String>[];
  Completer<void>? _current;

  bool get speaking => _current != null;

  @override
  Future<void> speak(String text) {
    stop();
    spoken.add(text);
    return (_current = Completer<void>()).future;
  }

  @override
  Future<void> stop() async {
    _current?.complete();
    _current = null;
  }
}

class _BrokenReports extends FakeReportRepository {
  _BrokenReports(super.db, super.userId);

  @override
  Future<String> submit(ReportDraft draft) => Future.error(Exception('ağ yok'));

  @override
  Future<void> vote(String reportId, {required bool stillThere}) =>
      Future.error(Exception('ağ yok'));
}

class _SlowCamera implements PhotoCapture {
  int calls = 0;
  final done = Completer<PhotoResult>();

  @override
  Future<PhotoResult> captureAndCheck() {
    calls++;
    return done.future;
  }
}

Future<ProviderContainer> _start(
  WidgetTester tester, {
  List<Override> overrides = const [],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        ...overrides,
      ],
      child: const KampusYasamApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
}

Place _place(String name) => samplePlaces.firstWhere((p) => p.name == name);

FakeReportRepository _phone(
  ProviderContainer c,
  String user, [
  UserRole role = UserRole.student,
]) => FakeReportRepository(c.read(fakeBackendProvider), user, role: role);

Future<String> _verified(
  ProviderContainer c,
  String edge, {
  ReportType type = ReportType.ice,
}) async {
  final id = await _phone(c, 'a').submit(
    ReportDraft(type: type, position: _onE1, severity: 5, nearestEdgeId: edge),
  );
  await _phone(c, 'b').vote(id, stillThere: true);
  return id;
}

void main() {
  setUp(rootBundle.clear);

  testWidgets('hedef zaten bulunulan yerse varış gösterilir', (tester) async {
    final c = await _start(tester);
    c.read(destinationProvider.notifier).state = _place('Örnek Yurt');
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 0 m'), findsOneWidget);
    expect(find.textContaining('vardınız'), findsOneWidget);
  });

  testWidgets('Engelsizde bütün yollar kapanınca açıkça söylenir', (
    tester,
  ) async {
    final voice = _SlowVoice();
    final c = await _start(
      tester,
      overrides: [
        voiceGuideProvider.overrideWithValue(voice),
        // Tek yol: buzlanabilen bir rampa.
        campusGraphProvider.overrideWith(
          (ref) async => const CampusGraph(
            nodes: [
              GraphNode(id: 'n1', position: LatLng(39.9000, 41.2400)),
              GraphNode(id: 'n4', position: LatLng(39.9030, 41.2460)),
            ],
            edges: [
              GraphEdge(
                id: 'e1',
                from: 'n1',
                to: 'n4',
                meters: 300,
                exposure: 0,
                stairs: false,
                ramp: true,
              ),
            ],
          ),
        ),
      ],
    );
    c.read(routeOptionsProvider.notifier).state = const RouteOptions(
      accessible: true,
    );
    c.read(destinationProvider.notifier).state = _place(_library);
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 300 m'), findsOneWidget);

    final id = await _verified(c, 'e1');
    await tester.pumpAndSettle();
    expect(find.textContaining('uygun güvenli yol bulunamadı'), findsOneWidget);
    expect(
      find.text(
        'Yolu kapatan: buzlu yol. Haritada kırmızıyla gösterildi. '
        'Tehlike giderilince yol yeniden açılır.',
      ),
      findsOneWidget,
    );
    expect(voice.spoken.last, contains('Uygun başka yol bulunamadı'));

    await _phone(c, 'g', UserRole.staff).resolve(id);
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 300 m'), findsOneWidget);
    expect(find.textContaining('Dikkat'), findsNothing);
  });

  testWidgets(
    'süresi dolan buzlanma rotadan ve haritadan kendiliğinden düşer',
    (tester) async {
      // Gerçek saatten başlar, tester.pump ile ilerler.
      final realStart = DateTime.now().toUtc();
      final testStart = tester.binding.clock.now();
      final c = await _start(
        tester,
        overrides: [
          fakeBackendProvider.overrideWithValue(
            FakeBackend(
              clock: () => realStart.add(
                tester.binding.clock.now().difference(testStart),
              ),
            ),
          ),
        ],
      );
      c.read(routeOptionsProvider.notifier).state = const RouteOptions(
        warm: true,
      );
      c.read(destinationProvider.notifier).state = _place(_library);
      await _verified(c, 'e1');
      await tester.pumpAndSettle();
      expect(find.text('Mesafe: 725 m'), findsOneWidget);
      await tester.pump(const Duration(hours: 12, seconds: 1));
      await tester.pumpAndSettle();
      expect(c.read(reportsProvider).value, isEmpty);
      expect(find.text('Mesafe: 715 m'), findsOneWidget);
    },
  );

  testWidgets(
    'sesli anlatım rota kayınca, hedef değişince, kapanınca kesilir',
    (tester) async {
      final voice = _SlowVoice();
      final c = await _start(
        tester,
        overrides: [voiceGuideProvider.overrideWithValue(voice)],
      );
      c.read(routeOptionsProvider.notifier).state = const RouteOptions(
        warm: true,
      );
      c.read(destinationProvider.notifier).state = _place(_library);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sesli okut'));
      await tester.tap(find.text('Sesli okut'));
      await tester.pumpAndSettle();
      expect(find.text('Durdur'), findsOneWidget);

      await _verified(c, 'e1');
      await tester.pumpAndSettle();
      expect(voice.spoken, hasLength(2));
      expect(voice.spoken.last, startsWith('Dikkat!'));
      expect(voice.speaking, isTrue);
      expect(find.text('Durdur'), findsOneWidget);

      c.read(destinationProvider.notifier).state = _place('Örnek Yemekhane');
      await tester.pumpAndSettle();
      expect(voice.speaking, isFalse);
      expect(find.text('Sesli okut'), findsOneWidget);
      expect(find.textContaining('Dikkat'), findsNothing);

      await tester.ensureVisible(find.text('Sesli okut'));
      await tester.tap(find.text('Sesli okut'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Kapat'));
      await tester.tap(find.byTooltip('Kapat'));
      await tester.pumpAndSettle();
      expect(voice.speaking, isFalse);
      expect(find.text('Sesli okut'), findsNothing);
    },
  );

  testWidgets('çift dokunuş tek ihbar açar; çekim iptal edilebilir', (
    tester,
  ) async {
    final camera = _SlowCamera();
    final c = await _start(
      tester,
      overrides: [photoCaptureProvider.overrideWithValue(camera)],
    );
    await tester.tap(find.text('İhbar et'));
    await tester.pumpAndSettle();
    final at = tester.getCenter(find.text('Devam et'));
    await tester.tapAt(at);
    await tester.tapAt(at);
    await tester.pump();
    await tester.pump();
    await tester.tapAt(at);
    await tester.pump();
    expect(camera.calls, 1);
    camera.done.complete(const PhotoResult(PhotoCheck.cancelled));
    await tester.pumpAndSettle();
    expect(find.textContaining('iptal edildi'), findsOneWidget);
    expect(c.read(reportsProvider).value, isEmpty);
  });

  testWidgets('ağ hatasında ihbar ve oy anlaşılır mesaj verir', (tester) async {
    final backend = FakeBackend();
    final c = await _start(
      tester,
      overrides: [
        fakeBackendProvider.overrideWithValue(backend),
        reportRepositoryProvider.overrideWithValue(
          _BrokenReports(backend, 'bu-telefon'),
        ),
      ],
    );
    await tester.tap(find.text('İhbar et'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Devam et'));
    await tester.pumpAndSettle();
    expect(find.textContaining('gönderilemiyor'), findsOneWidget);
    expect(find.text('Devam et').hitTestable(), findsOneWidget);

    await _phone(c, 'a').submit(
      const ReportDraft(
        type: ReportType.ice,
        position: LatLng(39.9000, 41.2400),
        severity: 2,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Devam et'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hâlâ var'));
    await tester.pumpAndSettle();
    expect(find.textContaining('kaydedilemedi'), findsOneWidget);
  });

  testWidgets('kart açıkken başkasının çözdüğü ihbar kapanır', (tester) async {
    final c = await _start(tester);
    final id = await _verified(c, 'e1', type: ReportType.icicle);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byIcon(Icons.warning_rounded)));
    await tester.pumpAndSettle();
    expect(find.text('Sarkıt'), findsOneWidget);
    await _phone(c, 'g', UserRole.staff).resolve(id);
    await tester.pumpAndSettle();
    expect(find.text('Bu ihbar kapandı.'), findsOneWidget);
  });

  testWidgets('seçenek değişince neden, fark ve eski yol gösterilir', (
    tester,
  ) async {
    final voice = FakeVoiceGuide();
    final c = await _start(
      tester,
      overrides: [
        voiceGuideProvider.overrideWithValue(voice),
        campusGraphProvider.overrideWith(
          (ref) async => CampusGraph(
            nodes: const [
              GraphNode(id: 'n1', position: LatLng(39.9000, 41.2400)),
              GraphNode(id: 'n4', position: LatLng(39.9030, 41.2460)),
            ],
            edges: [
              for (final (id, meters, exposure, stairs) in const [
                ('merdiven', 100.0, 1.0, true),
                ('acik', 150.0, 1.0, false),
                ('kapali', 160.0, 0.0, false),
              ])
                GraphEdge(
                  id: id,
                  from: 'n1',
                  to: 'n4',
                  meters: meters,
                  exposure: exposure,
                  stairs: stairs,
                  ramp: false,
                ),
            ],
          ),
        ),
      ],
    );
    c.read(destinationProvider.notifier).state = _place(_library);
    await tester.pumpAndSettle();
    expect(c.read(previousRouteProvider), isNull);

    await tester.tap(find.text('Engelsiz'));
    await tester.pumpAndSettle();
    expect(find.text('Engelsiz yol seçildi, 50 m daha uzun.'), findsOneWidget);
    expect(c.read(previousRouteProvider)!.edgeIds, ['merdiven']);

    await tester.tap(find.text('Sıcak'));
    await tester.pumpAndSettle();
    expect(
      find.text('Rüzgâra daha kapalı yol seçildi, 10 m daha uzun.'),
      findsOneWidget,
    );
    expect(c.read(previousRouteProvider)!.edgeIds, ['acik']);

    await tester.tap(find.text('Sıcak'));
    await tester.pumpAndSettle();
    expect(find.text('Rota güncellendi, 10 m daha kısa.'), findsOneWidget);
    expect(voice.spoken, isEmpty, reason: 'kendi seçimi sesli uyarı değildir');

    c.read(destinationProvider.notifier).state = null;
    await tester.pumpAndSettle();
    expect(c.read(previousRouteProvider), isNull);
  });

  testWidgets('merdiven engelse pini çıkar, seçenek kapanınca silinir', (
    tester,
  ) async {
    GraphEdge edge(String id, String to, {bool stairs = false}) => GraphEdge(
      id: id,
      from: 'n1',
      to: to,
      meters: 100,
      exposure: 0,
      stairs: stairs,
      ramp: false,
    );
    final c = await _start(
      tester,
      overrides: [
        campusGraphProvider.overrideWith(
          (ref) async => CampusGraph(
            nodes: const [
              GraphNode(id: 'n1', position: LatLng(39.9000, 41.2400)),
              GraphNode(id: 'n3', position: LatLng(39.9000, 41.2440)),
              GraphNode(id: 'n4', position: LatLng(39.9030, 41.2460)),
            ],
            edges: [edge('merdiven', 'n4', stairs: true)],
          ),
        ),
      ],
    );
    final pin = find.bySemanticsLabel('Merdiven, engelsiz geçiş yok');
    c.read(destinationProvider.notifier).state = _place(_library);
    await tester.pumpAndSettle();
    expect(pin, findsNothing);
    await tester.tap(find.text('Engelsiz'));
    await tester.pumpAndSettle();
    expect(pin, findsOneWidget);
    expect(find.textContaining('Yolu kapatan: merdiven.'), findsOneWidget);
    expect(find.textContaining('yeniden açılır'), findsNothing);

    await tester.tap(find.text('Engelsiz'));
    await tester.pumpAndSettle();
    expect(pin, findsNothing);
    expect(find.text('Mesafe: 100 m'), findsOneWidget);

    // Hiç yola bağlı olmayan yer farklı anlatılır.
    c.read(destinationProvider.notifier).state = _place('Örnek Yemekhane');
    await tester.pumpAndSettle();
    expect(
      find.text('Buraya giden kayıtlı bir kampüs yolu yok.'),
      findsOneWidget,
    );
  });

  testWidgets('Rota katmanı kapalıyken haritadaki çizgiden söz edilmez', (
    tester,
  ) async {
    final c = await _start(tester);
    c.read(routeOptionsProvider.notifier).state = const RouteOptions(
      warm: true,
    );
    c.read(destinationProvider.notifier).state = _place(_library);
    await tester.pumpAndSettle();
    await _verified(c, 'e1');
    await tester.pumpAndSettle();
    expect(find.textContaining('kesikli çizgi'), findsOneWidget);
    await tester.tap(find.text('Rota'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rota değiştirildi'), findsOneWidget);
    expect(find.textContaining('kesikli çizgi'), findsNothing);
  });

  testWidgets(
    'seçenek değişince buzlanma suçlanmaz, konum kesilince ses durur',
    (tester) async {
      final voice = _SlowVoice();
      final gps = StreamController<LatLng>();
      addTearDown(gps.close);
      final c = await _start(
        tester,
        overrides: [
          voiceGuideProvider.overrideWithValue(voice),
          positionProvider.overrideWith((ref) => gps.stream),
        ],
      );
      gps.add(const LatLng(39.9, 41.24));
      c.read(destinationProvider.notifier).state = _place(_library);
      await _verified(c, 'e1');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sıcak'));
      await tester.pumpAndSettle();
      expect(
        find.text('Tehlikeden uzak yol seçildi, 10 m daha uzun.'),
        findsOneWidget,
      );
      expect(find.textContaining('Dikkat'), findsNothing);

      await tester.ensureVisible(find.text('Sesli okut'));
      await tester.tap(find.text('Sesli okut'));
      await tester.pumpAndSettle();
      expect(voice.speaking, isTrue);
      gps.addError(Exception('GPS kesildi'));
      await tester.pumpAndSettle();
      expect(voice.speaking, isFalse);
      expect(find.textContaining('Konumuna ulaşılamıyor'), findsOneWidget);
    },
  );

  testWidgets('geri tuşu önce aramayı, sonra rotayı kapatır', (tester) async {
    final c = await _start(tester);
    c.read(destinationProvider.notifier).state = _place(_library);
    await tester.enterText(find.byType(TextField), 'yurt');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Örnek Yurt'), findsNothing);
    expect(c.read(destinationProvider), isNotNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(c.read(destinationProvider), isNull);
    expect(find.text('İhbar et'), findsOneWidget);
  });

  testWidgets('bozuk harita verisinde uygulama çökmez', (tester) async {
    final c = await _start(
      tester,
      overrides: [
        campusGraphProvider.overrideWith(
          (ref) async => throw const FormatException('bozuk'),
        ),
      ],
    );
    expect(find.text('Harita yüklenemedi.'), findsOneWidget);
    c.read(destinationProvider.notifier).state = _place(_library);
    await tester.pumpAndSettle();
    expect(find.textContaining('hesaplanamıyor'), findsOneWidget);
  });

  testWidgets('yorum boş gönderilmez, 140 karakterde kesilir', (tester) async {
    final c = await _start(tester);
    await tester.enterText(find.byType(TextField), 'yok böyle yer');
    await tester.pumpAndSettle();
    expect(find.text('Eşleşen mekân ya da hat bulunamadı.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'kütüphane');
    await tester.pumpAndSettle();
    await tester.tap(find.text(_library));
    await tester.pumpAndSettle();
    final send = find.text('Yorumu paylaş');
    await tester.ensureVisible(send);
    await tester.tap(send, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(c.read(reviewsProvider('ornek-kutuphane')).value, isEmpty);
    await tester.enterText(find.byType(TextField).last, 'ş' * 200);
    await tester.pumpAndSettle();
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    final review = c.read(reviewsProvider('ornek-kutuphane')).value!.single;
    expect(review.text.length, 140);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(320, 568), 2.0),
    (Size(360, 640), 2.0),
    (Size(640, 320), 1.0),
    (Size(640, 320), 1.5),
    (Size(800, 1280), 1.0),
  ]) {
    testWidgets('${size.width}x${size.height}, metin x$scale taşmaz', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final c = await _start(tester);
      expect(tester.takeException(), isNull, reason: 'ana ekran');
      c.read(destinationProvider.notifier).state = _place(_library);
      await _verified(c, 'e1');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'uyarılı rota');
      expect(find.text('İhbar et').hitTestable(), findsOneWidget);
      await tester.tap(find.text('İhbar et'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'ihbar');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Sunum paneli'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'sunum paneli');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'örnek');
      tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.45);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'klavyeli arama');
      await tester.tap(find.text('Örnek Yurt').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'mekân kartı');
    });
  }

  for (final seed in const [1, 2, 3, 4]) {
    testWidgets('rastgele kullanım çökme üretmez ($seed)', (tester) async {
      final r = Random(seed);
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = await _start(tester);
      for (var i = 0; i < 250; i++) {
        final at = Offset(r.nextDouble() * 400, r.nextDouble() * 800);
        final reports = c.read(reportsProvider).valueOrNull ?? const <Report>[];
        final action = r.nextInt(12);
        switch (action) {
          case < 6:
            await tester.tapAt(at);
          case 6:
            await tester.longPressAt(at);
          case 7:
            await tester.dragFrom(at, Offset(0, r.nextInt(400) - 200));
          case 8:
            await _verified(c, 'e${1 + r.nextInt(5)}');
          case 9 when reports.isNotEmpty:
            final id = reports[r.nextInt(reports.length)].id;
            await _phone(
              c,
              'u${r.nextInt(4)}',
            ).vote(id, stillThere: r.nextBool());
          case 10 when reports.isNotEmpty:
            await _phone(c, 'g', UserRole.staff).resolve(reports.first.id);
          default:
            c.read(destinationProvider.notifier).state =
                samplePlaces[r.nextInt(samplePlaces.length)];
        }
        await tester.pump(const Duration(milliseconds: 350));
        expect(
          tester.takeException(),
          isNull,
          reason: 'adım $i, eylem $action',
        );
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
