import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/app.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/core/providers.dart';
import 'package:kampus_yasam/map/map_tiles.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:kampus_yasam/ui/widgets/ui_labels.dart';

import '../support/live_server.dart';
import '../support/sample_campus.dart';

Future<ProviderContainer> _start(
  WidgetTester tester, {
  UserRole role = UserRole.student,
  double textScale = 1,
  List<Override> overrides = const [],
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...sampleOverrides,
        tilesEnabledProvider.overrideWith((ref) => false),
        demoRoleProvider.overrideWith((ref) => role),
        ...overrides,
      ],
      child: const KampusYasamApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
}

CampusEvent _event({
  String title = 'Bahar Konseri',
  Duration from = const Duration(hours: 1),
  Duration to = const Duration(hours: 3),
  String placeId = 'ornek-kutuphane',
  String? imageUrl,
}) {
  final now = DateTime.now().toUtc();
  return CampusEvent(
    id: '',
    title: title,
    category: EventCategory.culture,
    placeId: placeId,
    locationNote: 'Giriş katı',
    organizer: 'Müzik Topluluğu',
    description: 'Giriş serbest.',
    imageUrl: imageUrl,
    startsAt: now.add(from),
    endsAt: now.add(to),
  );
}

class _FakeMedia implements MediaService {
  static const url = 'https://ornek.supabase.co/afis.jpg';
  bool isRemote = true;
  int uploads = 0;

