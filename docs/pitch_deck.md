# Kampüs Yaşam — ATADEV27 Hackathon Sunum Dosyası (Pitch Deck, Jüri Kalkanı & Yedek Demo Senaryosu)

> **Proje:** Kampüs Yaşam (Atatürk Üniversitesi Canlı Kampüs Haritası — Flutter / Android)  
> **Etkinlik:** ATADEV27 Hackathon — Erzurum  
> **Sunum Süresi:** 4 Dakika Canlı Sahne Akışı + Soru-Cevap (Jüriye 2. Test Cihazı Teslimi)  
> **Teknik Tutarlılık:** Bu dokümandaki uygulama bilgileri, projenin 27.12.2026 tarihindeki gerçek kod tabanı ve iki gerçek telefonda yapılan testlerle (`campus_graph.json`, `seed_places.json`, `lib/contracts/`, `lib/routing/`, `lib/services/`, `supabase/migrations`, `AGENTS.md`, `docs/SOZLESME.md`, `docs/KISI4_GOREV.md`) birebir uyumludur. Doğrulanmamış dış istatistikler `[DOĞRULANACAK]` olarak işaretlenmiştir.

---

## 1. 4 Dakikalık Sahne Akışı — "-20 °C'de Bir Atatürk Üniversitesi Öğrencisinin Günü"

**Sahne Kurulumu:**
- **Telefon 1 (Samsung A71 — Ekrana Yansıtılan Öğrenci Telefonu):** Öğrenci e-postası ile giriş yapılmış, başlangıç konumu **Merkezi Yemekhane**, hedef **Prof. Dr. Fuat Sezgin Merkez Kütüphanesi**, **Sıcak + Engelsiz** seçenekleri açık (**455 m** rota hazır). **Türkçe TTS sesi %100 açık** (mikrofona yakın tutulur). Uygulama kapatılmayacak (kapatılırsa seçimler sıfırlanır).
- **Telefon 2 (OPPO A3 — Saha / Görevli Telefonu):** Telefon 1'den farklı üniversite e-postasıyla giriş yapılmış ve `staff` tablosunda **Görevli** yetkisi tanımlı. Önce buzlanma ihbarını açar, ardından Görevli rolüyle ihbarı çözer. Çıkış yapılmayacak (çıkış yapılırsa `staff` yetkisi kaybolur).
- **Şeffaflık Notu (`AGENTS.md`):** Haritadaki başlangıç/saatlik yoğunluk verileri güncel canlı bildirim yoksa **"Tahmini"** etiketiyle gösterilir; örnek veriler gerçekmiş gibi sunulmaz. Sahnede canlı mekân durumu gösterilecekse önce telefondan bildirim yapılır.

