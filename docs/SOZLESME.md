# Ekip sözleşmesi

Kesin tanımlar `lib/contracts/` içindedir; burada kimin neyi sağlayacağı yazar.

## Kişi 3: Supabase, ML Kit, TTS

`lib/contracts/services.dart` içindeki arayüzleri uygula: `ReportRepository`, `PlaceRepository`,
`PhotoCapture`, `VoiceGuide`, `LocationSource`, `SessionService`.
Beklenen davranışın örneği `test/support/fake_services.dart`, testi `test/contracts_test.dart`.

- `confirmCount` farklı kullanıcı sayısıdır ve ihbarı açan kişiyle 1'den başlar. 2 olunca ihbar doğrulanır.
- 2 farklı kullanıcı "Temizlendi" derse ihbar kapanır.
- Zamanlar UTC'dir. Süreler: ring 10 dk; tehlike ve arıza 4 saat, ikinci kişi onaylayınca 12 saat.
- Görevli yetkisi, tek oy ve süre kuralları sunucuda uygulanır (`supabase/migrations/`).
- Etkinlikleri öğrenciler ekler, ekleyen kaldırır (`0015_ogrenci_etkinlikleri.sql`); görevlide etkinlik sayfası yoktur. Şikâyet ve talebi yalnızca gönderen ve görevliler okur;
  uygulama görevliye gönderenin kimliğini göstermez (`0011_etkinlik_ve_basvuru.sql`).
- Kayıp kartta fotoğraf ve kart numarası alınmaz, listede yalnızca baş harfler görünür. Kartın
  bırakıldığı yer yalnızca adı eşleşene, bulana ve görevliye açılır (`0017_kayip_kart.sql`).
- Yönetim paneli (`0018_yonetim_paneli.sql`) yönetici e-postası ve şifresiyle açılır; hesap SQL
  Editor'de `create_admin` ile oluşturulur, şifre depoya yazılmaz. Görevli kaydı yönetici onayı olmadan yetki vermez.
- `supabase.env.json` depoya eklenmez; ekip içinde ayrıca paylaşılır.

### Supabase

Telefonlar arası senkron Supabase ile yapılır. Ayar verilmezse uygulama çalışır, ihbarlar yalnızca o telefonda kalır.

**Kurulum (bir kez)**

1. supabase.com'da bir proje aç.
2. *SQL Editor*'de `supabase/migrations/` içindeki dosyaları numara sırasıyla, her birini bir kez çalıştır.
3. *Authentication > Sign In / Providers* içinde **Anonymous sign-ins** seçeneğini aç.
4. `supabase.example.json` dosyasını `supabase.env.json` adıyla kopyala; *Project Settings > API Keys* içindeki
   proje adresini ve **publishable** anahtarı yaz. `secret` / `service_role` anahtarı uygulamaya asla konmaz.
5. İki telefona da aynı ayarla kur:
   `flutter build apk --release --split-per-abi --dart-define-from-file=supabase.env.json`
6. Görevli telefonunda Sunum Paneli'ndeki sunucu kimliğini `staff` tablosuna ekle. Eklenmezse
   "Tuzlandı / Çözüldü" düğmesi görünür ama sunucu işlemi reddeder.

**Hesaplar**

- Şifre ve onay e-postası yoktur; kullanıcı üniversite e-postasını profiline yazar (`set_profile_email`).
  Adresin gerçekten o kişiye ait olduğu doğrulanmaz, jüriye doğrulanıyor denmemeli.
- Misafir haritaya bakar ve rota alır. İhbar, oy, yorum ve başvuru `@ogr.atauni.edu.tr` ya da
  `@atauni.edu.tr` adresi ister; bunu sunucu da denetler. `staff` tablosundakiler muaftır.
- Oylar e-postaya bağlıdır (`0005_kisi_basina_tek_oy.sql`): çıkıp aynı adresle girmek, adresi sonradan
  değiştirmek ya da `ad+etiket@` yazmak ikinci oy vermez. Uydurma ikinci bir adres hâlâ mümkündür.
- Çıkış yapan telefon yeni kimlik alır; görevli telefonda çıkış yapılırsa `staff` kaydı yeniden eklenmelidir.
- Kimin hangi e-postayla kayıtlı olduğu panelde *Table Editor > kullanicilar* listesindedir. Kişisel veridir:
  ekran görüntüsü paylaşılmaz, sunumda açılmaz.

**Kod**

- `LiveBackend` (`lib/services/live_backend.dart`): ihbar ve mekân verisi, canlı değişiklikler. Giriş ve kayıt: `AuthService`
  (`lib/services/auth_service.dart`), ekranı `lib/ui/screens/auth_screen.dart`.
- `LiveReportRepository`, `LivePlaceRepository`: sözleşmenin sunucuya bağlı hâli.
- İstemci tablolara doğrudan yazamaz; her yazma SQL fonksiyonlarından geçer. Kural değişirse
  `supabase/tests/kurallar.test.mjs` de güncellenip çalıştırılmalı.
- Yorum fotoğrafı ve "Yemekhaneye gideceğim" sayacı henüz sunucuya bağlı değildir.

## Kişi 4: veri

`assets/data/campus_graph.json` OpenStreetMap'ten alınmış gerçek haritadır; `test/campus_data_test.dart`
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
