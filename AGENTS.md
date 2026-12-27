# Kampüs Yaşam: ekip kuralları

ATADEV27 projesi: Atatürk Üniversitesi için canlı kampüs haritası (Flutter, Android).
Claude Code, Codex ve Antigravity bu dosyaya uyar. Kullanıcıyla ve arayüzde dil Türkçedir.

## Klasör sahipliği

| Sahip | Klasörler |
|---|---|
| Claude Code | `lib/contracts/`, `lib/core/`, `lib/main.dart`, `lib/app.dart`, `pubspec.yaml`, `android/`, `assets/`, `docs/`, `test/` kökü |
| Codex | `lib/routing/`, `lib/map/`, `test/routing/`, `test/map/` |
| Antigravity | `lib/ui/`, `test/ui/` |
| Kişi 3 | `lib/services/`, `lib/config/`, `test/services/`, `firestore.rules` |

Kendi klasörünün dışını değiştirme. Sözleşme ya da paket değişikliği gerekiyorsa Claude Code'dan iste.
Codex ile Antigravity birbirinin kodunu inceler.

## Git: her değişiklik GitHub'a gider

Depo: https://github.com/Hamza1-6Tiryaki/Kampus_Yasam.git (`main`). **Depo herkese açıktır.**

Tamamlanan her değişiklikten sonra:

1. `dart format lib test`, `flutter analyze` ve `flutter test` temiz olmalı.
2. Yalnızca kendi dosyalarını ekle (`git add <yollar>`; `git add .` kullanma).
3. Kısa, Türkçe bir mesajla commit et.
4. `git pull --rebase origin main`, ardından `git push origin main`.

Claude Code seni git ya da ağ izni olmadan çalıştırdıysa commit ve push yapma; değiştirdiğin
dosyaları bildir, kontrol edip pushlamayı Claude Code yapar.
`git push --force` ve geçmişi değiştirmek yasaktır.
Anahtar, parola, `google-services.json`, imza dosyası ve kişisel veri asla commit edilmez.

## Ürün kuralları

- Rota yalnızca 2 farklı kullanıcının doğruladığı ihbarla değişir (ihbarı açan dahil). Demoda da eşik düşürülmez.
- "Sıcak" ve "Engelsiz" aynı anda açılabilen iki ayrı seçenektir. Uygun yol yoksa bunu söyle, güvensiz yol önerme.
- OSM karoları önceden indirilmez ve pakete gömülmez. Çevrimdışı zemin `campus_graph_atauni.json`'dan çizilir.
- Haritada OpenStreetMap atfı görünür, `userAgentPackageName` `com.kampusyasam.kampus_yasam` olur.
- Örnek veriler gerçekmiş gibi gösterilmez.