| Zaman | Bölüm | Sahne Aksiyonu & Konuşmacı İpucu (Cue Card) |
|---|---|---|
| **0:00 – 0:45** *(45 sn)* | **Slayt 1–2**<br>Problem Açılışı | **Açılış Kancası:** *"Erzurum'da sabah -20 °C. Binlerce Atatürk Üniversitesi öğrencisi (`70 bin+ öğrenci` `[DOĞRULANACAK — kaynak ve bakılma tarihi]`) her gün aynı dört soruyla uyanıyor: Ring nerede, kütüphanede yer/priz var mı, yemekhane sırası ne durumda, yürüdüğüm yolda buzlanma ya da engel var mı?"*<br>**Dış Kanıtlar (Ekranda yalnızca doğrulanmış ve ekran görüntüsü alınmış olanlar gösterilir):**<br>• Resmi `tr.atauni.mobil`: Google Play `2,6★ / 336 yorum` (telefonlarda `2,5★`) `[DOĞRULANACAK — Google Play, bakılma tarihi ve ekran görüntüsü]`.<br>• Şikayetvar Marka Karnesi: `19 / 100` (`564 şikâyet`) ve VarAtlas Yönetim Puanı `1,5 / 5` `[DOĞRULANACAK — kaynak bağlantısı, bakılma tarihi ve ekran görüntüsü]`.<br>• `atauni.edu.tr/ulasim/` sayfasında ring saatleri ve durak yerleri bilgisinin boş olması `[DOĞRULANACAK — sayfa erişim tarihi ve ekran görüntüsü]`.<br>• Prof. Dr. Fuat Sezgin Merkez Kütüphanesi kapasitesi (`7.350 m² / ~600 kişi`) `[DOĞRULANACAK — resmi kaynak ve bakılma tarihi]`.<br>• **Kış Tehlikeleri:** Erzurum kışında buzlanan yollar, merdivenler, rampalar ve arızalı DOA makineleri.<br>**Geçiş Cümlesi:** *"Biz resmi bir API'yi beklemeden, öğrencilerin birbirini saniyeler içinde koruduğu **Kampüs Yaşam**'ı inşa ettik."* |
| **0:45 – 1:40** *(55 sn)* | **Slayt 3 + Canlı Demo 1**<br>Gerçek OSM Haritası, Mekân Durumu & Sıcak + Engelsiz Rota | **Telefon 1 (Samsung A71) Yansıtılır:** OpenStreetMap tabanlı **54 nokta, 79 yol, 7 merdivenli yol ve 37 mekân** içeren Atatürk Üniversitesi kampüs haritası ekranda.<br>1. **Mekân Bilgisi (Şeffaf Gösterim):** Bir mekân kartı açılır. Canlı bildirim girilmediyse uygulamanın eski/örnek veriyi canlı gibi göstermeyip **"Tahmini"** yazdığı vurgulanır. (Sahnede canlı doluluk/priz/sessizlik gösterilecekse önce telefondan anlık durum bildirimi yapılır.)<br>2. **Sıcak + Engelsiz Rota:** Başlangıç **Merkezi Yemekhane**, hedef **Prof. Dr. Fuat Sezgin Merkez Kütüphanesi**. Birbirinden bağımsız **"Sıcak"** ve **"Engelsiz"** seçeneklerinin ikisi birden açık.<br>3. **Rota Hesabı:** Uygulama açık/merdivenli kestirmeler yerine kapalı ve rampalı koridor üzerinden **455 m** rota çizer (`e_09 → e_08 → e_07 → e_06 → e_05`).<br>**Vurgu:** *"Uygun ve güvenli yol yoksa uygulama asla güvensiz rota önermez; bunu kullanıcıya açıkça söyler."* |
| **1:40 – 2:45** *(65 sn)* | **Slayt 4 + Canlı Demo 2**<br>Çift Telefon Canlı Senkron, Cihaz İçi Fotoğraf Filtresi & 2 Kişi Kalkanı | **Telefon 2 (OPPO A3) Sahneye Alınır:**<br>1. **Alakasız Fotoğraf Filtresi:** Canlı kamera açılır (galeri kapalıdır). Alakasız bir nesne (yüz, yiyecek veya ekran) çekilir → **Cihaz içi ML Kit** fotoğrafı telefonda eler. **Reddedilen fotoğraf telefondan çıkmaz.**<br>2. **Gerçek Buzlanma İhbarı & 2 Kişi Kalkanı:** **Edebiyat Fakültesi ile Mediko–Edebiyat Kapalı Yürüyüş Koridoru arası (`e_07`)** için buzlanma fotoğrafı çekilip ihbar gönderilir (sahneden önce *"İhbar göndermeden dene"* ile test edilmiş görsel kullanılır). İhbar iki telefonda da haritaya düşer.<br>• **Kritik Ürün Kuralı (`AGENTS.md`):** Samsung A71 gösterilir: *"Tek kullanıcı ihbar açtı ama **rota değişmedi**! Çünkü kuralımız net: Rota yalnızca **2 farklı kişinin (e-postanın)** doğruladığı ihbarla değişir; demoda bile eşiği düşürmüyoruz."*<br>3. **Canlı Rota Kayması & Türkçe Sesli Uyarı:** Samsung A71 üzerinden ihbara ikinci onay verilir (`confirmCount: 1 → 2`, kişi başına tek oy sunucuda denetlenir; aynı kişinin ikinci oyu engellenir). Aynı anda:<br>• Yol baştan sona yeniden hesaplanır: **455 m → 571 m** (**116 m daha uzun**), eski yol haritada kesikli görünür.<br>• Ekrandaki uyarı görünür ve Samsung A71 Türkçe sesle okur: **"Dikkat! Yolunda buzlanma var. Rota değiştirildi, 116 m daha uzun."**<br>4. **30 m Yakın İhbar Tekilleştirme:** Aynı noktaya yeni ihbar açılmak istendiğinde yeni pin yerine mevcut ihbara onay / temizlendi seçeneği çıkar. |
| **2:45 – 3:25** *(40 sn)* | **Canlı Demo 3**<br>Görevli Çözümü (Kapalı Döngü) | **Telefon 2 (OPPO A3 — Görevli Rolü):**<br>1. Görevli yetkisinin `staff` tablosu ve sunucu kurallarıyla (`supabase/migrations`, 15 veritabanı kuralı testi) korunduğu belirtilir.<br>2. Görevli, `e_07` buzlanma ihbarına dokunup **"Tuzlandı / Çözüldü"** butonuna basar.<br>3. **Telefon 1'de (Samsung A71) Anlık Sonuç:**<br>• Tehlike pini haritadan kalkar.<br>• Rota tekrar **455 m**'lik en kısa sıcak ve engelsiz koridora döner.<br>**Kapanış Cümlesi:** *"Sadece şikâyet toplayan bir liste değil; öğrenciden saha görevlisine, oradan tekrar öğrenciye dönen kapalı döngü bir kampüs haritası."* |
| **3:25 – 4:00** *(35 sn)* | **Slayt 5–8**<br>Rota Mantığı, Güven/Gizlilik, AI Beyanı & Kapanış | **Hızlı 4 Vurgu (Slayt 5–8):**<br>1. **Rota & Çevrimdışı Çalışma:** `campus_graph.json` üzerinde çalışan Dijkstra motoru; internet kesilse bile **rota, sade harita ve ses** çalışır (telefonlar arası canlı senkron internet gerektirir).<br>2. **Güven, Gizlilik & Altyapı:** Supabase ücretsiz katman (veri + fotoğraf depolama), **31,7 MB (arm64)** APK, **117 uygulama + 15 veritabanı kuralı testi**. Üniversite e-postası biçimi ve kişi başına tek oy denetleniyor; gerçek kullanımda e-posta onayı eklenecek. Reddedilen fotoğraf telefondan çıkmaz.<br>3. **ATADEV27 Şeffaf AI Beyanı:** Uygulamada cihaz içi ML Kit fotoğraf filtresi + Türkçe TTS; geliştirmede **Claude Code, Codex ve Antigravity** kullanıldığı açıkça beyan edilir.<br>4. **Jüriye Cihaz Teslimi:** İki gerçek telefonda test edilen uygulama soru-cevapta jürinin incelemesine sunulur. |

