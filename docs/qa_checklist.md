# Kampüs Yaşam — QA ve Saha Hazırlık Kontrol Listesi (Saat 12–24)

Bu belge, ATADEV27 Atatürk Üniversitesi canlı kampüs haritası (`kampus_yasam`) için son 12 saatlik doğrulama, çevrimdışı dayanıklılık, APK derleme ve 4 dakikalık jüri sunumu hazırlık adımlarını kapsar.

> **Değişmez Ürün Kuralları (`AGENTS.md`)**
> - Rota **yalnızca 2 farklı kullanıcının** doğruladığı ihbarla değişir (ihbarı açan dahil). Demoda da eşik düşürülmez.
> - **Sıcak** ve **Engelsiz** birlikte açılabilen iki bağımsız seçenektir. Uygun yol yoksa güvensiz yol önerilmez, kullanıcı açıkça uyarılır.
> - OSM harita karoları pakete gömülmez; çevrimdışı zemin `campus_graph.json` / `campus_graph_atauni.json` üzerinden çizilir.
> - Haritada OpenStreetMap atfı görünür; `userAgentPackageName` değeri `com.kampusyasam.kampus_yasam` olur.
> - Örnek veriler gerçek veriymiş gibi sunulmaz.

---

## 1. 5 Sahnellik İki-Telefon Canlı Senkronizasyon QA Matrisi (4 Dk Jüri Demosu)

| Sahne | Süre | Aktör | Test Adımı | Beklenen Sonuç & Kabul Kriteri | Durum |
|---|---|---|---|---|---|
| **1. Giriş, Sunum Modu & Kütüphane Nabzı** | 0:00–0:50 | Tel 1 (Öğrenci) | Tek-Tık Demo Giriş yap; Sunum Modu'ndan **Fuat Sezgin Kütüphanesi** konumuna ışınlan. Kütüphane nabzına (`%95 dolu / priz yok`) bak; **Garaj Okuma Salonu** (`%30 sakin / priz var`) hedefini seç. **Sıcak** ve **Engelsiz** seçeneklerini birlikte aç. | Harita Fuat Sezgin'e odaklanır. Dijkstra merdivenli açık meydan (`e_02–e_04`) yerine kapalı ve rampalı Mediko koridorunu (`e_05–e_12`) `< 5 ms` içinde çizer; Türkçe TTS rotayı seslendirir. | [ ] |
| **2. Canlı Kamera + Cihaz İçi ML Anti-Troll** | 0:50–1:40 | Tel 2 (Öğrenci / Jüri) | Yeni buzlanma ihbarı aç. Galeri seçeneği olmadığını doğrula. Önce **kahve bardağı / klavye / selfie** çek, ardından gerçek **buz / sarkıt** görseli çek. | Troll görseli cihaz içi ML Kit tarafından `< 50 ms` içinde reddedilir (`Geçersiz görüntü algılandı — sunucuya veri gönderilmedi`, **0 bayt** yükleme). Buz/sarkıt görüntüsü kabul edilir, `720px / %65` sıkıştırılır. | [ ] |
| **3. Waze 2-Kullanıcı Kalkanı & Canlı Senkronizasyon** | 1:40–2:40 | Tel 2 → Tel 1 | Tel 2, Mediko koridorunda (`e_07`) şiddet 5 buzlanma ihbarı gönderir. Önce Tel 1'in rotasını kontrol et (**1 kullanıcı**). Ardından Tel 1'de mevcut ihbara dokunup **"Hâlâ var"** oyu ver (**2 farklı kullanıcı**). Tel 2'nin tekrar oy vererek eşiği geçemediğini doğrula. | Tek ihbarda Tel 1'deki rota **kesinlikle değişmez** (`confirmCount = 1`). Tel 1 onayladığında (`confirmCount = 2`, `verified = true`) rota saniyeler içinde güvenli alternatif koridora (`e_01, e_13, e_14, e_15, e_18`) kayar ve Türkçe TTS **"Dikkat! Önünüzdeki yolda buzlanma bildirildi..."** uyarısını seslendirir. | [ ] |
| **4. Görevli Modu Çözümü & Kampüs Puanı** | 2:40–3:20 | Tel 1 (Öğrenci) & Tel 2 (Görevli) | Öğrenci hesabından `Çözüldü` aksiyonunun kapalı/yetkisiz olduğunu doğrula. Tel 2'de **Görevli Modu**'nu açıp ihbarı **Çözüldü** işaretle. Tel 2 profilinden puan ve rozetleri kontrol et. | İhbar haritadan düşer, Tel 1 rotası tekrar kapalı Mediko koridoruna döner, Türkçe TTS **"Önünüzdeki tehlike kampüs görevlisi tarafından çözüldü..."** der. İhbarı açan kullanıcıya `+30` görevli bonusu işlenir; **Buz Avcısı** ve **Kış Kahramanı (50+ puan)** rozetleri açılır. | [ ] |
| **5. Yemekhane İsraf Önleme, Ring & Uçak Modu** | 3:20–4:00 | Tel 1 | Merkezi Yemekhane kartında günlük menüyü aç, **"Bugün Yemekhaneye Gideceğim"** sayacını artır (tekrar dokunuşta tekil kaldığını doğrula). Ring durağında 10 dk TTL ring bildirimi gör. Son adımda **Uçak Modu** açıp yeni rota hesapla. | Yemekhane sayacı +1 artar ve gün içi tekilleşir. Uçak Modunda uygulama çökmeden çevrimdışı kampüs grafiğini çizer, Dijkstra rota üretir ve Türkçe TTS çalışmaya devam eder. | [ ] |

