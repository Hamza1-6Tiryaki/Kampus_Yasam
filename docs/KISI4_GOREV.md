# Kişi 4 görevi: veri, sunum ve prova

Bu dosya Kişi 4'ün yapay zekâ asistanına verilir. Uygulamanın 27.12.2026 akşamındaki gerçek durumuna göre yazıldı.

## Kurallar

- Önce `git pull` yap, `AGENTS.md` ve `docs/SOZLESME.md` dosyalarını oku.
- `feat/kisi4-sunum` dalında çalış, bitince PR aç. `main`'e doğrudan pushlama.
- Yalnızca `docs/` ve `sunum/` klasörlerine yaz. `lib/`, `test/`, `supabase/`, `android/`, `pubspec.yaml` dosyalarına dokunma.
- `assets/data/` içindeki merdiven, rampa ve mesafe bilgilerini yalnızca bir insan yerinde doğruladıysa değiştir.
- Sayı, kaynak, ekran görüntüsü, yorum ya da ölçüm uydurma. Bilmediğin yere `[DOĞRULANACAK]` yaz.
- Depo herkese açık: anahtar, e-posta adresi, öğrenci bilgisi ve `kullanicilar` tablosunun görüntüsü eklenmez.

## Uygulamanın doğru bilgileri

| Konu | Doğrusu |
|---|---|
| Harita | OpenStreetMap; 54 nokta, 79 yol, 7 merdivenli yol, 37 mekân |
| Demo rotası | Merkezi Yemekhane → Fuat Sezgin, **Sıcak + Engelsiz** açık: **455 m** |
| Buz noktası | Edebiyat Fakültesi ile Mediko–Edebiyat Kapalı Yürüyüş Koridoru arası (`e_07`) |
| Buz onaylanınca | Yol baştan sona değişir: **571 m**, "116 m daha uzun" |
| Telefon 1 | Samsung A71: öğrenci, ekrana yansıtılan telefon |
| Telefon 2 | OPPO A3: buzu bildirir, sonra görevli olur |
| Sunucu | Supabase. Ücretsiz katmanda çalışıyor |
| Giriş | Üniversite e-postası yazılır; şifre ve doğrulama yok |
| Oy | Kişi (e-posta) başına tek oy; rota 2 farklı kişiyle değişir |
| Ekrandaki uyarı | "Dikkat! Yolunda buzlanma var. Rota değiştirildi, 116 m daha uzun." Ses de bunu okur |
| APK | 31,7 MB (arm64) |
| Testler | 117 uygulama, 15 veritabanı kuralı testi |

İki gerçek telefonda denenenler: canlı ihbar, ikinci onay, rota kayması, görevli çözümü, çift oy engeli, Türkçe ses.

## Görev 1: `docs/pitch_deck.md` düzelt

Aşağıdakiler uygulamayla uyuşmuyor. Hepsini bütün bölümlerde (sahne akışı, slaytlar, soru-cevap, video) düzelt:

1. **Puan ve rozetler** ekranda yok. `+20`, `+30 puan`, Buz Avcısı, Kampüs Rehberi, Kış Kahramanı ifadelerini çıkar.
2. **"Yemekhaneye gideceğim" sayacı** ekranda yok, çıkar.
3. **Demo rotası** yukarıdaki tabloya göre yazılsın. Fuat Sezgin → Garaj, 557 m ve 615 m anlatımı kalksın.
4. **Sesli cümleler** uydurma. Yalnızca tablodaki uyarı cümlesini kullan; "görevli tarafından çözüldü" anonsu yok.
5. **"~50 ms", "~5 ms", "%99 daha az yük"** telefonda ölçülmedi. Çıkar ya da "tahmini" de.
6. **ML Kit buzu tanımıyor.** Modelde kar etiketi yok; karlı yolu "Sky, Beach, Sand" olarak görüyor. Doğru anlatım: "Alakasız fotoğrafları (yüz, yiyecek, ekran) telefonda eliyor; tehlikeyi ikinci kişinin onayı doğruluyor."
7. **"%95 dolu, priz yok, gürültülü"** gibi canlı durumlar ve hazır yorumlar örnektir. Uygulama eski durumu canlı göstermez, "Tahmini" yazar. Sahnede canlı durum gösterilecekse önce telefondan bildirilmeli.
8. **E-posta doğrulanmıyor.** "Kimlik doğrulama" yerine "üniversite e-postası biçimi ve kişi başına tek oy denetleniyor; gerçek kullanımda e-posta onayı eklenecek" de.
9. **"Sıfır kişisel veri çıkışı"** yanlış: e-posta, ihbar konumu ve fotoğraf sunucuya gidebilir. Doğrusu: "Reddedilen fotoğraf telefondan çıkmaz."
10. **Çevrimdışı:** Rota, sade harita ve ses çalışır; telefonlar arası senkron çalışmaz. "%100 çevrimdışı" deme.
11. **"13 mekân"** → 37. **Cloudinary** ifadelerini Supabase olarak düzelt.
12. Claude Code, Codex ve Antigravity kullanıldığı açıkça yazılı kalsın.