---

## 2. 8 Slaytlık Net Tasarım & İçerik Planı (`sunum/Kampus_Yasam_Sunum.pptx` ile Birebir)

> **Tasarım Kuralı:** Uygulamanın kendi renk paleti — `#0B4F7A` mavi, `#B91C1C` tehlike kırmızısı, `#F3F7FA` zemin, `#0E1B2A` yazı. Her slaytta en çok 3 kısa madde, en küçük yazı 24 punto, konuşma metni slaytta değil konuşmacı notlarında.

### Slayt 1 — Kapak
- **Başlık:** **Kampüs Yaşam** — Atatürk Üniversitesi Canlı Kampüs Haritası
- **Maddeler:**
  - **Sıcak + Engelsiz + Sesli** kampüs rotası
  - **54 nokta · 79 yol · 7 merdivenli yol · 37 mekân** (OpenStreetMap)
  - **ATADEV27 Hackathon** — Erzurum
- **Görsel Kutusu:** `Buraya: Samsung A71 ana harita ekran görüntüsü`

### Slayt 2 — Sorun
- **Başlık:** Erzurum Kışında Kampüste Kör Yürüyüş
- **Maddeler:**
  - **Kış engelleri:** Buzlanan yollar, merdivenler ve kapalı geçitler anlık bilinmiyor
  - **Mekân belirsizliği:** Kütüphane ve yemekhane yoğunluğu tek yerde görünmüyor
  - **Mevcut araçlar:** Memnuniyet düşük, ulaşım bilgisi eksik (`2,6★`, `19/100` `[DOĞRULANACAK]`)
