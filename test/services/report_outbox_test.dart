import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:latlong2/latlong.dart';

import '../support/live_server.dart';

class _Media implements MediaService {
  final uploaded = <String>[];

  @override
  Future<MediaUploadResult> uploadPhoto(String localPath) async {
    expect(File(localPath).existsSync(), isTrue);
    uploaded.add(localPath);
    return const MediaUploadResult(
      urlOrLocalPath: 'https://ornek.test/foto.jpg',
      isRemote: true,
    );
  }
}

/// İhbar gönderilirken bağlantı kopar ve başka hesaba geçilir.
class _SwitchingPhone extends LivePhone {
  _SwitchingPhone(LiveServer server) : super(server, 'a');

  String _user = 'a';

  @override
  String get userId => _user;

  @override
  Future<Object?> call(String function, Map<String, Object?> p) async {
    _user = 'b';
    throw const SocketException('ağ yok');
  }
}

void main() {
  late Directory dir;
  late LiveServer server;
  late LivePhone backend;
  late _Media media;
  late DateTime now;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('bekleyen');
    server = LiveServer();
    backend = LivePhone(server, 'a');
    media = _Media();
    now = DateTime.now().toUtc();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  LiveReportRepository open([LivePhone? phone]) {
    final outbox = ReportOutbox(() async => dir);
    final repository = LiveReportRepository(
      phone ?? backend,
      clock: () => now,
      outbox: outbox,
      media: media,
    );
    addTearDown(repository.dispose);
    addTearDown(outbox.dispose);
    return repository;
  }

  ReportDraft draft({ReportType type = ReportType.ice, double lat = 39.9}) {
    final photo = File('${dir.path}/kamera.jpg')..writeAsStringSync('foto');
    return ReportDraft(
      type: type,
      position: LatLng(lat, 41.24),
      severity: 4,
      nearestEdgeId: 'e1',
      photoPath: photo.path,
    );
  }

  Future<void> queue(LiveReportRepository repository, ReportDraft d) async {
    backend.online = false;
    await expectLater(
      repository.submit(d),
      throwsA(isA<ReportQueuedException>()),
    );
  }

  /// Bağlantı gelir; dosya işlemleri bitene kadar beklenir.
  Future<String> reconnect(LiveReportRepository repository) {
    final result = repository.watchOutboxResults().first.timeout(
      const Duration(seconds: 5),
    );
    backend.online = true;
    server.changes.add(LiveTable.reports);
    return result;
  }

  Future<int> waiting(String user) async =>
      (await ReportOutbox(() async => dir).itemsOf(user)).length;

  test(
    'internetsiz ihbar bekler, bağlantı gelince fotoğrafıyla gider',
    () async {
      final repository = open();
      await queue(repository, draft());
      expect(server.reports, isEmpty);
      // Kameranın geçici dosyası silinse de kopyası durur.
      File('${dir.path}/kamera.jpg').deleteSync();

      expect(await reconnect(repository), 'Bekleyen ihbarın gönderildi.');
      final report = server.reports.values.single;
      expect(report['photo_url'], 'https://ornek.test/foto.jpg');
      expect(report['nearest_edge_id'], 'e1');
      expect(report['confirm_count'], 1);
      expect(await waiting('a'), 0);
      expect(dir.listSync().where((f) => f.path.endsWith('.jpg')), isEmpty);
    },
  );

  test('gönderirken hesap değişirse ihbar ilk sahibinde kalır', () async {
    final phone = _SwitchingPhone(server);
    await expectLater(
      open(phone).submit(draft()),
      throwsA(isA<ReportQueuedException>()),
    );
    expect((await waiting('a'), await waiting('b')), (1, 0));
  });

  test('uygulama kapanıp açılsa da bekleyen ihbar kaybolmaz', () async {
    final closed = open();
    await queue(closed, draft());
    await closed.dispose();
    expect(await waiting('a'), 1);
    expect(await reconnect(open()), 'Bekleyen ihbarın gönderildi.');
    expect(server.reports, hasLength(1));
  });

  test('birden çok ihbar sırayla gönderilir', () async {
    final repository = open();
    await queue(repository, draft());
    now = now.add(const Duration(seconds: 1));
    await queue(repository, draft(lat: 39.91));
    final results = repository
        .watchOutboxResults()
        .take(2)
        .toList()
        .timeout(const Duration(seconds: 5));
    await reconnect(repository);
    expect(await results, hasLength(2));
    expect(server.reports, hasLength(2));
  });

  test('cevabı kaybolan ihbar ikinci kez açılmaz', () async {
    final repository = open();
    await pumpEventQueue();
    backend.loseReplies = true;
    await expectLater(
      repository.submit(draft()),
      throwsA(isA<ReportQueuedException>()),
    );
    expect(await reconnect(repository), 'Bekleyen ihbarın gönderildi.');
    expect(server.reports, hasLength(1));
  });

  test('aynı yerde başkasının ihbarı varsa onay olarak eklenir', () async {
    final repository = open();
    await queue(repository, draft());
    await LiveReportRepository(LivePhone(server, 'b')).submit(draft());
    expect(await reconnect(repository), contains('onay olarak eklendi'));
    expect(server.reports.values.single['confirm_count'], 2);
  });

  test('eskiyen ihbar gönderilmez', () async {
    for (final (type, age) in const [
      (ReportType.ice, Duration(hours: 2, minutes: 1)),
      (ReportType.ringSighting, Duration(minutes: 11)),
    ]) {
      final repository = open();
      await queue(repository, draft(type: type));
      now = now.add(age);
      expect(await reconnect(repository), contains('eskidiği için'));
      expect(server.reports, isEmpty);
      expect(await waiting('a'), 0);
    }
  });

  test('ihbar başka hesapla gönderilmez, sahibini bekler', () async {
    await queue(open(), draft());
    final other = open(LivePhone(server, 'b'));
    server.changes.add(LiveTable.reports);
    await other.watchActive().first;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(server.reports, isEmpty);
    expect(await waiting('a'), 1);
  });

  test('bekleyen sayısı izlenir, bozuk dosya uygulamayı durdurmaz', () async {
    File('${dir.path}/bekleyen_ihbarlar.json').writeAsStringSync('{bozuk');
    final outbox = ReportOutbox(() async => dir);
    addTearDown(outbox.dispose);
    final counts = <int>[];
    final sub = outbox.watchCount(() => 'a').listen(counts.add);
    addTearDown(sub.cancel);
    await outbox.itemsOf('a');
    await pumpEventQueue();
    await outbox.add(QueuedReport(draft: draft(), userId: 'a', queuedAt: now));
    await pumpEventQueue();
    expect(counts, [0, 1]);
  });

  test('küçültülmüş fotoğrafın .kucuk.jpg uzantısı kuyrukta korunur', () async {
    final outbox = ReportOutbox(() async => dir);
    addTearDown(outbox.dispose);
    final src = File('${dir.path}/kamera.kucuk.jpg')..writeAsStringSync('f');
    await outbox.add(
      QueuedReport(
        draft: ReportDraft(
          type: ReportType.ice,
          position: LatLng(39.9, 41.24),
          severity: 4,
          nearestEdgeId: 'e1',
          photoPath: src.path,
        ),
        userId: 'a',
        queuedAt: now,
      ),
    );
    final saved = (await outbox.itemsOf('a')).single.draft.photoPath!;
    expect(saved, endsWith('.kucuk.jpg'));
    expect(File(saved).existsSync(), isTrue);
  });

  test('yorum sayısı çevrimdışı puana ve rozete yansır', () {
    final stats = UserGamificationStats.fromReports(
      'a',
      const [],
      reviewCount: 3,
    );
    expect((stats.points, stats.reviewCount), (45, 3));
    expect(
      stats.badges.firstWhere((b) => b.title == 'Kampüs Rehberi').unlocked,
      isTrue,
    );
    expect(UserGamificationStats.fromReports('a', const []).points, 0);
  });
}
