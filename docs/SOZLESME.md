# Ekip sözleşmesi

Kesin tanımlar `lib/contracts/` içindedir; burada kimin neyi sağlayacağı yazar.

## Kişi 3: Firebase, ML Kit, TTS

`lib/contracts/services.dart` içindeki arayüzleri uygula: `ReportRepository`, `PlaceRepository`,
`PhotoCapture`, `VoiceGuide`, `LocationSource`, `SessionService`.
Beklenen davranışın örneği `lib/core/fakes/fake_services.dart`, testi `test/contracts_test.dart`.

- `confirmCount` farklı kullanıcı sayısıdır ve ihbarı açan kişiyle 1'den başlar. 2 olunca ihbar doğrulanır.
- 2 farklı kullanıcı "Temizlendi" derse ihbar kapanır.
- Zamanlar UTC'dir. Süreler: ring 10 dk, mekân durumu 45 dk, tehlike ve arıza 12 saat.
- Görevli yetkisi ve tek oy kuralı Firestore kurallarında da denetlenmelidir.
- `google-services.json` depoya eklenmez; ekip içinde ayrıca paylaşılır.

### Bağlantı durumu

Servisler `lib/core/providers.dart` içinde bağlıdır; cihaz tarafı `lib/core/device/device_services.dart`'tadır.
Kalan iş, iki telefon senkronu:

1. `FIREBASE_PROJECT_ID` ve `FIREBASE_API_KEY` derlemede `--dart-define` ile verilmeli.
2. `firestore.rules` giriş yapmış kullanıcı ister, ama `FirestoreRestSyncAdapter`'a kimlik verilmiyor; bu hâliyle
   her istek reddedilir. Anonim giriş yapılıp `idTokenProvider` bağlanmalı ve `SessionService.userId`
   Firebase `uid`'i olmalı (kurallar `createdBy == request.auth.uid` ister).
3. `syncFromRemote` onay sayısında büyük olanı alıyor; oyunu "Temizlendi"ye çeviren kullanıcının eski onayı
   sayılmaya devam eder. Sayılar yalnızca `votes` üzerinden hesaplanmalı.
4. `photoUrl` şu an telefondaki dosya yoludur; Cloudinary yüklemesi bağlanmadan diğer telefonda açılmaz.

## Kişi 4: veri

`assets/data/campus_graph_atauni.json` OpenStreetMap'ten alınmış gerçek haritadır; `test/campus_data_test.dart`
ve `test/real_campus_test.dart` her değişiklikte denetler. Merdiven, rampa ve `exposure` değerleri yerinde
doğrulanmalıdır.

| Alan | Anlamı |
|---|---|
| `nodes[].id`, `name`, `lat`, `lng` | Benzersiz kimlik, isteğe bağlı ad, konum |
| `edges[].id`, `from`, `to` | Benzersiz kimlik ve bağladığı iki düğüm (iki yönlü) |
| `edges[].meters` | Yürüme mesafesi |
| `edges[].exposure` | 0 kapalı geçit, 1 tamamen açık alan |
| `edges[].stairs`, `ramp` | Merdiven ya da rampa var mı |

Demo güzergâhında başlangıçla hedef arasında **en az iki ayrı yol** olmalı ve ikinci yol
merdivensiz olmalı; yoksa rota kayamaz.

Mekânlar için gerekenler: `id`, `nodeId`, `name`, `category`, `lat`, `lng`, `dailyMenu`,
`hourlyEstimate` (24 yüzde değeri).

## Codex ile Antigravity arası

`CampusMap` (Codex, `lib/map/campus_map.dart`):

```dart
const CampusMap({
  required MapStyle style,
  required Set<MapLayer> layers,
  required ValueChanged<Place> onPlaceTap,
  required ValueChanged<Report> onReportTap,
  required ValueChanged<LatLng> onLongPress,
});
```

Mekân, ihbar, konum ve rota verisini provider'lardan kendisi okur. `MapStyle` nesnesini Antigravity üretir.

Rota değişince eski yol `previousRouteProvider`'dadır; harita onu kesikli çizer.

Rota ekranları `routeResultProvider`'ı okur: `null` hedef yok, `noSafeRoute` uygun yol yok demektir.
İhbar akışı `findDuplicate` ve `nearestEdgeId` için `routePlannerProvider`'ı kullanır; testlerde sahte bir
`RoutePlanner` ile override edilebilir.