- **Görsel Kutusu:** `Buraya: Doğrulanmış Google Play, Şikayetvar ve ulaşım sayfası ekran görüntüleri`

### Slayt 3 — Çözüm
- **Başlık:** Tek Haritada Canlı Kampüs Ağı
- **Maddeler:**
  - **Sıcak** ve **Engelsiz** birlikte açılabilen 2 bağımsız seçenek
  - **37 mekân** için tahmini eğri ve canlı öğrenci bildirimi
  - **2 kişi onayı** ile değişen rota, **Görevli** ile kapanan tehlike
- **Görsel Kutusu:** `Buraya: Merkezi Yemekhane → Fuat Sezgin 455 m rota ekran görüntüsü`

### Slayt 4 — Canlı Demo Adımları
- **Başlık:** 2 Gerçek Telefonda Canlı Demo
- **Maddeler:**
  - **Samsung A71:** Merkezi Yemekhane → Fuat Sezgin (**455 m**, Sıcak + Engelsiz)
  - **OPPO A3:** `e_07` buzlanma ihbarı → A71 ikinci onay → **571 m (+116 m)** & Türkçe ses
  - **OPPO A3 (Görevli):** *"Tuzlandı / Çözüldü"* → tehlike kapanır, rota **455 m**'ye döner
- **Görsel Kutusu:** `Buraya: Rota değişimi uyarısı ("116 m daha uzun") ekran görüntüsü`

### Slayt 5 — Rota Nasıl Hesaplanıyor?
- **Başlık:** Kışa ve Erişilebilirliğe Özel Dijkstra Motoru
- **Maddeler:**
  - **Sıcak:** açık alan maruziyeti (`exposure`) ve doğrulanmış tehlike cezası eklenir
  - **Engelsiz:** 7 merdivenli yol ve doğrulanmış tehlikeli yollar kapanır; güvenli yol yoksa önerilmez
  - **Çevrimdışı:** internet yokken rota, sade harita ve Türkçe ses çalışır (senkron internet ister)
- **Görsel Kutusu:** `Buraya: 455 m ana rota ve 571 m alternatif rota karşılaştırması`

### Slayt 6 — Güven ve Gizlilik
- **Başlık:** Güven ve Gizlilik
- **Maddeler:**
  - **Cihaz içi filtre:** Alakasız fotoğrafı telefonda eler; **reddedilen dışarı çıkmaz**
  - **Tek oy kalkanı:** Üniversite e-posta biçimi ve kişi başı tek oy sunucuda denetlenir (gerçek kullanımda e-posta onayı eklenecek)
  - **Ölçülü altyapı:** Supabase ücretsiz katman; **31,7 MB** arm64 APK, **117 + 15 test**
- **Görsel Kutusu:** `Buraya: "İhbar göndermeden dene" fotoğraf filtresi ekran görüntüsü`

### Slayt 7 — Yapay Zekâ Beyanı
- **Başlık:** ATADEV27 Şeffaf Yapay Zekâ Beyanı
- **Maddeler:**
  - **Uygulama içi (cihaz içi):** ML Kit alakasız fotoğraf filtresi + Android Türkçe TTS
  - **Gerçek sınır:** ML Kit buzu tanımıyor; tehlikeyi ikinci kişinin onayı doğruluyor
  - **Geliştirme araçları:** **Claude Code, Codex ve Antigravity** kullanıldı; kod ve testler ekipçe doğrulandı
