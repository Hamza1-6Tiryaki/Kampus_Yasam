# Kampüs Yaşam — 4 Dakikalık Sahne Prova Planı ve Acil Durum Rehberi

> **Toplam Süre:** Tam **4 dakika (240 saniye)** — slaytlar (`sunum/Kampus_Yasam_Sunum.pptx`) + 2 gerçek telefonda canlı demo (**Samsung A71** & **OPPO A3**).  
> **Durum:** Prova planı hazırdır; sahne öncesi **en az 3 kez kronometreyle prova** ekip tarafından yapılacaktır (henüz yapılmadı).  
> **İlgili Belgeler:** `docs/pitch_deck.md` (içerik, jüri soru-cevap, 60 sn yedek video) · `docs/qa_checklist.md` (sahne öncesi kontrol listesi) · `sunum/Kampus_Yasam_Sunum.pptx` (8 slayt + konuşmacı notları).

---

## 1. Sahne Rolleri ve Cihaz Yerleşimi

| Rol | Cihaz / Sorumluluk | Sahne Öncesi Hazır Durum |
|---|---|---|
| **Konuşmacı (Kişi A)** | **Sunum bilgisayarı + Telefon 1 (Samsung A71 — Öğrenci)** | Samsung A71 ekrana yansıtılmış, medya sesi **%100**, mikrofona yakın. Farklı üniversite e-postasıyla giriş yapılı; konum **Merkezi Yemekhane**, hedef **Prof. Dr. Fuat Sezgin Merkez Kütüphanesi**, **Sıcak + Engelsiz** açık (**455 m** rota hazır). |
| **Operatör (Kişi B)** | **Telefon 2 (OPPO A3 — İhbar / Görevli)** | Samsung A71'den **farklı** üniversite e-postasıyla giriş yapılı. Sunum Paneli'nde **Görevli** açık ve sunucu kimliği `staff` tablosunda kayıtlı. Masada 1 alakasız nesne (yüz/yiyecek/ekran) + 1 önceden *"İhbar göndermeden dene"* ile test edilmiş buz fotoğrafı (mat kâğıt baskı tercih edilir). |

> **3 Altın Yasak (Sahne Öncesi & Sahne Sırası):**
> 1. **Uygulamayı kapatma** — kapatılırsa Sunum Modu konumu ve rota seçimleri sıfırlanır.
> 2. **OPPO A3'te `Çıkış yap` basma** — yeni anonim kimlik oluşur ve `staff` görevli yetkisi kaybolur.
> 3. **Supabase `kullanicilar` tablosunu ekrana yansıtma** — kişisel veridir. Eski ihbar temizliği yalnızca OPPO A3'ten **"Tuzlandı / Çözüldü"** ile yapılır (`resetDemoReports()` canlı ihbarları silmez).

---

## 2. Saniye Bazlı 4 Dakikalık Akış (0:00 – 4:00)

