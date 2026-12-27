# Kampüs Yaşam — QA ve Sahne Hazırlık Kontrol Listesi

Bu belge, ATADEV27 Atatürk Üniversitesi canlı kampüs haritası (`kampus_yasam`) için iki gerçek telefon (Samsung A71 & OPPO A3) doğrulaması, çevrimdışı kontroller, APK derleme ve sahne öncesi hazırlık adımlarını içerir.

> **Değişmez Ürün Kuralları (`AGENTS.md` & `docs/SOZLESME.md`)**
> - Rota **yalnızca 2 farklı kullanıcının** (farklı e-postanın) doğruladığı ihbarla değişir (ihbarı açan dahil). Demoda da eşik düşürülmez.
> - **Sıcak** ve **Engelsiz** birlikte açılabilen iki ayrı seçenektir. Uygun yol yoksa bu açıkça söylenir; güvensiz yol önerilmez.
> - OSM harita karoları önceden indirilmez ve pakete gömülmez; çevrimdışı zemin `campus_graph.json` üzerinden çizilir.
> - Haritada OpenStreetMap atfı görünür; `userAgentPackageName` değeri `com.kampusyasam.kampus_yasam` olur.
> - Örnek veriler gerçekmiş gibi gösterilmez; canlı bildirim olmayan mekânlarda **"Tahmini"** yazar.
> - Depo herkese açıktır: `supabase.env.json`, API anahtarı, gerçek e-posta adresi veya Supabase `kullanicilar` tablosu görüntüsü paylaşılmaz.

---

## 1. İki Gerçek Telefonda Doğrulanan Temel Akışlar (27.12.2026)

Aşağıdaki 6 akış, **Samsung A71** (öğrenci, ekrana yansıtılan cihaz) ve **OPPO A3** (ihbar açan / görevli cihaz) üzerinde gerçek ortamda denenmiştir (`docs/KISI4_GOREV.md`):

- [x] **Canlı ihbar:** OPPO A3'ten gönderilen buzlanma ihbarı Supabase üzerinden Samsung A71 haritasına canlı düştü.
- [x] **İkinci onay:** İki farklı üniversite e-postasıyla ikinci onay verildi (`confirmCount: 1 → 2`).
- [x] **Rota kayması:** İkinci onay sonrası rota baştan sona değişti (**455 m → 571 m**, `"116 m daha uzun"`).
- [x] **Görevli çözümü:** OPPO A3 `staff` yetkisiyle **"Tuzlandı / Çözüldü"** bastığında ihbar kapandı ve rota tekrar **455 m**'ye döndü.
- [x] **Çift oy engeli:** Kişi (e-posta) başına tek oy sunucu kuralı (`supabase/migrations`) aynı kişinin ikinci oyunu engelledi.
- [x] **Türkçe ses:** Rota değiştiğinde Samsung A71 Türkçe sesli uyarıyı okudu (*"Dikkat! Yolunda buzlanma var. Rota değiştirildi, 116 m daha uzun."*).

---

## 2. Yeni Demo Rotasına Göre Canlı Sahne QA Matrisi

> **Demo Rotası:** **Merkezi Yemekhane → Prof. Dr. Fuat Sezgin Merkez Kütüphanesi**, **Sıcak + Engelsiz** açık (**455 m**: `e_09 → e_08 → e_07 → e_06 → e_05`).  
> **Buzlanma Noktası:** Edebiyat Fakültesi ile Mediko–Edebiyat Kapalı Yürüyüş Koridoru arası (`e_07`).  
> **Alternatif Rota (Onay Sonrası):** **571 m** (`e_32 → e_33 → e_39 → e_41 → e_43 → e_44`, **"116 m daha uzun"**).  
> **Not:** Aşağıdaki sahne provası kutuları yalnızca sahne öncesi son provada bir insan gerçekten denediğinde işaretlenir.