---

## 2. Uçak Modu (Çevrimdışı) Doğrulama Kontrol Listesi

Her iki test telefonunda Wi-Fi ve mobil veri kapatılarak (**Uçak Modu AÇIK**) aşağıdakiler tek tek doğrulanır:

- [ ] **Çevrimdışı Zemin Çizimi:** Karo indirme başarısız olduğunda harita beyaz/boş kalmaz; `campus_graph_atauni.json` / `campus_graph.json` tabanlı kampüs yol ağı ve düğümler okunaklı biçimde çizilir.
- [ ] **OSM Atıf & User-Agent:** Harita köşesinde OpenStreetMap atfı görünür; ağ açıkken karo istekleri `com.kampusyasam.kampus_yasam` kimliği ile gider, önceden gömülü OSM karosu bulunmaz.
- [ ] **Dijkstra Performansı (`~5 ms`):** 54 düğüm / 79 kenar üzerinde `Sıcak`, `Engelsiz`, `Sıcak + Engelsiz` ve `En Kısa` geçişleri takılmadan (`< 5 ms`) yeniden hesaplanır.
- [ ] **Güvensiz Yol Önermeme Kuralı:** `Engelsiz` açıkken merdivenli veya tehlikeli rampalı tüm alternatifler kapandığında rota çizilmez; kullanıcıya güvenli yol bulunamadığı açıkça söylenir.
- [ ] **Cihaz İçi ML Kit (`~50 ms`):** İnternet yokken canlı kamera çekimi sonrası kahve/selfie reddedilir, buz/kaldırım kabul edilir; ağ hatası/çökme yaşanmaz.
- [ ] **Türkçe TTS Ses Paketi (`tr-TR`):** Android *Ayarlar → Erişilebilirlik → Metin-Konuşma Çıktısı → Google Konuşma Hizmetleri → Ses verilerini yükle → Türkçe (Türkiye)* paketinin çevrimdışı kurulu olduğu doğrulanır. 3 saniye içinde aynı cümle tekrarlanmaz.
- [ ] **Medya & Senkronizasyon Güvenlik Ağı:** Cloudinary veya Firestore erişilemezse `isRemote = false` yerel dosya yoluna ve bellek içi depoya çökmeden düşer.

---

## 3. Release APK Derleme ve İki Telefona Kurulum Komutları