- **Görsel Kutusu:** `Buraya: Uygulama içi AI ve geliştirme araçları özet şeması`

### Slayt 8 — Kapanış
- **Başlık:** Kampüsü Birlikte Daha Güvenli Kılalım
- **Maddeler:**
  - İki gerçek telefonda test edildi: canlı ihbar, ikinci onay, rota kayması, görevli çözümü, çift oy engeli, Türkçe ses
  - Sıfır kurum API bağımlılığı; 2. fazda üniversite servislerine bağlanmaya hazır
  - **Şimdi deneyin:** Soru-cevapta 2 test cihazı ve kaynak kod açık
- **Görsel Kutusu:** `Buraya: GitHub depo QR kodu (github.com/Hamza1-6Tiryaki/Kampus_Yasam)`

---

## 3. Jüri Soru-Cevap Kalkanı (En Sert 6 Soruya 15 Saniyelik Hazır Yanıtlar)

### Soru 1: *"Çok sayıda öğrenci aynı anda fotoğraf çekip ihbar gönderirse sistem ve depolama nasıl korunuyor?"*
> **15 Saniyelik Yanıt:**  
> "Üç koruma katmanımız var. Birincisi **30 metre yakın ihbar tekilleştirme**: aynı noktada açık ihbar varsa yeni fotoğraf çekilmeden mevcut ihbara onay verilir. İkincisi **cihaz içi ML Kit**: yüz, yiyecek, ekran gibi alakasız fotoğrafları telefonda eler; **reddedilen fotoğraf telefondan çıkmaz**. Üçüncüsü geçen fotoğraflar sıkıştırılarak **Supabase** ücretsiz katmanına yüklenir; bulut AI maliyeti sıfırdır."

### Soru 2: *"Üniversite size OBS, Ring GPS veya HGS API'si vermezse uygulama çalışır mı?"*
> **15 Saniyelik Yanıt:**  
> "Evet, uygulamayı kurum API'sine bağımlı olmadan kurduk. Harita OpenStreetMap'ten (`54 nokta, 79 yol, 37 mekân`), mekân durumu ve tehlike bildirimleri ise öğrenci topluluğundan beslenir. Üniversite 2. fazda resmi API açtığında mevcut servis sözleşmeleri (`PlaceRepository`, `ReportRepository`) üzerinden doğrudan bağlanabilir."

### Soru 3: *"İlk gün kimse kullanmazsa harita boş kalmaz mı? (Cold-Start problemi)"*
> **15 Saniyelik Yanıt:**  
> "Boş kalmaz. İlk günden itibaren **54 nokta, 79 yol ve 37 mekân** üzerinde **Sıcak + Engelsiz + Sesli** rota tek kullanıcıyla bile çalışır. Canlı bildirim olmayan mekânlarda 24 saatlik yoğunluk eğrisi **'Tahmini'** etiketiyle şeffaf biçimde gösterilir; örnek veriyi asla canlı veri gibi sunmuyoruz."

### Soru 4: *"Troller sahte buzlanma ihbarı açıp rotaları kilitlerse veya ML Kit'i kandırırsa ne olur?"*
> **15 Saniyelik Yanıt:**  
> "Dürüst olalım: **ML Kit buzu tanımıyor**; karlı yolu 'Sky, Beach, Sand' gibi etiketleyebiliyor. Görevi yüz, yiyecek, ekran gibi alakasız fotoğrafları telefonda elemek. Asıl tehlike doğrulamasını **2 farklı kişinin onayı** yapıyor. Üniversite e-postası biçimi ve kişi başına tek oy sunucuda (`supabase/migrations`) denetleniyor; demoda bile bu eşiği düşürmüyoruz. Gerçek kullanımda e-posta onayı da eklenecek. Ayrıca ihbarların otomatik süresi doluyor (tehlike 12 saat) ve görevli tek tıkla kapatabiliyor."