| Saniye | Slayt / Ekran | Kim | Neye Basacak / Ne Yapacak | Ne Söyleyecek |
|---|---|---|---|---|
| **0:00 – 0:15** *(15 sn)* | **Slayt 1** (Kapak) | Konuşmacı | Slayt 1 ekranda açık; iki telefon masada hazır. | *"Merhaba, ATADEV27 için geliştirdiğimiz Kampüs Yaşam'ı sunuyoruz. Erzurum kışında Atatürk Üniversitesi öğrencileri için OpenStreetMap tabanlı 54 nokta, 79 yol ve 37 mekân üzerinde çalışan, sıcak, engelsiz ve sesli canlı kampüs haritası yaptık."* |
| **0:15 – 0:45** *(30 sn)* | **Slayt 2** (Sorun) | Konuşmacı | Slayt 2'ye geçer (`→`). | *"Erzurum'da sabah eksi yirmi derecede kampüste yürürken hangi yolun buzlu olduğu, hangi geçidin kapalı olduğu ve kütüphane ya da yemekhanede yer durumu tek yerde görünmüyor. Mevcut uygulamalarda memnuniyet düşük, ulaşım bilgisi eksik."* *(Not: Ekranda yalnızca sunum öncesi doğrulanıp ekran görüntüsü alınmış dış veriler okunur; doğrulanmayan istatistik okunmaz `[DOĞRULANACAK]`.)* *"Resmi API beklemeden öğrencilerin birbirini saniyeler içinde koruduğu Kampüs Yaşam'ı inşa ettik."* |
| **0:45 – 1:10** *(25 sn)* | **Slayt 3** (Çözüm) | Konuşmacı | Slayt 3'e geçer (`→`). | *"Uygulamada Sıcak ve Engelsiz aynı anda açılabilen iki ayrı seçenektir; güvenli yol yoksa bunu söyler, güvensiz yol önermez. 37 mekânda güncel canlı bildirim yoksa eski veriyi canlı gibi göstermez, 'Tahmini' yazar. Tehlike 2 farklı kişinin onayıyla rotaya yansır, görevli tek dokunuşla kapatır."* |
| **1:10 – 1:40** *(30 sn)* | **Canlı Demo 1** (Samsung A71 yansıtma) | Konuşmacı | Projeksiyonu Samsung A71'e geçirir (veya yan pencerede büyütür). Bir mekân pinine dokunup **"Tahmini"** etiketini gösterir, kartı kapatır. **Merkezi Yemekhane → Fuat Sezgin** rotasını ve açık olan **Sıcak + Engelsiz** düğmelerini işaret eder (**455 m**). | *"Şimdi Samsung A71'de canlı bakıyoruz. Bir mekân kartı açtığımızda canlı bildirim girilmediği için 'Tahmini' yazıyor; örnek veriyi canlı gibi sunmuyoruz. Rotamız Merkezi Yemekhane'den Fuat Sezgin'e; Sıcak ve Engelsiz birlikte açık. 7 merdivenli yolu atlayıp kapalı ve rampalı koridordan 455 metrelik güvenli rotayı çizdi."* |
| **1:40 – 2:00** *(20 sn)* | **Slayt 4 → Demo 2a** (OPPO A3) | Operatör (OPPO A3) + Konuşmacı | Operatör OPPO A3'te **`İhbar et`** basar, galeri olmadığını gösterir, canlı kamera ile alakasız nesne (yüz, yiyecek veya ekran) çeker → red mesajını jüriye doğru tutar. | *"Şimdi kötüye kullanıma bakalım. OPPO A3'te canlı kamera açıldı, galeri yok. Alakasız bir nesne çekildiğinde cihaz içi ML Kit bunu telefonda eliyor; reddedilen fotoğraf telefondan çıkmıyor."* |
| **2:00 – 2:20** *(20 sn)* | **Canlı Demo 2b** (OPPO A3 → A71) | Operatör (OPPO A3) + Konuşmacı | Operatör OPPO A3'te önceden *"İhbar göndermeden dene"* ile test edilmiş buz fotoğrafını çeker; **Edebiyat Fakültesi – Mediko–Edebiyat Kapalı Yürüyüş Koridoru arası (`e_07`)** için **Buzlanma / Kaygan Yol** ihbarını gönderir. Konuşmacı Samsung A71'de pinin düştüğünü ama **455 m** rotanın **değişmediğini** gösterir. | *"Şimdi `e_07` yoluna gerçek buzlanma ihbarı gönderdik. İhbar iki telefonda da haritaya düştü ama **dikkat**: Samsung A71'deki 455 metrelik rota değişmedi! Çünkü kuralımız net: rota yalnızca 2 farklı kişinin doğrulamasıyla değişir; demoda bile eşiği düşürmüyoruz."* |
| **2:20 – 2:50** *(30 sn)* | **Canlı Demo 2c** (Samsung A71 — 2. Onay & TTS) | Konuşmacı (Samsung A71) | Konuşmacı Samsung A71'de `e_07` ihbar pinine dokunur → **`Hâlâ var`** basar → **Samsung A71'i mikrofona yaklaştırır ve 4–5 saniye tamamen susar** (TTS okur). Eski kesikli yolu ve **571 m (+116 m)** yazısını gösterir. | (Basarken): *"İkinci farklı öğrenci onayladığı an..."*<br>**[SUS — Samsung A71 Türkçe TTS okur: "Dikkat! Yolunda buzlanma var. Rota değiştirildi, 116 m daha uzun."]**<br>(TTS bitince): *"Yol baştan sona değişti: 455 metreden 571 metreye çıktı, eski yol kesikli kaldı ve uyarı sesli okundu."* |
| **2:50 – 3:25** *(35 sn)* | **Canlı Demo 3** (OPPO A3 Görevli → A71) | Operatör (OPPO A3) + Konuşmacı | Operatör OPPO A3'te (Görevli rolü açık) `e_07` ihbar pinine dokunup **`Tuzlandı / Çözüldü`** basar. Konuşmacı Samsung A71'de pinin kalktığını ve rotanın tekrar **455 m**'ye döndüğünü gösterir. | *"Şimdi kapalı döngünün son halkası: saha görevlisi. Görevli yetkisi sunucuda `staff` tablosuyla korunuyor. Görevli 'Tuzlandı / Çözüldü' bastığında tehlike haritadan kapanıyor ve öğrencinin rotası tekrar 455 metreye dönüyor."* |
| **3:25 – 3:35** *(10 sn)* | **Slayt 5** (Rota Nasıl Hesaplanıyor) | Konuşmacı | Slayt 5'e geçer (`→`). | *"Rota motoru 54 nokta ve 79 yolda çalışır: Sıcak mod açık alanı cezalandırır, Engelsiz mod 7 merdivenli yolu kapatır ve uygun yol yoksa güvensiz rota önermez. İnternet kesilse bile rota, sade harita ve ses çalışır; telefonlar arası senkron internet ister."* |
| **3:35 – 3:45** *(10 sn)* | **Slayt 6** (Güven ve Gizlilik) | Konuşmacı | Slayt 6'ya geçer (`→`). | *"Reddedilen fotoğraf telefondan çıkmaz. Üniversite e-postası biçimi ve kişi başına tek oy sunucuda denetlenir; gerçek kullanımda e-posta onayı eklenecek. Supabase ücretsiz katmanda, 31,7 MB arm64 APK, 117 uygulama ve 15 veritabanı kuralı testiyle hazır."* |
| **3:45 – 3:53** *(8 sn)* | **Slayt 7** (Yapay Zekâ Beyanı) | Konuşmacı | Slayt 7'ye geçer (`→`). | *"Yapay zekâda şeffafız: uygulamada cihaz içi ML Kit ve Türkçe ses var. ML Kit buzu tanımıyor; alakasız görseli eliyor, tehlikeyi ikinci onay doğruluyor. Geliştirmede Claude Code, Codex ve Antigravity kullandık."* |
| **3:53 – 4:00** *(7 sn)* | **Slayt 8** (Kapanış) | Konuşmacı | Slayt 8'e geçer (`→`), iki test telefonunu soru-cevap için hazırlar. | *"Altı temel akış iki gerçek telefonda canlı doğrulandı. Soru-cevapta cihazları inceleyebilirsiniz. Dinlediğiniz için teşekkür ederiz."* |