2,6★, 336 yorum, 19/100, 564 şikâyet, 600 kişi, 70 bin öğrenci gibi dış verilerin yanına kaynak ve bakılma tarihi ekle; doğrulayamadığını `[DOĞRULANACAK]` işaretle.

## Görev 2: Slayt dosyası

`sunum/Kampus_Yasam_Sunum.pptx` üret. 16:9, 8 slayt, düzeltilmiş `pitch_deck.md`'ye uygun:

1. Kapak 2. Sorun 3. Çözüm 4. Canlı demo adımları 5. Rota nasıl hesaplanıyor 6. Güven ve gizlilik 7. Yapay zekâ beyanı 8. Kapanış

- Slayt başına en çok 3 kısa madde, en küçük yazı 24 punto. Uygulamanın renkleri: `#0B4F7A` mavi, `#B91C1C` tehlike, `#F3F7FA` zemin, `#0E1B2A` yazı.
- Konuşma metni slayta değil, konuşmacı notlarına yazılsın; toplam 4 dakikayı aşmasın.
- Ekran görüntüsü gereken yere "Buraya: …" yazan kutu koy, sahte görüntü üretme.
- Türkçe karakterleri ve taşmayı slaytları görüntüye çevirip kontrol et.

## Görev 3: `docs/qa_checklist.md` güncelle

- Sahneleri yeni demo rotasına göre yaz; puan, rozet, yemekhane sayacı ve "Tek-Tık Demo Giriş" maddelerini çıkar.
- `resetDemoReports()` canlı ihbarları silmez. Doğrusu: eski ihbarları görevli telefon "Tuzlandı / Çözüldü" ile kapatır.
- Sahne öncesi listeye ekle: iki telefonda farklı e-posta; konum ve rota seçili; OPPO'da Görevli rolü; uygulama kapatılmayacak (seçimler sıfırlanır); OPPO'da çıkış yapılmayacak (yetki kaybolur); buz fotoğrafı "İhbar göndermeden dene" ile denenmiş; yedek hotspot.
- Yalnızca insanın gerçekten denediği maddeyi işaretle.

## Görev 4: Saha formu

`docs/saha_formu.md` oluştur: yazdırılabilir tablo. `assets/data/campus_graph.json` içindeki 7 merdivenli yol ile `e_05`–`e_09` demo yolları için: yol adı, merdiven var mı, rampa var mı, kapalı mı, tekerlekli sandalye geçer mi, not, kontrol eden, tarih.

## Görev 5: Yedek video ve prova

- `pitch_deck.md` içindeki 60 saniyelik video planını yeni akışa göre yaz.
- `docs/prova_plani.md` oluştur: 4 dakikalık akış; kim, kaçıncı saniyede, neye basacak, ne söyleyecek. Ayrıca fotoğraf reddedilirse, internet kesilirse ve ses çıkmazsa ne yapılacağı.

## İnsanın yapacakları

Kampüste merdiven ve rampaları gezip formu doldurmak, videoyu çekmek, dış verilerin ekran görüntülerini almak, en az 3 kez süre tutarak prova yapmak. Bunları yapılmış gibi yazma.

## Bitince

Kısa Türkçe rapor ver: değişen dosyalar, `[DOĞRULANACAK]` kalanlar, insana kalan işler.
