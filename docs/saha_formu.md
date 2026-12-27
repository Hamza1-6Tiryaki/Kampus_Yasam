# Kampüs Yaşam — Yazdırılabilir Saha Doğrulama Formu

> **Amaç:** `assets/data/campus_graph.json` (OpenStreetMap kaydı) içindeki **7 merdivenli yol** ile **Merkezi Yemekhane ↔ Prof. Dr. Fuat Sezgin Merkez Kütüphanesi** demo güzergâhındaki **`e_05`–`e_09`** yollarının kampüste yerinde doğrulanması.  
> **Durum:** `[DOĞRULANACAK]` — Bu form henüz sahada doldurulmamıştır; yerinde kontrol bir insan tarafından yapılacaktır.  
> **Veri Kuralı (`docs/KISI4_GOREV.md` & `docs/SOZLESME.md`):** `assets/data/campus_graph.json` içindeki merdiven (`stairs`), rampa (`ramp`), açıklık (`exposure`) ve mesafe (`meters`) değerleri **yalnızca bir insan yerinde doğruladıktan sonra** güncellenir. Değişiklik yapılırsa `test/campus_data_test.dart` ve `test/real_campus_test.dart` testleri çalıştırılır.  
> **Yazdırma Önerisi:** A4 **Yatay (Landscape)** çıktı alın. Her kutucuğu yerinde gözlemle işaretleyin.

---

## Form Başlık Bilgisi

| Alan | Doldurulacak Yer |
|---|---|
| **Saha Ekibi / Kontrol Eden(ler)** | |
| **Kontrol Tarihi & Hava / Zemin Durumu** | |
| **Kampüs Bölgesi** | Atatürk Üniversitesi Erzurum Merkez Yerleşkesi |

---

## Bölüm A — 7 Merdivenli Yol (`campus_graph.json` içinde `stairs: true`)

*Aşağıdaki 7 yol mevcut grafikte merdivenli (`stairs: true`, `ramp: false`) olarak kayıtlıdır; Engelsiz modda kapalı tutulur. Yerinde kontrol edip işaretleyin:*