---

## 3. Acil Durum Müdahale Rehberi (B Planı)

> **Temel Kural:** Sahne süresi **4 dakikayı aşmamalı**. Bir aksaklıkta aynı adımı **10 saniyeden uzun** deneme; aşağıdaki B planına sakin ve şeffaf şekilde geç.

### Senaryo A — Buz Fotoğrafı Sahnede Reddedilirse (ML Kit False Reject)
- **Olası Neden:** Ekrandan çekilen fotoğrafta parlama / piksel deseni nedeniyle ML Kit'in görseli "ekran" sınıfında elemesi veya karanlık sahne ışığı.
- **Önleme:** Sahneden önce OPPO A3'te Sunum Paneli'ndeki **"İhbar göndermeden dene"** düğmesiyle **mat kâğıda basılı** buz/kar görselini (tercihen 2 farklı görsel) salondaki ışıkta test et.
- **Sahnede Anında Yapılacaklar:**
  1. **Sakin kal ve bunu artıya çevir:** *"Gördüğünüz gibi cihaz içi ML Kit sahne ışığı/ekran yansımasını eledi; reddedilen fotoğraf telefondan çıkmadı."*
  2. **1 kez yedek mat baskıyı dene (maks. 8–10 sn):** Operatör önceden test edilmiş ikinci mat kâğıt buz görselini parlamasız açıdan çeker.
  3. **Yine reddedilirse zaman kaybetme:** Konuşmacı **60 saniyelik yedek demo videosunun `0:26` saniyesini** açar (`e_07` ihbar → 2. onay → 571 m + TTS → görevli çözümü), ardından Slayt 5–8 ile sunumu zamanında bitirir.