### 3.1 Derleme Öncesi Kalite Kapısı

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

### 3.2 Release APK Oluşturma (`arm64-v8a` ~28–38 MB)

Anahtarlar ve `google-services.json` **asla** git deposuna eklenmez; yalnızca yerel derleme anında `--dart-define` ile verilir:

```powershell
# Çevrimdışı / varsayılan demo derlemesi
flutter build apk --release --split-per-abi

# İsteğe bağlı: Cloudinary + Firestore REST ile canlı senkronizasyonlu derleme
flutter build apk --release --split-per-abi `
  --dart-define=CLOUDINARY_CLOUD_NAME=<cloud_name> `
  --dart-define=CLOUDINARY_UPLOAD_PRESET=<unsigned_preset> `
  --dart-define=FIREBASE_PROJECT_ID=<project_id> `
  --dart-define=FIREBASE_API_KEY=<web_api_key>
```

Beklenen çıktı dosyası:
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (hedef boyut: **~28–38 MB**)
- Eski 32-bit yedek cihaz varsa: `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk`

Boyutu hızlı kontrol etmek için:

```powershell
Get-Item "build/app/outputs/flutter-apk/app-*-release.apk" | Select-Object Name, @{Name='MB';Expression={[math]::Round($_.Length/1MB, 2)}}
```

### 3.3 İki Android Telefona `adb` ile Kurulum

```powershell
# Bağlı cihaz seri numaralarını listele
adb devices

# Telefon 1 (Ana sunum cihazı)
adb -s <TEL1_SERIAL> install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk

# Telefon 2 (Jüri / ikinci kullanıcı cihazı)
adb -s <TEL2_SERIAL> install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

---

## 4. Sahne Öncesi Son 10 Dakika Kontrol Listesi

- [ ] **Demo Sıfırlama (`Demo Reset`):** Her iki telefonda eski test ihbarları `resetDemoReports()` ile temizlendi; harita temiz başlangıç durumunda.
- [ ] **Telefon 1 (Sunucu Cihazı):** Öğrenci demo hesabı aktif, Sunum Modu noktası **Fuat Sezgin Kütüphanesi** hazır, ekran yansıtma (scrcpy / HDMI / projeksiyon) test edildi.
- [ ] **Telefon 2 (Jüri / İkinci Öğrenci):** Farklı kullanıcı kimliği (`demo_ogrenci_2`) ile giriş yapılmış, görevli modu geçişi bir kez test edilip tekrar öğrenci moduna alınmış.
- [ ] **Rahatsız Etme (DND):** Her iki telefonda arama, WhatsApp ve sistem bildirimlerini gizlemek için **Rahatsız Etme Modu AÇIK**.
- [ ] **Ekran Zaman Aşımı:** Her iki cihazda ekran kapanma süresi **en az 5 dakika** (tercihen 10 dk veya *Uyanık Kal* açık).
- [ ] **Medya Sesi %100:** Telefon 1'de medya sesi maksimumda; Türkçe TTS sesinin salonda net duyulduğu test edildi.
- [ ] **Güç ve Bağlantı Yedeği:** Her iki telefon **%100 şarjda**, dolu powerbank + 2 kısa USB-C kablo yanınızda; salon Wi-Fi/Eduroam kopmasına karşı **4.5G kişisel erişim noktası** hazır ve her iki telefonda kayıtlı.
- [ ] **Canlı Kamera Demo Materyalleri:**
  - [ ] **Geçerli Kış Tehlikesi:** Buzlu kaldırım / çatı sarkıtı net basılı görseli veya 3. ekranda tam parlaklıkta test edilmiş fotoğraf (ML Kit kabul oranı doğrulandı).
  - [ ] **Anti-Troll Test Nesnesi:** Masada hazır **kahve bardağı** veya **laptop klavyesi** (ML Kit `< 50 ms` reddi sahne ışığında doğrulandı).
- [ ] **Son Prova:** 4 dakikalık akış kronometre ile kesintisiz 1 kez baştan sona tamamlandı.