| Yol Kodu & Yol Adı *(Mevcut Kayıt)* | Merdiven var mı? | Rampa var mı? | Kapalı mı? | Tekerlekli sandalye geçer mi? | Not | Kontrol eden | Tarih |
|---|---|---|---|---|---|---|---|
| **`e_02`** — Kütüphane Güney Meydan Kavşağı ↔ İktisadi ve İdari Bilimler Fakültesi *(94,7 m · `exposure: 0,80`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_03`** — İktisadi ve İdari Bilimler Fakültesi ↔ İİBF–Garaj Açık Meydan Merdivenleri *(121,9 m · `exposure: 0,80`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_04`** — İİBF–Garaj Açık Meydan Merdivenleri ↔ Garaj / Atatürk Üniversitesi Çalışma Salonu *(123,3 m · `exposure: 0,80`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_20`** — Prof. Dr. Fuat Sezgin Merkez Kütüphanesi ↔ Mühendislik Fakültesi *(187,7 m · `exposure: 0,90`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_26`** — KYK Kız/Erkek Yurtları Bölgesi ↔ KYK–Mediko Açık Yokuş Merdiveni *(135,9 m · `exposure: 0,85`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_27`** — KYK–Mediko Açık Yokuş Merdiveni ↔ KYK İl Müdürlüğü *(116,2 m · `exposure: 0,85`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_28`** — KYK İl Müdürlüğü ↔ İİBF–Garaj Açık Meydan Merdivenleri *(292,0 m · `exposure: 0,85`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |

---

## Bölüm B — Demo Güzergâhı Yolları (`e_05`–`e_09`, Toplam 454,9 m ≈ 455 m)

*Merkezi Yemekhane ↔ Prof. Dr. Fuat Sezgin Merkez Kütüphanesi (Sıcak + Engelsiz) ana demo güzergâhıdır. Mevcut grafikte tamamı `stairs: false`, `ramp: true`, `exposure: 0,05` kayıtlıdır. Özellikle **`e_07`** (canlı buzlanma ihbarı yolu) ve kapı/rampa geçişleri yerinde doğrulanmalıdır:*

| Yol Kodu & Yol Adı *(Mevcut Kayıt)* | Merdiven var mı? | Rampa var mı? | Kapalı mı? | Tekerlekli sandalye geçer mi? | Not | Kontrol eden | Tarih |
|---|---|---|---|---|---|---|---|
| **`e_05`** — Prof. Dr. Fuat Sezgin Merkez Kütüphanesi ↔ DOA Geri Dönüşüm Makinesi (Kütüphane Önü) *(32,6 m · `exposure: 0,05`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_06`** — DOA Geri Dönüşüm Makinesi (Kütüphane Önü) ↔ Edebiyat Fakültesi *(191,8 m · `exposure: 0,05`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_07`** *(Buz demo yolu)* — Edebiyat Fakültesi ↔ Mediko–Edebiyat Kapalı Yürüyüş Koridoru *(111,2 m · `exposure: 0,05`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_08`** — Mediko–Edebiyat Kapalı Yürüyüş Koridoru ↔ DOA Geri Dönüşüm Makinesi (Yemekhane Önü) *(91,9 m · `exposure: 0,05`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_09`** — DOA Geri Dönüşüm Makinesi (Yemekhane Önü) ↔ Merkezi Yemekhane (Mediko Sosyal) *(27,4 m · `exposure: 0,05`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |

---

## Ek Bölüm C *(İsteğe Bağlı)* — `e_07` Kapanınca Açılan 571 m Alternatif Rota Yolları

*`e_07` üzerinde 2 kişi onaylı buzlanma varken Sıcak + Engelsiz alternatif rota (`570,7 m ≈ 571 m`) aşağıdaki 6 yoldan geçer. Sahadayken zaman kalırsa bu geçitlerin de engelsizliğini teyit edin:*

| Yol Kodu & Yol Adı *(Mevcut Kayıt)* | Merdiven var mı? | Rampa var mı? | Kapalı mı? | Tekerlekli sandalye geçer mi? | Not | Kontrol eden | Tarih |
|---|---|---|---|---|---|---|---|
| **`e_32`** — Kampüs Ring Durağı (Yemekhane / Mediko) ↔ Merkezi Yemekhane (Mediko Sosyal) *(35,8 m · `exposure: 0,05`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_33`** — Kampüs Ring Durağı (Yemekhane / Mediko) ↔ Kampüs Kafe *(60,7 m · `exposure: 0,05`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_39`** — Kampüs Kafe ↔ Bilgisayar Bilimleri Araştırma ve Uygulama Merkezi *(131,0 m · `exposure: 0,25`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_41`** — Bilgisayar Bilimleri Araştırma ve Uygulama Merkezi ↔ Rektörlük–İlahiyat Bulvar Kavşağı *(167,0 m · `exposure: 0,05`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_43`** — Rektörlük–İlahiyat Bulvar Kavşağı ↔ Kampüs Ring Durağı (Kütüphane Önü) *(126,3 m · `exposure: 0,05`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |
| **`e_44`** — Kampüs Ring Durağı (Kütüphane Önü) ↔ Prof. Dr. Fuat Sezgin Merkez Kütüphanesi *(49,9 m · `exposure: 0,05`)* | ☐ Evet<br>☐ Hayır | ☐ Evet<br>☐ Hayır | ☐ Kapalı<br>☐ Yarı<br>☐ Açık | ☐ Evet<br>☐ Hayır | | | |

---

## Saha Kontrol Notları

1. **Rampa değerlendirmesi:** Yalnızca rampa olması yetmez; kar/buz temizliği, eğim ve kapı eşiği nedeniyle tekerlekli sandalyenin güvenle geçip geçemeyeceğini ayrıca *"Tekerlekli sandalye geçer mi?"* sütununda işaretleyin.
2. **Kapalılık (`exposure`) karşılığı:**
   - **Kapalı:** Tamamen kapalı tünel / koridor / bina içi geçit (`~0,05–0,20`).
   - **Yarı:** Sundurma / saçak altı veya kısmen rüzgârdan korunaklı geçit (`~0,25–0,55`).
   - **Açık:** Üstü açık meydan, yokuş veya bulvar (`~0,65–1,00`).
3. **Veri güncelleme adımı:** Form doldurulduktan sonra mevcut kayıttan farklı çıkan satırlar ekibe iletilir; `assets/data/campus_graph.json` güncellenir (sözleşme gereği demo başlangıç–hedef arasında **en az iki ayrı yol** ve ikinci yolun merdivensiz olması kuralı korunur).
