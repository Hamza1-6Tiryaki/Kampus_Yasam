# Kampüs Yaşam — ATADEV27 Hackathon Sunum Dosyası (Pitch Deck, Jüri Kalkanı & Yedek Demo Senaryosu)

> **Proje:** Kampüs Yaşam (Atatürk Üniversitesi Canlı Kampüs Haritası — Flutter / Android)  
> **Etkinlik:** ATADEV27 Hackathon — Erzurum  
> **Sunum Süresi:** 4 Dakika Canlı Sahne Akışı + Soru-Cevap (Jüriye 2. Test Cihazı Teslimi)  
> **Teknik Tutarlılık:** Bu dokümandaki tüm sayılar, eşikler, puanlar ve mimari detaylar depodaki gerçek kod tabanıyla (`campus_graph.json`, `seed_places.json`, `seed_reviews.json`, `lib/contracts/`, `lib/routing/`, `lib/services/`, `supabase/migrations`, `AGENTS.md`, `docs/SOZLESME.md`) birebir uyumludur.

---

## 1. 4 Dakikalık Sahne Akışı — "-20 °C'de Bir Atatürk Üniversitesi Öğrencisinin Günü"

**Sahne Kurulumu:**
- **Telefon 1 (Ekran Yansıtmalı / Ana Sahne Cihazı):** Öğrenci hesabı (`student`), **Sunum Modu** açık (başlangıç konumu: *Fuat Sezgin Kütüphanesi*), **Türkçe TTS sesi %100 açık** (mikrofona yakın tutulur).
- **Telefon 2 (Saha / Görevli Cihazı):** Başlangıçta 2. öğrenci hesabı (troll testi & gerçek ihbar için), Demo 3'te yetkili **Kampüs Görevlisi (`staff`)** rolüne geçirilir. Sunum sonunda temizlenip jüri masasına bırakılır.
- **Şeffaflık Notu (`AGENTS.md`):** Haritadaki başlangıç nabız/yorum kayıtlarının demo için hazırlanmış **örnek başlangıç verileri** olduğu ve canlı senkronizasyonun iki gerçek cihaz arasında anlık gerçekleştiği sahnede açıkça belirtilir.