### Soru 5: *"İnternet kesilirse uygulama ne kadar çalışıyor?"*
> **15 Saniyelik Yanıt:**  
> "Abartmadan net söyleyelim: internet kesildiğinde **rota hesaplama, sade harita (`campus_graph.json`) ve Türkçe sesli uyarı** çalışmaya devam eder. Telefonlar arası canlı ihbar senkronizasyonu ise doğası gereği internet bağlantısı gerektirir."

### Soru 6: *"Yapay zekâyı projenin tam olarak neresinde kullandınız?"*
> **15 Saniyelik Yanıt:**  
> "İki yerde şeffaf biçimde kullandık. Ürün içinde **cihaz içi ML Kit** (alakasız fotoğrafları telefonda eler; reddedilen fotoğraf telefondan çıkmaz) ve **Android Türkçe TTS** var; bulut LLM kullanmadık. Geliştirme sürecinde ise **Claude Code, Codex ve Antigravity** araçlarından yararlandık; tüm iş kuralları 117 uygulama ve 15 veritabanı kuralı testiyle doğrulandı."

---

## 4. 60 Saniyelik Yedek Demo Video Çekim Senaryosu

> **Amaç:** Sahne interneti kesilirse, fotoğraf sahne ışığında reddedilirse veya ekran yansıtma arızalanırsa tek tıkla oynatılacak, **60 saniyelik**, iki gerçek telefonda (**Samsung A71** + **OPPO A3**) çekilmiş yedek demo videosu. *(Durum: Henüz çekilmedi — çekim insan tarafından yapılacaktır. Ayrıntılı sahne provası ve acil durum planı için bkz. `docs/prova_plani.md`.)*

### Çekim Öncesi Kontrol Listesi
- **Telefon 1 (Samsung A71 — Öğrenci)** ve **Telefon 2 (OPPO A3 — İhbar / Görevli)** yan yana; parlaklık %100, **Rahatsız Etme (DND)** açık, ekran zaman aşımı en az 5 dk.
- İki telefonda birbirinden **farklı üniversite e-postası** girili; OPPO A3'te Sunum Paneli'nden **Görevli** açık ve sunucu kimliği Supabase `staff` tablosunda kayıtlı (`kullanicilar` tablosu kesinlikle ekranda görünmez).
- Samsung A71'de konum **Merkezi Yemekhane**, hedef **Prof. Dr. Fuat Sezgin Merkez Kütüphanesi**, **Sıcak + Engelsiz** açık (**455 m**: `e_09 → e_08 → e_07 → e_06 → e_05`), medya sesi **%100**.
- Önceki test ihbarları OPPO A3 (Görevli) üzerinden **"Tuzlandı / Çözüldü"** ile kapatılmış (`resetDemoReports()` canlı ihbarları silmez).
- **Uygulama kapatılmayacak** (seçimler sıfırlanır) ve **OPPO A3'te çıkış yapılmayacak** (`staff` yetkisi kaybolur).
- Kullanılacak buz fotoğrafı önceden Sunum Paneli'ndeki **"İhbar göndermeden dene"** düğmesiyle doğrulanmış; alakasız test nesnesi (yüz/yiyecek/ekran) masada hazır.

### Saniye Saniye Çekim Planı (0:00 – 0:60)