  @override
  Future<MediaUploadResult> uploadPhoto(
    String localPath, {
    String folder = 'kampus_yasam',
  }) async {
    uploads++;
    return MediaUploadResult(
      urlOrLocalPath: isRemote ? url : localPath,
      isRemote: isRemote,
      byteSize: 1,
    );
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(rootBundle.clear);

  testWidgets('etkinlik haritada gösterilir, oradan yol tarifi alınır', (
    tester,
  ) async {
    final c = await _start(tester);
    await c.read(eventRepositoryProvider).publish(_event());
    await tester.tap(find.text('Etkinlikler'));
    await tester.pumpAndSettle();
    expect(find.text('Bahar Konseri'), findsOneWidget);
    expect(find.textContaining('Örnek Kütüphane'), findsOneWidget);

    await _tap(tester, find.text('Bahar Konseri'));
    await _tap(tester, find.text('Haritada göster'));
    expect(find.byTooltip('Etkinliği kapat'), findsOneWidget);
    expect(find.bySemanticsLabel('Etkinlik: Bahar Konseri'), findsOneWidget);
    final camera = MapCamera.of(tester.element(find.byType(MarkerLayer).first));
    expect(camera.center.latitude, closeTo(39.9030, 0.0001));
    expect(camera.center.longitude, closeTo(41.2460, 0.0001));

    await tester.tap(find.text('Yol tarifi'));
    await tester.pumpAndSettle();
    expect(find.text('Mesafe: 715 m'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    // Geri: önce rota, sonra etkinlik kapanır.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Etkinliği kapat'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Etkinliği kapat'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('geri tuşu başka sayfadan haritaya döner, hedefi silmez', (
    tester,
  ) async {
    final c = await _start(tester);
    await c.read(eventRepositoryProvider).publish(_event());
    await tester.tap(find.text('Etkinlikler'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Bahar Konseri'));
    await _tap(tester, find.text('Haritada göster'));
    await tester.tap(find.text('Etkinlikler'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Etkinliği kapat'), findsOneWidget);
  });

  testWidgets('biten etkinlik ve bilinmeyen yer', (tester) async {
    final c = await _start(tester);
    final events = c.read(eventRepositoryProvider);
    await events.publish(
      _event(
        title: 'Bitmiş',
        from: const Duration(hours: -3),
        to: const Duration(hours: -1),
      ),
    );
    await events.publish(
      _event(
        title: 'Süren',
        from: const Duration(hours: -1),
        placeId: 'silinmis-yer',
      ),
    );
    await tester.tap(find.text('Etkinlikler'));
    await tester.pumpAndSettle();
    expect(find.text('Bitmiş'), findsNothing);
    expect(find.textContaining('Şu an sürüyor'), findsOneWidget);
    expect(find.textContaining('Yeri haritada bulunamadı'), findsOneWidget);
    await _tap(tester, find.text('Süren'));
    await _tap(tester, find.text('Haritada göster'));
    expect(
      find.text('Süren'),
      findsOneWidget,
      reason: 'düğme kapalıdır, sayfa açık kalır',
    );
  });

  testWidgets('öğrenci etkinlik ekler ve kaldırır, görevlide sayfa yoktur', (
    tester,
  ) async {
    final c = await _start(tester);
    await tester.tap(find.text('Etkinlikler'));
    await tester.pumpAndSettle();
    expect(find.text('Yaklaşan etkinlik yok'), findsOneWidget);

    await tester.tap(find.text('Etkinlik ekle'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Yayınla'));
    expect(find.text('Etkinliğin adını yaz.'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Etkinliğin adı'),
      'Satranç Turnuvası',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Düzenleyen'),
      'Satranç Topluluğu',
    );
    await _tap(tester, find.text('Yer seç'));
    await tester.tap(find.text('Örnek Yemekhane'));
    await tester.pumpAndSettle();
    // Takvim Türkçe açılmalı.
    await _tap(tester, find.textContaining('Başlangıç: '));
    expect(find.text('İptal'), findsOneWidget);
    await tester.tap(find.text('İptal'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Yayınla'));
    expect(find.text('Satranç Turnuvası'), findsOneWidget);

    await _tap(tester, find.text('Satranç Turnuvası'));
    await _tap(tester, find.text('Etkinliği kaldır'));
    await tester.tap(find.text('Kaldır'));
    await tester.pumpAndSettle();
    expect(find.text('Yaklaşan etkinlik yok'), findsOneWidget);

    // Etkinlik sayfasındayken görevli olunca haritaya dönülür.
    c.read(demoRoleProvider.notifier).state = UserRole.staff;
    await tester.pumpAndSettle();
    expect(find.text('Etkinlikler'), findsNothing);
    expect(find.text('Başvurular'), findsOneWidget);
    expect(find.text('© OpenStreetMap katkıcıları'), findsOneWidget);
    await expectLater(
      c.read(eventRepositoryProvider).publish(_event()),
      throwsA(isA<NotAllowedException>()),
    );
    await tester.tap(find.text('Başvurular'));
    await tester.pumpAndSettle();
    expect(find.text('Gelen başvurular'), findsOneWidget);
  });

  testWidgets('öğrenci şikâyet gönderir, görevli yanıtlar, öğrenci görür', (
    tester,
  ) async {
    final c = await _start(tester);
    await tester.tap(find.text('Şikâyet/Talep'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yeni başvuru'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'kısa');
    await _tap(tester, find.text('Gönder'));
    expect(find.textContaining('en az 10 karakter'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField),
      'Derslikte kalorifer yanmıyor.',
    );
    await _tap(tester, find.text('Isınma'));
    await _tap(tester, find.text('Gönder'));
    expect(find.text('Derslikte kalorifer yanmıyor.'), findsOneWidget);
    expect(find.text('Alındı'), findsOneWidget);
    expect(find.text('Şikâyet · Isınma'), findsOneWidget);
    expect(find.text('Yanıtla'), findsNothing);

    c.read(demoRoleProvider.notifier).state = UserRole.staff;
    await tester.pumpAndSettle();
    expect(find.text('Yeni başvuru'), findsNothing);
    await _tap(tester, find.text('Yanıtla'));
    await _tap(tester, find.text('Yapılamadı'));
    await _tap(tester, find.text('Kaydet'));
    expect(find.text('Neden yapılamadığını yaz.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Petek değiştirildi.');
    await _tap(tester, find.text('Çözüldü'));
    await _tap(tester, find.text('Kaydet'));

    c.read(demoRoleProvider.notifier).state = UserRole.student;
    await tester.pumpAndSettle();
    expect(find.text('Çözüldü'), findsOneWidget);
    expect(find.textContaining('Petek değiştirildi.'), findsOneWidget);
  });

  testWidgets('320 px ekranda ve büyük yazıda taşma olmaz', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = await _start(tester, textScale: 1.5);
    await c.read(eventRepositoryProvider).publish(_event());
    await c
        .read(requestRepositoryProvider)
        .submit(
          const RequestDraft(
            kind: RequestKind.request,
            category: RequestCategory.transport,
            text: 'Akşam ring seferi eklensin lütfen.',
            placeId: 'ornek-durak',
          ),
        );
    c.read(demoRoleProvider.notifier).state = UserRole.staff;
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.forum_rounded));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Yanıtla'));
    await tester.tap(find.byTooltip('Kapat'));
    await tester.pumpAndSettle();
    c.read(demoRoleProvider.notifier).state = UserRole.student;
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.event_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Etkinlik ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kapat'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Bahar Konseri'));
    await _tap(tester, find.text('Haritada göster'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('görsel seçilir, küçük kartta ve tanıtım sayfasında görünür', (
    tester,
  ) async {
    final c = await _start(
      tester,
      overrides: [
        eventImagePickerProvider.overrideWithValue(() async => '/yok/afis.jpg'),
      ],
    );
    await tester.tap(find.text('Etkinlikler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Etkinlik ekle'));
    await tester.pumpAndSettle();
    await _tap(tester, find.textContaining('Tanıtım görseli ekle'));
    expect(find.text('Görseli kaldır'), findsOneWidget);
    await _tap(tester, find.text('Görseli kaldır'));
    expect(find.textContaining('Tanıtım görseli ekle'), findsOneWidget);
    await _tap(tester, find.byTooltip('Kapat'));

    // Yer tutucu, dosya hatası gerçek zamanda gelince yerleşir.
    await tester.runAsync(() async {
      await c
          .read(eventRepositoryProvider)
          .publish(_event(imageUrl: '/yok/afis.jpg'));
      await tester.pump();
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    // Özet kartta açıklama ve düğme yoktur.
    expect(find.text('Giriş serbest.'), findsNothing);
    expect(find.text('Haritada göster'), findsNothing);
    expect(tester.getSize(find.byType(Card)).height, lessThan(130));

    Future<void> open(Finder finder) async {
      await tester.tap(finder);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
    }

    await open(find.text('Bahar Konseri'));
    expect(find.text('Giriş serbest.'), findsOneWidget);
    await open(find.bySemanticsLabel(RegExp('Etkinlik görseli')));
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('canlı: görsel yüklenmeden yayınlanmaz, tekrar denemede yeniden '
      'yüklenmez', () async {
    final server = LiveServer();
    final phone = LivePhone(server, 'a');
    final media = _FakeMedia();
    final events = LiveEventRepository(phone, media: media);
    final event = _event(imageUrl: '/data/afis.jpg');
    media.isRemote = false;
    await expectLater(
      events.publish(event),
      throwsA(isA<NotAllowedException>()),
    );
    expect(server.events, isEmpty);
    media.isRemote = true;
    phone.online = false;
    await expectLater(events.publish(event), throwsA(anything));
    phone.online = true;
    await events.publish(event);
    expect(media.uploads, 2);
    expect((await events.watchEvents().first).single.imageUrl, _FakeMedia.url);
  });

  test(
    'canlı: öğrenci yalnız kendi başvurusunu görür, yanıt ona ulaşır',
    () async {
      final server = LiveServer();
      final a = LiveRequestRepository(LivePhone(server, 'a'));
      final b = LiveRequestRepository(LivePhone(server, 'b'));
      final staff = LiveRequestRepository(
        LivePhone(server, 's', isStaff: true),
      );
      await a.submit(
        const RequestDraft(
          kind: RequestKind.request,
          category: RequestCategory.other,
          text: 'Bisiklet parkı istiyoruz.',
        ),
      );
      expect(await b.watchRequests().first, isEmpty);
      final seen = (await staff.watchRequests().first).single;
      expect(seen.isMine, isFalse);
      await expectLater(
        a.answer(seen.id, status: RequestStatus.done, reply: ''),
        throwsA(isA<NotAllowedException>()),
      );
      await staff.answer(seen.id, status: RequestStatus.done, reply: 'Kuruldu');
      server.changes.add(LiveTable.requests);
      await pumpEventQueue();
      final mine = (await a.watchRequests().first).single;
      expect((mine.status, mine.reply), (RequestStatus.done, 'Kuruldu'));
    },
  );

  test('canlı: hiç yüklenemezse hata, bağlantı gelince liste', () async {
    final server = LiveServer();
    final friend = LivePhone(server, 'b');
    final phone = LivePhone(server, 'a')..online = false;
    await LiveEventRepository(friend).publish(_event());
    final events = LiveEventRepository(phone);
    await expectLater(events.watchEvents().first, throwsA(anything));
    phone.online = true;
    server.changes.add(LiveTable.events);
    await pumpEventQueue();
    expect((await events.watchEvents().first).single.title, 'Bahar Konseri');
    // Sonradan kopunca son liste kalır.
    phone.online = false;
    server.changes.add(LiveTable.events);
    await pumpEventQueue();
    expect(await events.watchEvents().first, hasLength(1));
  });

  test('etkinlik saati bugün ve yarını yazar', () {
    final now = DateTime(2026, 12, 31, 10);
    CampusEvent at(DateTime start, DateTime end) => CampusEvent(
      id: '',
      title: 'x',
      category: EventCategory.other,
      placeId: 'x',
      organizer: 'x',
      startsAt: start.toUtc(),
      endsAt: end.toUtc(),
    );
    expect(
      formatEventTime(
        at(DateTime(2026, 12, 31, 14), DateTime(2026, 12, 31, 16, 5)),
        now,
      ),
      'Bugün 14:00 - 16:05',
    );
    expect(
      formatEventTime(
        at(DateTime(2027, 1, 1, 9), DateTime(2027, 1, 3, 17)),
        now,
      ),
      'Yarın 09:00 - 3 Oca 17:00',
    );
  });
}