| Zaman | Bölüm | Sahne Aksiyonu & Konuşmacı İpucu (Cue Card) |
|---|---|---|
| **0:00 – 0:45** *(45 sn)* | **Slayt 1–2**<br>Somut Kanıtla Problem Açılışı | **Açılış Kancası:** *"Erzurum'da sabah -20 °C. 70 bini aşkın Atatürk Üniversitesi öğrencisi her gün aynı dört soruyla uyanıyor: Ring ne zaman geçecek, kütüphanede prizli yer var mı, yemekhane sırası kapıya taştı mı, bastığım merdivende buz ya da tepemde sarkıt var mı?"*<br>**Somut Kanıtlar (Ekranda büyük rakamlar):**<br>• Resmi `tr.atauni.mobil`: Google Play **2,6★ / 336 yorum** (telefonlarda **2,5★**; açılmama, 6 saat geciken giriş kodu, yemek/yoklama hataları).<br>• **Şikayetvar Marka Karnesi:** **19 / 100** (564 şikayet); **VarAtlas Yönetim Puanı:** **1,5 / 5**.<br>• `atauni.edu.tr/ulasim/` resmi sayfasında *"Kampüs içi ring servisinin saatleri ve durak yerleri:"* satırı **boş bırakılmış**.<br>• **Prof. Dr. Fuat Sezgin Merkez Kütüphanesi:** 7.350 m² alanda **~600 kişilik kapasite** — 70 bin+ öğrenciye karşı sınav haftası masa, priz ve gürültü krizi (Garaj Okuma Salonu gürültü/yer arama dertleri dahil).<br>• **Kış Tehlikeleri:** `-15 / -30 °C` altında çatı buz sarkıtları, tuzlanmayan merdiven/rampalar ve arızalı DOA makineleri.<br>**Geçiş Cümlesi:** *"Biz resmi bir API'yi beklemeden, öğrencilerin birbirini saniyeler içinde koruduğu **Kampüs Yaşam**'ı inşa ettik."* |
| **0:45 – 1:45** *(60 sn)* | **Slayt 3 + Canlı Demo 1**<br>Sosyal Mekân Nabzı & Sıcak + Engelsiz + Sesli Rota | **Telefon 1 Yansıtılır:** Gerçek OpenStreetMap verisiyle kurulmuş **54 düğüm, 79 yaya kenarlı** Atatürk Üniversitesi haritası ekranda.<br>1. **Mekân Nabzı:** *Prof. Dr. Fuat Sezgin Merkez Kütüphanesi* kartına dokunulur → **`%95 Dolu` / `Priz Yok` / `Gürültülü`** (örnek başlangıç verisi) ve öğrenci yorumu görülür: *"2. kat tamamen dolu, prizli tek masa kalmamış... Garaj'a geçiyorum."*<br>2. **Alternatif Seçim:** Yakındaki *Garaj Okuma Salonu* kartı açılır → **`%30 Dolu` / `Priz Var` / `Sessiz`**. (Aynı akışın 18 dk kuyruklu Merkezi Yemekhane yerine 6 dk kuyruklu Mühendislik Yemek Salonu'nu da gösterdiği tek cümleyle vurgulanır.)<br>3. **Sıcak + Engelsiz + Sesli Rota:** İki bağımsız seçenek olan **"Sıcak"** ve **"Engelsiz"** aynı anda açılır → *Dijkstra* motoru 424 m'lik açık/merdivenli meydan yolunu (`exposure: 0.80, stairs: true`) eleyip **Mediko Kapalı Rampa Geçidi** (`exposure: 0.05, stairs: false, ramp: true`, ~557 m) üzerinden rota çizer.<br>4. **Sesli Yönlendirme (`flutter_tts`, `tr-TR`):** Telefon 1 salonda net biçimde konuşur: *"Garaj Okuma Salonu hedefine sıcak ve engelsiz rota hazırlandı. Toplam mesafe 557 metre..."*<br>**Vurgu:** *"Uygun ve güvenli yol yoksa uygulama asla güvensiz rota önermez; bunu kullanıcıya açıkça söyler."* |
| **1:45 – 2:45** *(60 sn)* | **Canlı Demo 2**<br>"Vay Be!" Anı: Çift Telefon Canlı Senkron + Anti-Troll | **Telefon 2 Sahneye Alınır (2. Öğrenci):**<br>1. **Troll Testi (5 sn):** Canlı kamera açılır (galeri bilerek kapalıdır) ve sahnedeki kahve bardağı / klavye çekilir → **Cihaz İçi ML Kit (~50 ms)** anında reddeder: *"Geçersiz görüntü algılandı — sunucuya veri gönderilmedi."* (**0 bayt** bulut trafiği, **0 TL** maliyet).<br>2. **Gerçek İhbar & 2 Kullanıcı Kalkanı:** Mediko Kapalı Koridoru üzerinde buzlanma/sarkıt görüntüsü çekilir → ML Kit onaylar (`ice` / `icicle` / `stairs` / `sidewalk`), ihbar pini iki telefonda da haritaya düşer.<br>• **Kritik Ürün Kuralı (`AGENTS.md`):** Konuşmacı Telefon 1'i gösterir: *"Dikkat edin, tek kullanıcı ihbar açtı ama **rota değişmedi**! Çünkü kuralımız net: Rota yalnızca **2 farklı kullanıcının** doğruladığı ihbarla değişir; demoda bile bu eşiği düşürmüyoruz — troller tek başına kampüsü kilitleyemez."*<br>3. **Canlı Rota Kayması ("Vay Be!" Anı):** Telefon 1'den ihbara **"+1 Hâlâ Var"** teyidi verilir (`confirmCount: 1 → 2`, `verified = true`). Aynı saniye:<br>• `DijkstraRoutePlanner` buzlanan rampalı kenarı kapatır ve rotayı **Mühendislik–İİBF Kapalı Alt Geçit** güvenli/engelsiz koridoruna (~615 m) canlı olarak kaydırır.<br>• Telefon 1 Türkçe sesli uyarıyı okur: *"Dikkat! Önünüzdeki yolda buzlanma bildirildi. Güvenli alternatif rotaya yönlendiriliyorsunuz."*<br>4. **30 m Coğrafi Tekilleştirme (10 sn):** Telefon 2'de aynı noktada yeniden ihbar açılır → `DedupService` (30 m Haversine) devreye girer; kamera yerine tek-tık **"Hâlâ var mı? [+1 / Temizlendi]"** kartı açılır. *"%99 daha az sunucu yükü ve sıfır pin kirliliği."* |
| **2:45 – 3:30** *(45 sn)* | **Canlı Demo 3**<br>Kapalı Döngü Kurumsal Çözüm (Görevli Modu) | **Telefon 2 → Kampüs Görevlisi (`staff`) Modu:**<br>1. Görevli yetkisinin sıradan öğrenci hesabına kapalı olduğu (`supabase/migrations` + `NotAllowedException`) tek cümleyle belirtilir.<br>2. Görevli, buzlanma ihbarına dokunur ve **"Tuzlandı / Çözüldü"** butonuna basar.<br>3. **Telefon 1'de Anlık Sonuç:**<br>• Tehlike pini haritadan kapanır.<br>• Rota tekrar en kısa sıcak/engelsiz koridora (Mediko Geçidi) döner ve TTS bildirir: *"Önünüzdeki tehlike kampüs görevlisi tarafından çözüldü. Rota güncellendi."*<br>• İhbarı açan öğrenciye **`+30 Kampüs Puanı`** bonusu eklenir ve rozet ilerlemesi (**Buz Avcısı / Kampüs Rehberi / Kış Kahramanı**) güncellenir.<br>**Kapanış Cümlesi:** *"Sadece şikayet biriktiren bir duvar değil; öğrenciden saha ekibine, oradan tekrar öğrenciye dönen **kapalı döngü bir kampüs işletim sistemi**."* |
| **3:30 – 4:00** *(30 sn)* | **Slayt 4–8**<br>Mimari, Ölçek, ATADEV27 AI Şeffaflığı & Cihaz Teslimi | **Hızlı 4 Vurgu (Slayt 5–8):**<br>1. **0 TL Bulut AI, 0 Kurum API Bağımlılığı:** ML Kit + Türkçe TTS tamamen cihaz içinde; Cloudinary unsigned + Supabase ücretsiz katman. 2. fazda tek adaptörle OBS / Ring GPS / HGS'ye bağlanır.<br>2. **Hafif & Çevrimdışı Sigortalı:** `--split-per-abi` ile **~28–38 MB** APK. OSM karoları pakete gömülmez; internet kopsa bile harita zemini `campus_graph.json`'dan çizilir, rota + ML + TTS %100 çevrimdışı çalışır.<br>3. **ATADEV27 Şeffaf AI Beyanı:** Üründe 2 offline AI bileşeni (On-Device ML Kit Image Labeling + Android Türkçe TTS) ve geliştirme sürecinde kullanılan AI kodlama asistanları açıkça beyan edilir.<br>4. **Jüriye Cihaz Teslimi:** *"Soru-cevap boyunca incelemeniz için temizlenmiş 2. test cihazını masanıza bırakıyoruz. Dinlediğiniz için teşekkürler!"* |

---

## 2. 8 Slaytlık Net Tasarım & İçerik Planı (Canva / PowerPoint'e Hazır)

> **Tasarım Kuralı:** Koyu gece / Erzurum kış laciverti (`#0F172A`) + sıcak kehribar (`#F59E0B`) + güvenli zümrüt (`#10B981`) paleti; her slaytta en fazla 3–4 kısa madde, büyük rakamlar ve tek odak görseli.

### Slayt 1 — Kapak: -20 °C'de Kampüsün Canlı Nabzı
- **Başlık:** **Kampüs Yaşam** — Atatürk Üniversitesi Canlı Kış & Kampüs Haritası
- **Vurucu Maddeler:**
  - **70.000+ öğrenci** için kitle kaynaklı, cihaz içi yapay zekâ korumalı canlı navigasyon
  - **Sıcak + Engelsiz + Sesli** rota, mekân nabzı ve kapalı döngü görevli çözümü
  - **0 TL bulut AI maliyeti** · **0 kurum API bağımlılığı** · **%100 çevrimdışı zemin sigortası**
- **Görsel Önerisi:** Sol tarafta Erzurum kışında Atatürk Üniversitesi kampüsü üzerinde parlayan sıcak/engelsiz rota çizgisi, sağda Telefon 1 ana harita ekran görüntüsü.
- **Süre:** 0:00 – 0:10

### Slayt 2 — Somut Kanıtlarla Problem: Kampüste Kör Yürüyüş
- **Başlık:** 70 Bin Öğrenci Neden Hâlâ WhatsApp Gruplarına Muhtaç?
- **Vurucu Maddeler:**
  - **Resmi `tr.atauni.mobil`:** Google Play **2,6★ (336 yorum)** / telefonlarda **2,5★** — açılmama, 6 saat geciken giriş kodu, yemek/yoklama hataları
  - **Kurumsal Memnuniyetsizlik:** Şikayetvar **19 / 100** (564 şikayet) · VarAtlas Yönetim **1,5 / 5**
  - **Bilgi Boşluğu:** `atauni.edu.tr/ulasim/` sayfasında *"ring saatleri ve durak yerleri:"* satırı **boş**
  - **Fiziksel & Kış Krizi:** Fuat Sezgin Kütüphanesi **7.350 m² / ~600 kapasite** (masa, priz, gürültü) + **-15 / -30 °C** buz sarkıtı, tuzlanmayan merdiven/rampa ve bozuk DOA makineleri
- **Görsel Önerisi:** 4'lü kanıt kartı kolajı — Google Play 2,6★ rozeti, Şikayetvar 19/100 skoru, `atauni.edu.tr/ulasim/` boş satır kesiti ve Fuat Sezgin Kütüphanesi 600 vs 70.000+ öğrenci karşılaştırma çubuğu.
- **Süre:** 0:10 – 0:45

### Slayt 3 — Çözüm: 4 Katmanlı Canlı Kampüs Haritası
- **Başlık:** Tek Haritada 4 Canlı Katman (54 Gerçek OSM Düğümü · 79 Yaya Kenarı)
- **Vurucu Maddeler:**
  - **Mekân Nabzı:** Kütüphane doluluk, priz, sessizlik; yemekhane menü & kuyruk süresi (`45 dk` TTL)
  - **Sıcak + Engelsiz + Sesli Rota:** Birlikte açılabilen 2 bağımsız seçenek + Türkçe `flutter_tts`; güvenli yol yoksa güvensiz rota önerilmez
  - **Canlı Tehlike & Ring Radarı:** Buzlanma/sarkıt/arıza (`12 sa` TTL) ve topluluk ring teyidi (`10 dk` TTL)
  - **Kapalı Döngü Görevli Çözümü:** Öğrenci bildirir → Topluluk teyit eder → Görevli çözer → `+30 Kampüs Puanı`
- **Görsel Önerisi:** Telefon 1 üzerinde 4 harita katmanı ikonu (`Rota`, `Ring`, `Mekânlar`, `Tehlikeler`) + Fuat Sezgin (`%95 Dolu`) → Garaj (`%30 Dolu / Priz Var`) geçiş oku.
- **Süre:** 0:45 – 1:45 *(Canlı Demo 1 eşliğinde)*

### Slayt 4 — Canlı Demo 2 & 3 Akışı: Güvenlik Kalkanı ve Kapalı Döngü
- **Başlık:** Trolleri 50 ms'de Durduran, 2. Onayla Rotayı Kaydıran Mimari
- **Vurucu Maddeler:**
  - **Katman 1 — Cihaz İçi ML Kit (~50 ms):** Galeri kapalı; selfie/kahve/klavye telefonda reddedilir (**0 bayt** ağ trafiği)
  - **Katman 2 — 2 Kullanıcı Kalkanı:** Tek ihbar rotayı değiştirmez; **2 farklı kullanıcı** onayıyla (`confirmCount ≥ 2`) rota canlı kayar
  - **Katman 3 — 30 m Haversine Tekilleştirme:** Yakında aktif pin varsa kamera yerine tek-tık *"+1 / Temizlendi"* açılır
  - **Katman 4 — Görevli Çözümü (`staff`):** `supabase/migrations` korumalı *"Tuzlandı / Çözüldü"* → pin kapanır, öğrenci `+30 puan` kazanır
- **Görsel Önerisi:** 4 adımlı yatay güvenlik boru hattı diyagramı (`Canlı Kamera → ML Kit ~50 ms → 30 m Dedup & 2 Onay → Görevli Çözümü +30 Puan`).
- **Süre:** 1:45 – 3:30 *(Canlı Demo 2 ve Demo 3 sırasında arka plan referansı)*

### Slayt 5 — Mühendislik Mimarisi & Dijkstra Kış Rota Motoru
- **Başlık:** Erzurum Kışına Özel Çevrimdışı Rota ve Veri Mimarisi
- **Vurucu Maddeler:**
  - **Sıcak Mod Maliyeti:** `mesafe × (1 + açık_alan_maruziyeti) + maks_tehlike_şiddeti × 250`
  - **Engelsiz Mod Kuralı:** Merdivenli yollar **ve** üzerinde doğrulanmış tehlike bulunan rampalar tamamen kapatılır (`noSafeRoute` güvencesi)
  - **Çevrimdışı Sigorta:** OSM karoları gömülmez (`com.kampusyasam.kampus_yasam`, görünür OSM atfı); ağ kesilse de `campus_graph.json` zemini, Dijkstra, ML Kit ve TTS %100 çalışır
  - **Güvenlik:** `@ogr.atauni.edu.tr` / `@atauni.edu.tr` kapsamı, `votes/{uid}` ile kullanıcı başına tek oy, Kampüs Geofence (`39.888–39.914 N`, `41.228–41.268 E`)
- **Görsel Önerisi:** Fuat Sezgin → Garaj arasındaki 3 yolun renkli şeması: Kırmızı (424 m açık/merdivenli), Kehribar (557 m Mediko kapalı rampa), Yeşil (615 m Mühendislik–İİBF alternatif engelsiz alt geçit).
- **Süre:** 3:30 – 3:38

### Slayt 6 — Maliyet, Ölçeklenebilirlik ve 2. Faz Kurumsal Entegrasyon
- **Başlık:** 0 TL Bulut AI Maliyeti, ~28–38 MB APK, 70 Bin Öğrenciye Hazır
- **Vurucu Maddeler:**
  - **Maliyet:** Cihaz içi ML Kit = **0 TL** · `720px / %65` sıkıştırmalı Cloudinary unsigned = **0 TL** · 30 m tekilleştirme = **%99 daha az yazma/depolama**
  - **Hafif Dağıtım:** `--split-per-abi` ile **~28–38 MB** Android APK (eski öğrenci telefonlarında akıcı)
  - **Sıfır Bağımlılık + Tak-Çıkar 2. Faz:** Bugün %100 bağımsız; yarın üniversite onay verirse tek servis adaptörüyle (`PlaceRepository` / `ReportRepository`) **OBS, Ring GPS ve HGS** verisi bağlanır
- **Görsel Önerisi:** 3'lü büyük metrik kutusu (`0 TL AI`, `~28–38 MB APK`, `%99 Daha Az Yük`) + altında *"Bugün: Kitle Kaynağı → 2. Faz: Tek Adaptörle OBS/Ring GPS"* köprüsü.
- **Süre:** 3:38 – 3:46

### Slayt 7 — ATADEV27 Şeffaf Yapay Zekâ Beyanı
- **Başlık:** Yapay Zekâyı Nerede Kullandık? (%100 Şeffaf Beyan)
- **Vurucu Maddeler:**
  - **Ürün İçi AI #1 (Offline):** Google ML Kit On-Device Image Labeling (`0.55` eşik, ~50 ms) — alakasız/troll görselleri sunucuya çıkmadan telefonda eler
  - **Ürün İçi AI #2 (Offline):** Android Türkçe TTS (`flutter_tts`, `tr-TR`) — soğukta eller cebindeyken ve görme engelli kullanıcılar için sesli navigasyon & tehlike uyarısı
  - **Bilinçli Karar:** Bulut LLM/Vision API **kullanılmadı** — sıfır gecikme, sıfır fatura, sıfır kişisel veri çıkışı
  - **Geliştirme Süreci Beyanı:** Kod geliştirme, test ve mimari dokümantasyonda AI kodlama asistanlarından (Claude Code, Codex, Antigravity) yararlanıldı; tüm kurallar, rota algoritması ve testler ekip tarafından doğrulandı
- **Görsel Önerisi:** İki sütunlu şeffaflık tablosu: Sol sütun *"Uygulama İçi (100% On-Device / Offline)"*, sağ sütun *"Geliştirme Süreci (AI Kodlama Asistanları)"*.
- **Süre:** 3:46 – 3:53

### Slayt 8 — Kapanış & Jüri Deneyimi
- **Başlık:** Kampüsü Birlikte Daha Sıcak, Daha Güvenli ve Engelsiz Kılalım
- **Vurucu Maddeler:**
  - **Canlı Çalışan Ürün:** 54 OSM düğümü · 79 yaya kenarı · 13 kampüs mekânı · çift cihaz canlı senkron
  - **Oyunlaştırma:** `+20` ihbar · `+5` teyit · `+10` nabız · `+15` yorum · **`+30` görevli çözümü bonusu** & 3 rozet (*Buz Avcısı, Kampüs Rehberi, Kış Kahramanı*)
  - **Şimdi Deneyin:** Temizlenmiş 2. test cihazı şu an jüri masasında!
- **Görsel Önerisi:** Depo QR kodu (`github.com/Hamza1-6Tiryaki/Kampus_Yasam`) + 3 rozet ikonu + ekip isimleri.
- **Süre:** 3:53 – 4:00

---

## 3. Jüri Soru-Cevap Kalkanı (En Sert 6 Soruya 15 Saniyelik Hazır Yanıtlar)

### Soru 1: *"70 bin öğrenci aynı anda fotoğraf çekip ihbar gönderirse sistem çökmez mi, maliyet patlamaz mı?"*
> **15 Saniyelik Yanıt:**  
> "Patlamaz; çünkü **üç katmanlı kalkanımız** var. İlk olarak **30 m Haversine tekilleştirme** aynı noktadaki 500 öğrenciye kamera bile açtırmadan tek-tık *'+1 Hâlâ Var'* sayacı gösterir — bu fotoğraf ve yazma yükünü **%99** azaltır. İkinci olarak **ML Kit cihaz içinde** çalıştığı için geçersiz görsellerde sunucuya **0 bayt** gider, bulut AI faturası **0 TL**'dir. Geçen tek fotoğraf da `720 px / %65` kaliteyle sıkıştırılıp Cloudinary'ye gider; sadece ~80 KB."

### Soru 2: *"Üniversite size OBS, Ring GPS veya HGS API'si vermezse uygulama çöp mü olur?"*
> **15 Saniyelik Yanıt:**  
> "Tam tersine, uygulamayı **0 kurum API bağımlılığıyla** tasarladık. Bugün harita OpenStreetMap'ten, yemek/kütüphane nabzı ve `10 dk` TTL'li ring görülme teyitleri tamamen öğrenci topluluğundan beslenir — resmi `atauni.edu.tr/ulasim/` sayfasının bile boş bıraktığı bilgiyi öğrenciler canlı doldurur. 2. fazda üniversite resmi API açtığında ise sözleşme tabanlı tek adaptörle (`PlaceRepository` / `ReportRepository`) dakikalar içinde doğrudan bağlanırız."

### Soru 3: *"İlk gün kimse kullanmazsa harita bomboş kalmaz mı? (Cold-Start problemi)"*
> **15 Saniyelik Yanıt:**  
> "İlk günden değer üreten **3 çevrimdışı çekirdek özellik** haritayı asla boş bırakmaz: (1) **54 düğüm / 79 kenarlı** gerçek OSM grafiği üzerinde *Sıcak + Engelsiz + Sesli* rota daha tek kullanıcı varken bile çalışır. (2) Her mekânda **24 saatlik tahmini yoğunluk eğrisi** (`hourlyEstimate`) ve günlük yemekhane menüsü hazırdır; gerçek zamanlı veri yoksa örnek/tahmini olduğu açıkça belirtilir. (3) İlk hafta kampüs içi **Buz Avcısı / Kampüs Rehberi / Kış Kahramanı** rozetleri ve kütüphane/yemekhane QR posterleriyle ilk 200 öğrencide kritik kütleye ulaşılır."

### Soru 4: *"Troller sahte 'kütüphane boş' ya da sahte 'buz sarkıtı' girip rotaları kilitlerse ne olur?"*
> **15 Saniyelik Yanıt:**  
> "**5 katmanlı anti-troll kalkanımız** var: (1) **Galeri kapalı**, yalnızca canlı kamera açılır. (2) **Cihaz içi ML Kit (~50 ms)** kahve, klavye, selfie gibi alakasız görselleri anında reddeder. (3) **Kampüs Geofence** yerleşke dışından ihbarı engeller. (4) **2 farklı kullanıcı kalkanı** — tek kişi ihbar açsa bile rota **asla değişmez** (`confirmCount ≥ 2` zorunlu; `votes/{uid}` ile tek oy kuralı `supabase/migrations`'da kilitli). (5) **Otomatik TTL** (`10 dk` ring, `45 dk` nabız, `12 sa` tehlike) ve 2 *"Temizlendi"* oyu veya görevli çözümü eski/yanlış kayıtları kendiliğinden temizler."

### Soru 5: *"Resmi ATAÜNİ Mobil uygulaması zaten var; sizin farkınız ne?"*
> **15 Saniyelik Yanıt:**  
> "Resmi `tr.atauni.mobil` idari bir OBS/yoklama portalı ve Google Play'de **2,6★ (telefonlarda 2,5★)** puanda; ring saatleri resmi sitede bile boş. Biz OBS'ye rakip değil, eksik olan **canlı fiziksel kampüs katmanıyız**: -20 °C'de rüzgârsız ve rampalı rota, kütüphanede priz/sessizlik nabzı, yemekhane kuyruk dakikası ve öğrenciden görevliye kapalı döngü tehlike çözümü. Yani biri idari dosya dolabı, **Kampüs Yaşam** ise kampüsün canlı navigasyonu."

### Soru 6: *"Yapay zekâyı projenin tam olarak neresinde kullandınız?"*
> **15 Saniyelik Yanıt:**  
> "ATADEV27 kuralına uygun olarak tamamen şeffafız. Ürün içinde **iki offline yapay zekâ bileşeni** var: (1) **Google ML Kit On-Device Image Labeling** — ihbar fotoğrafını ~50 ms'de cihaz içinde sınıflandırıp troll görselleri sunucuya çıkmadan eler. (2) **Türkçe TTS (`flutter_tts`)** — görme engelli veya -20 °C'de elleri cebinde yürüyen öğrenciye adım adım ve tehlike anında sesli uyarı verir. Bulut LLM'e gereksiz para/gecikme harcamadık; geliştirme aşamasında da kodlama ve test hızı için AI asistanlarından (Claude Code, Codex, Antigravity) yararlandık."

---

## 4. 60 Saniyelik Yedek Demo Video Çekim Senaryosu

> **Amaç:** Sahne interneti kesilirse, projeksiyon yansıtması arızalanırsa veya jüri çevrimdışı kanıt isterse tek tıkla oynatılacak, **tam 60 saniyelik, yüksek enerjili ve sesli** yedek demo videosu.

### Çekim Öncesi Kontrol Listesi
- İki fiziksel Android telefon yan yana masa standında (veya split-screen ekran kaydı + köşede fiziksel kamera görüntüsü); parlaklık %100, **Rahatsız Etme (DND)** açık, bildirimler kapalı.
- Telefon 1'de **Sunum Modu** başlangıç noktası *Fuat Sezgin Kütüphanesi*; **Medya Sesi %100**.
- TTS sesi boğulmaması için dış ses (voice-over) konuşurken TTS cümlelerinin tamamlanmasına **2–3 saniye nefes payı** bırakılır; mümkünse Telefon 1 ses çıkışı temiz kaydedilir ve dış ses `-6 dB` altında mikslenir.
- Telefon 2'de troll testi için masada bir kahve bardağı/klavye, gerçek ihbar için dışarıda buzlu zemin/merdiven (veya yüksek kaliteli gerçek buzlanma fotoğrafının fiziksel çıktısı değil, mümkünse **gerçek kampüs zemini**) hazır bulunur.

### Saniye Saniye Çekim Planı

| Zaman | Ekran / Kamera Planı | Ekranda Ne Oluyor? | Ses / Dış Ses & TTS Kayıt İpucu |
|---|---|---|---|
| **0:00 – 0:08** *(8 sn)* | **Tam Ekran Slayt + Harita Geçişi** | Google Play `2,6★`, Şikayetvar `19/100`, boş ring sayfası hızlı kolajı → **Kampüs Yaşam** canlı haritasına (54 OSM düğümü) akıcı geçiş. | **Dış Ses:** *"-20 °C Erzurum kışında 70 bin Atatürk Üniversitesi öğrencisinin canlı kampüs rehberi: Kampüs Yaşam."* |
| **0:08 – 0:20** *(12 sn)* | **Telefon 1 Tam Ekran** | Fuat Sezgin kartı açılır (`%95 Dolu / Priz Yok / Gürültülü`, örnek veri etiketi görünür) → Garaj Okuma Salonu (`%30 Dolu / Priz Var / Sessiz`) seçilir → **"Sıcak"** + **"Engelsiz"** birlikte açılır → Mediko Kapalı Rampa rotası (~557 m) çizilir. | **Dış Ses (0:08–0:14):** *"Fuat Sezgin doluysa Garaj'a sıcak ve engelsiz rota açıyoruz."*<br>**[0:15–0:20 Dış Ses Susar — Net TTS]:** *"Garaj Okuma Salonu hedefine sıcak ve engelsiz rota hazırlandı. Toplam mesafe 557 metre..."* |
| **0:20 – 0:28** *(8 sn)* | **Telefon 2 (Yakın Plan)** | Canlı kamera açılır (galeri yok), masadaki kahve bardağı çekilir → **~50 ms** içinde kırmızı uyarı görünür: *"Geçersiz görüntü algılandı — sunucuya veri gönderilmedi."* | **Dış Ses:** *"Troll testi: kahve bardağı çekiyoruz. Cihaz içi ML Kit 50 milisaniyede reddediyor — sunucuya sıfır bayt, sıfır maliyet."* |
| **0:28 – 0:42** *(14 sn)* | **Split-Screen: Telefon 2 (Sol) + Telefon 1 (Sağ)** | 1) Telefon 2 gerçek buzlanma görüntüsünü çeker → ML Kit onaylar, pin iki ekrana düşer.<br>2) Kısa vurgu: Telefon 1'de **rota henüz değişmez** (tek kullanıcı).<br>3) Telefon 1'de **"+1 Hâlâ Var"** tıklanır → aynı saniye rota **Mühendislik–İİBF Kapalı Alt Geçit** engelsiz koridoruna (~615 m) kayar! | **Dış Ses (0:28–0:35):** *"Gerçek buzlanma ihbarı tek kişiyle rotayı bozmaz. İkinci kullanıcı '+1' dediği an..."*<br>**[0:36–0:42 Dış Ses Susar — Net TTS]:** *"Dikkat! Önünüzdeki yolda buzlanma bildirildi. Güvenli alternatif rotaya yönlendiriliyorsunuz."* |
| **0:42 – 0:52** *(10 sn)* | **Split-Screen: Telefon 2 (Görevli Modu) + Telefon 1** | 1) Telefon 2'de aynı noktaya basılıp **30 m tekilleştirme** (*"Hâlâ var mı?"*) 2 saniye gösterilir.<br>2) Görevli Modu açılır → **"Tuzlandı / Çözüldü"** tıklanır → Telefon 1'de pin kapanır, rota normale döner, **`+30 Kampüs Puanı`** ve rozet bildirimi görünür. | **Dış Ses:** *"30 metre tekilleştirme çöp yükünü keser. Görevli 'Tuzlandı' dediğinde pin kapanır, rota normale döner, öğrenci 30 puan kazanır."* |
| **0:52 – 0:60** *(8 sn)* | **Kapanış Kartı (Özet Metrikler + QR)** | Uçak modu açılıp haritanın `campus_graph.json` zeminiyle çevrimdışı kaldığı 3 sn gösterilir → Kapanış kartı: **`0 TL Bulut AI` · `~28–38 MB APK` · `54 OSM Düğümü` · `ATADEV27`**. | **Dış Ses:** *"İnternet kesilse de çevrimdışı çalışan, sıfır maliyetli Kampüs Yaşam. Teşekkürler!"* |

### TTS ve Ses Kayıt İpuçları
1. **Harici Mikrofon / Yakın Konumlandırma:** Telefon 1'in alt hoparlörü kayıt mikrofonundan 15–20 cm uzakta sabitlenmeli; yankılı boş odadan kaçınılmalı.
2. **TTS Ses Hızı:** Uygulama varsayılanı (`tr-TR`, `speechRate: 0.50`, `volume: 1.0`, `3 sn` tekrar filtresi) videoda net diksiyon verir; kayıttan önce 1 kez test cümlesi oynatılarak Android Türkçe ses paketinin indirili olduğundan emin olun.
3. **Altyazı Güvencesi:** Salon hoparlörü düşük kalırsa diye TTS cümlelerinin ve kritik metriklerin (`~50 ms / 0 Bayt`, `2 Kullanıcı Kalkanı`, `+30 Puan`) altına kalın beyaz/sarı altyazı bindirilir.
4. **Dosya Formatı:** `1080p / 30fps / MP4 (H.264 + AAC)`, hem sunum bilgisayarına yerel kaydedilir hem de USB bellekte yedeklenir.