| Zaman | Ekran / Kamera Planı | Ekranda Ne Oluyor? | Ses / Dış Ses & TTS Kayıt İpucu |
|---|---|---|---|
| **0:00 – 0:08** *(8 sn)* | **Giriş + Harita (Samsung A71)** | Kampüs Yaşam haritası görünür: OpenStreetMap tabanlı **54 nokta, 79 yol, 7 merdivenli yol, 37 mekân**. Bir mekân kartında **"Tahmini"** etiketi kısaca görünür. | **Dış Ses:** *"-20 °C Erzurum kışında Atatürk Üniversitesi öğrencileri için canlı kampüs haritası: Kampüs Yaşam."* |
| **0:08 – 0:18** *(10 sn)* | **Samsung A71 Tam Ekran** | **Merkezi Yemekhane → Prof. Dr. Fuat Sezgin Merkez Kütüphanesi**, **Sıcak + Engelsiz** birlikte açık: merdivensiz, kapalı ve rampalı koridordan **455 m** rota (`e_09–e_05`) görünür. | **Dış Ses:** *"Sıcak ve Engelsiz birlikte açık. 7 merdivenli yolu atlayıp kapalı koridordan 455 metrelik güvenli rota hazır."* |
| **0:18 – 0:26** *(8 sn)* | **OPPO A3 Yakın Plan** | `İhbar et` ile canlı kamera açılır (galeri yok), alakasız bir nesne (yüz, yiyecek veya ekran) çekilir → cihaz içi ML Kit telefonda reddeder. | **Dış Ses:** *"Alakasız fotoğrafları cihaz içi ML Kit telefonda eliyor; reddedilen fotoğraf telefondan çıkmıyor."* |
| **0:26 – 0:42** *(16 sn)* | **Yan Yana: OPPO A3 (Sol) + Samsung A71 (Sağ)** | 1) OPPO A3, **Edebiyat Fakültesi – Mediko–Edebiyat Kapalı Yürüyüş Koridoru (`e_07`)** için buzlanma fotoğrafı çekip ihbar gönderir; pin iki telefona düşer, **Samsung A71'deki 455 m rota değişmez**.<br>2) Samsung A71 ihbara dokunup **"Hâlâ var"** basar → 2 farklı kişi onayıyla yol baştan sona değişir (**571 m**: `e_32–e_44`, **116 m daha uzun**, eski yol kesikli). | **Dış Ses (0:26–0:34):** *"Tek kişinin ihbarı rotayı değiştirmez. İkinci farklı kişi onayladığı an..."*<br>**[0:35–0:42 Dış Ses Susar — Net TTS]:** *"Dikkat! Yolunda buzlanma var. Rota değiştirildi, 116 m daha uzun."* |
| **0:42 – 0:52** *(10 sn)* | **Yan Yana: OPPO A3 (Görevli) + Samsung A71** | OPPO A3 Görevli rolüyle `e_07` ihbarına dokunup **"Tuzlandı / Çözüldü"** basar → Samsung A71'de pin kalkar, rota tekrar **455 m**'ye döner. *(Görevli çözümü için sesli anons yoktur.)* | **Dış Ses:** *"Görevli 'Tuzlandı / Çözüldü' dediğinde tehlike kapanır, rota tekrar 455 metreye döner."* |
| **0:52 – 0:60** *(8 sn)* | **Çevrimdışı Kısa Gösterim + Kapanış Kartı** | Uçak modunda `campus_graph.json` tabanlı sade harita ve rota görünür → Kapanış kartı: **31,7 MB APK · 117 + 15 Test · Supabase · ATADEV27**. | **Dış Ses:** *"İnternet kesilse bile rota, sade harita ve ses çalışır. Kampüs Yaşam, teşekkürler."* |

### Kayıt & Yedekleme İpuçları
1. **TTS Netliği:** Samsung A71 hoparlörü mikrofona 15–20 cm mesafede olmalı; **0:35–0:42** arasında dış ses tamamen susarak gerçek Türkçe uyarı cümlesini temiz kaydetmelidir.
2. **Altyazı:** Salon hoparlörü kısık kalırsa diye uyarı cümlesi (*"Dikkat! Yolunda buzlanma var. Rota değiştirildi, 116 m daha uzun."*) ve kilit geçişler ekrana net altyazı olarak eklenir.
3. **Çift Yedek:** `1080p / 30fps / MP4 (H.264 + AAC)` olarak hem sunum bilgisayarı masaüstüne (`Kampus_Yasam_Yedek_60sn.mp4`) hem USB belleğe kaydedilir; sunum öncesi sesli olarak 1 kez oynatılıp denenir.