| Sahne | Aktör / Cihaz | Test Adımı | Beklenen Sonuç & Kabul Kriteri | Durum |
|---|---|---|---|---|
| **1. Giriş, Konum & 455 m Rota** | Telefon 1 (Samsung A71 — Öğrenci) | Üniversite e-postasıyla giriş yapılı (şifre ve onay kodu yok). Sunum Paneli'nden konum **Merkezi Yemekhane**, hedef **Prof. Dr. Fuat Sezgin Merkez Kütüphanesi** seçili. **Sıcak** ve **Engelsiz** birlikte açık. Bir mekân kartına bak. | Haritada 54 nokta, 79 yol, 7 merdivenli yol, 37 mekân görünür. Canlı bildirim girilmediyse mekân yoğunluğunda **"Tahmini"** yazar. Rota kapalı ve rampalı koridordan **455 m** (`e_09 → e_08 → e_07 → e_06 → e_05`) çizilir. | [ ] |
| **2. Cihaz İçi Fotoğraf Filtresi** | Telefon 2 (OPPO A3) | `İhbar et` ile canlı kamera aç (galeri seçeneği yok). Önce alakasız bir nesne (yüz, yiyecek veya ekran) çek. | Cihaz içi ML Kit alakasız fotoğrafı telefonda eler; **reddedilen fotoğraf telefondan çıkmaz**. *(ML Kit buzu tanımaz; görevi alakasız görselleri elemektir.)* | [ ] |
| **3. Tek Kişi İhbarı (Eşik Kalkanı)** | Telefon 2 (OPPO A3) → Telefon 1 (Samsung A71) | OPPO A3 ile önceden *"İhbar göndermeden dene"* ile test edilmiş buz görselini çekip `e_07` (Edebiyat Fakültesi – Mediko–Edebiyat Kapalı Yürüyüş Koridoru arası) için **Buzlanma / Kaygan Yol** ihbarı gönder. Samsung A71'i kontrol et. | İhbar iki telefonda da haritada görünür (`Onay bekleyen ihbar`, `confirmCount = 1`). Samsung A71'deki **455 m** rota **kesinlikle değişmez**. OPPO A3 kendi ihbarına ikinci onay veremez (çift oy engeli). | [ ] |
| **4. İkinci Onay, 571 m Rota & Türkçe Ses** | Telefon 1 (Samsung A71) | Samsung A71'de (farklı üniversite e-postasıyla) `e_07` ihbarına dokunup **"Hâlâ var"** butonuna bas. | `confirmCount = 2` (`Onaylı ihbar`) olur. Yol baştan sona değişir: **455 m → 571 m** (**116 m daha uzun**), eski yol kesikli görünür. Ekranda şu uyarı çıkar ve Türkçe ses aynı cümleyi okur: **"Dikkat! Yolunda buzlanma var. Rota değiştirildi, 116 m daha uzun."** | [ ] |
| **5. Görevli Çözümü (Kapalı Döngü)** | Telefon 2 (OPPO A3 — Görevli) → Telefon 1 | Samsung A71'de (öğrenci) çözüm yetkisi olmadığını doğrula. OPPO A3'te (Sunum Paneli'nde **Görevli** açık ve `staff` tablosunda kayıtlı) `e_07` ihbarına dokunup **"Tuzlandı / Çözüldü"** bas. | İhbar haritadan kapanır. Samsung A71 rotası tekrar **455 m**'lik en kısa sıcak ve engelsiz koridora döner. *(Not: "görevli tarafından çözüldü" sesli anonsu yoktur.)* | [ ] |
| **6. 30 m Yakın İhbar Tekilleştirme** | Telefon 1 veya 2 | Açık bir ihbarın 30 m yakınına aynı türde yeni ihbar açmayı dene. | Yeni pin oluşturmak yerine mevcut ihbar için **"Hâlâ var"** / **"Temizlendi"** doğrulama kartı açılır. | [ ] |

---

## 3. Çevrimdışı (Uçak Modu) Doğrulama Kontrol Listesi

> **Önemli:** Uygulama "%100 çevrimdışı" değildir. İnternet kesildiğinde **rota hesaplama, sade harita (`campus_graph.json`) ve Türkçe ses** çalışmaya devam eder; telefonlar arası canlı ihbar senkronizasyonu internet bağlantısı gerektirir.

Her iki test telefonunda Uçak Modu açılarak aşağıdakiler insan tarafından denenip işaretlenir:

- [ ] **Sade Harita Çizimi:** İnternet yokken harita boş/beyaz kalmaz; `campus_graph.json` tabanlı 54 nokta ve 79 yol çizilir.
- [ ] **OSM Atfı & User-Agent:** Haritada OpenStreetMap atfı görünür; çevrimiçi karo istekleri `com.kampusyasam.kampus_yasam` kimliği ile gider, önceden gömülü OSM karosu yoktur.
- [ ] **Rota Seçenekleri & Güvensiz Yol Kuralı:** `Sıcak`, `Engelsiz` ve `Sıcak + Engelsiz` birlikte çalışır; 7 merdivenli yol Engelsiz modda kapanır; uygun yol yoksa güvensiz yol önerilmez, kullanıcı açıkça uyarılır.
- [ ] **Cihaz İçi ML Kit Filtresi:** İnternet yokken alakasız fotoğraf (yüz/yiyecek/ekran) telefonda elenir, uygulama çökmez.
- [ ] **Türkçe TTS Ses Paketi (`tr-TR`):** Samsung A71'de çevrimdışı Türkçe ses verisi kurulu ve rota değişim uyarısı net duyuluyor.

---

## 4. Kalite Kapısı, Release APK ve İki Telefona Kurulum

> **Güncel Durum (27.12.2026):** **117 uygulama testi** + **15 veritabanı kuralı testi**; release `arm64-v8a` APK boyutu **31,7 MB**.

### 4.1 Test Komutları

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
# Veritabanı kural testleri (supabase/tests/kurallar.test.mjs)
```

### 4.2 Supabase Bağlantılı Release APK Derleme

`supabase.env.json` **asla** git deposuna eklenmez (`publishable` anahtar kullanılır; `secret` / `service_role` anahtarı uygulamaya konmaz):

```powershell
flutter build apk --release --split-per-abi --dart-define-from-file=supabase.env.json
```

Çıktı dosyası: `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (ölçülen boyut: **31,7 MB**).

### 4.3 İki Android Telefona `adb` ile Kurulum

```powershell
adb devices
adb -s <SAMSUNG_A71_SERIAL> install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
adb -s <OPPO_A3_SERIAL> install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Kurulumdan sonra OPPO A3'te `Sunum Paneli (Demo)` içindeki sunucu kimliğinin Supabase `staff` tablosunda ekli olduğunu doğrulayın.

---

## 5. Sahne Öncesi Son 10 Dakika Kontrol Listesi

> **Eski İhbar Temizliği Uyarısı:** `resetDemoReports()` canlı Supabase ihbarlarını **silmez**. Sahne öncesi eski test ihbarlarını **görevli telefon (OPPO A3)** üzerinden tek tek **"Tuzlandı / Çözüldü"** ile kapatın.

- [ ] **Eski İhbarlar Temizlendi:** Haritada kalan önceki test ihbarları OPPO A3 (Görevli) üzerinden **"Tuzlandı / Çözüldü"** basılarak kapatıldı.
- [ ] **İki Telefonda Farklı Üniversite E-postası:** Samsung A71 ve OPPO A3'te birbirinden farklı `@ogr.atauni.edu.tr` / `@atauni.edu.tr` adresleri girili (aksi hâlde kişi başına tek oy kuralı 2. onayı engeller).
- [ ] **Samsung A71 Konum ve Rota Hazır:** Sunum Paneli'nde konum **Merkezi Yemekhane**, hedef **Prof. Dr. Fuat Sezgin Merkez Kütüphanesi**, **Sıcak + Engelsiz** açık (**455 m** rota ekranda hazır).
- [ ] **OPPO A3'te Görevli Rolü Hazır:** Sunum Paneli'nde **Görevli** rolü açık ve sunucu kimliği Supabase `staff` tablosunda kayıtlı (`Tuzlandı / Çözüldü` düğmesi çalışıyor).
- [ ] **Uygulama Kapatılmayacak:** Her iki telefonda da uygulama sahne öncesi kapatılmayacak (uygulama kapatılırsa Sunum Modu konumu ve rota seçimleri sıfırlanır).
- [ ] **OPPO A3'te Çıkış Yapılmayacak:** `Çıkış yap` düğmesine basılmayacak (çıkış yapılırsa yeni anonim kimlik oluşur ve `staff` görevli yetkisi kaybolur).
- [ ] **Buz Fotoğrafı Önceden Denendi:** Kullanılacak buz/kar fotoğrafı OPPO A3'te Sunum Paneli'ndeki **"İhbar göndermeden dene"** düğmesiyle test edilip onaydan geçtiği doğrulandı.
- [ ] **Alakasız Fotoğraf Nesnesi Hazır:** Masada yüz, yiyecek veya ekran/klavye gibi ML Kit'in eleyeceği test nesnesi hazır.
- [ ] **Yedek Hotspot Hazır:** Salon Wi-Fi/Eduroam kopmasına karşı 4.5G kişisel erişim noktası açık/hazır ve her iki telefonda kayıtlı.
- [ ] **Ekran, Ses ve Bildirim Ayarları:**
  - [ ] Her iki telefonda **Rahatsız Etme (DND)** açık ve ekran zaman aşımı en az 5–10 dakika.
  - [ ] Samsung A71 medya sesi **%100**, Türkçe TTS salonda test edildi.
  - [ ] İki telefon tam şarjda, powerbank + USB-C kablolar yanınızda; Samsung A71 ekran yansıtma (scrcpy / HDMI) test edildi.
  - [ ] Supabase `kullanicilar` tablosu kesinlikle açık değil / ekrana yansıtılmıyor.
- [ ] **Yedek Video & Prova:** 60 saniyelik yedek video sunum bilgisayarında hazır; 4 dakikalık sunum kronometreyle en az 3 kez prova edildi.