### Senaryo B — Salon İnterneti / Eduroam Kesilirse (Supabase Senkronu Durursa)
- **Olası Neden:** Salon Wi-Fi tıkanması veya okul ağı engeli.
- **Önleme:** Sahneye mümkünse doğrudan **4.5G kişisel erişim noktasına (yedek hotspot)** bağlı çık; Wi-Fi kullanılıyorsa yedek hotspot iki telefonda da kayıtlı ve tek dokunuşla geçmeye hazır olsun.
- **Sahnede Anında Yapılacaklar:**
  1. **İlk 5 saniye:** İki telefonu yedek 4.5G hotspot'a geçir.
  2. **Mobil veri de çekmiyorsa uygulamayı kapatmadan çevrimdışı çalışma göster:** Samsung A71'de `campus_graph.json` tabanlı sade haritanın ve **455 m** rotanın hâlâ çalıştığını göstererek şunu söyle: *"İnternet kesildi ama uygulama çökmüyor; rota hesaplama, sade harita ve ses çevrimdışı çalışıyor. Telefonlar arası senkron internet istediği için çift telefon akışını 60 saniyelik gerçek kayıt videomuzdan gösteriyoruz."*
  3. **60 sn yedek videoyu oynat** (`Kampus_Yasam_Yedek_60sn.mp4`), video biter bitmez Slayt 5–8 ile zamanında kapat.

### Senaryo C — Samsung A71'den Türkçe Ses (TTS) Çıkmazsa veya Duyulmazsa
- **Olası Neden:** Medya sesinin kısılması, scrcpy / HDMI yansıtmanın sesi bilgisayara yönlendirmesi veya salon gürültüsü.
- **Önleme:** Sahne öncesi Samsung A71 medya sesini **%100** yap, scrcpy kullanılıyorsa ses yönlendirmesini kapat (`--no-audio`) ki ses doğrudan telefon hoparlöründen çıksın; telefonu kürsü mikrofonunun 15–20 cm yakınına koy.
- **Sahnede Anında Yapılacaklar:**
  1. **Anlık kontrol (1–2 sn):** Samsung A71 ses açma tuşuna bas.
  2. **2 saniye içinde ses gelmezse bekleme:** Ekrandaki kırmızı rota değişimi uyarı kutusunu işaret et ve cümleyi **kendin net biçimde oku**: *"Ekrandaki uyarı bandında da gördüğünüz gibi uyarı tetiklendi: 'Dikkat! Yolunda buzlanma var. Rota değiştirildi, 116 m daha uzun.'"*
  3. **Soru-cevapta telafi:** Yansıtma kablosunu çıkardıktan sonra jürinin yanında sesi telefondan canlı dinlet.

### Senaryo D — Uygulama Yanlışlıkla Kapanırsa veya OPPO Yetkisi Kaybolursa
- **Samsung A71 uygulaması kapanırsa:** Sunum Paneli'nden **Merkezi Yemekhane** + hedef **Prof. Dr. Fuat Sezgin Merkez Kütüphanesi** + **Sıcak + Engelsiz** seçimi ~10 saniyede yenilenir; bu sırada Konuşmacı Slayt 3 veya Slayt 5'i anlatarak boşluk bırakmaz.
- **OPPO A3'te yanlışlıkla `Çıkış yap` basılırsa:** Yeni anonim kimlik oluştuğu için `staff` yetkisi düşer. Sahnede Supabase paneli **kesinlikle açılmaz** (`kullanicilar` tablosu kişisel veridir); Görevli çözümü adımı (`2:50–3:25`) 60 sn yedek videonun `0:42–0:52` kesitinden gösterilir.

---

## 4. Kronometreli Prova Takip Çizelgesi (En Az 3 Prova — İnsan Dolduracak)

> **Hedef:** En az 3 kesintisiz prova, her biri **≤ 3:55** (5 saniye güvenlik payı).

| Prova No | Tarih / Saat | Toplam Süre | Takılan / Geciken Adım | Düzeltme Notu | Durum |
|---|---|---|---|---|---|
| **Prova 1** | | | | | [ ] |
| **Prova 2** | | | | | [ ] |
| **Prova 3** | | | | | [ ] |
| **Salonda Son Kontrol** | | | | | [ ] |
