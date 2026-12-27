# Kişi 3 Paket, Android İzni ve Provider Bağlama İsteği (Claude Code İçin)

> **Güncelleme (27.12.2026):** Ekip Firebase yerine Supabase kullanıyor. Bu dosyadaki Firebase adımları geçersizdir;
> güncel kurulum için [SOZLESME.md](SOZLESME.md) içindeki Supabase bölümüne bak.

`AGENTS.md` klasör sahipliği gereği `pubspec.yaml`, `lib/core/providers.dart` ve `android/app/src/main/AndroidManifest.xml` dosyaları yalnızca **Claude Code** tarafından güncellenir. Kişi 3 servisleri şu an sıfır ek paket bağımlılığıyla (`dart:*`, `flutter`, `latlong2`) derlenir ve çalışır; yerel kamera, cihaz içi ML Kit, Türkçe TTS, gerçek GPS ve isteğe bağlı Firebase senkronizasyonunu açmak için aşağıdaki değişiklikler yeterlidir.

---

## 1. `pubspec.yaml` Bağımlılıkları

`dependencies:` altına eklenecek yerel cihaz paketleri:

```yaml
dependencies:
  # Mevcut: flutter, flutter_map, flutter_riverpod, latlong2

  # Canlı kamera, cihaz içi ML Kit ön filtresi ve görsel sıkıştırma
  image_picker: ^1.1.2
  google_mlkit_image_labeling: ^0.13.0
  flutter_image_compress: ^2.4.0

  # Türkçe sesli yönlendirme (TTS) ve canlı GPS
  flutter_tts: ^4.2.0
  geolocator: ^13.0.2

  # İsteğe bağlı: Canlı Firestore & anonim/görevli oturum açılacaksa
  firebase_core: ^3.12.1
  cloud_firestore: ^5.6.5
  firebase_auth: ^5.5.1
```

---

## 2. `android/app/src/main/AndroidManifest.xml` İzinleri ve Android 11+ `<queries>`

Mevcut `INTERNET` izninin hemen yanına kamera ve konum izinleri, mevcut `<queries>` bloğunun içine de Android 11+ (API 30+) Türkçe TTS servisi sorgusu eklenmelidir:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.CAMERA"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>

    <!-- ... mevcut <application> bloğu ... -->

    <queries>
        <intent>
            <action android:name="android.intent.action.PROCESS_TEXT"/>
            <data android:mimeType="text/plain"/>
        </intent>
        <!-- Android 11+ cihazlarda flutter_tts motorunu bulmak için zorunlu -->
        <intent>
            <action android:name="android.intent.action.TTS_SERVICE"/>
        </intent>
    </queries>
</manifest>
```

---

## 3. `lib/core/providers.dart` ve Kampüs Grafiği Bağlantısı

`lib/services/services.dart` içindeki gerçek Kişi 3 uygulamalarını `Fake*` sağlayıcılarının yerine bağlamak için `lib/core/providers.dart` güncellemesi:

```dart
import '../config/app_config.dart';
import '../services/services.dart';

final sessionProvider = Provider<SessionService>((ref) => SessionServiceImpl());

final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => CampusReportRepository(session: ref.watch(sessionProvider)),
);

final placeRepositoryProvider = Provider<PlaceRepository>(
  (ref) => CampusPlaceRepository(),
);

final photoCaptureProvider = Provider<PhotoCapture>(
  (ref) => MlPhotoCapture(
    captureLivePhoto: () async => null, // image_picker: ImageSource.camera ile bağlanır
    labelImage: (path) async => const [], // google_mlkit_image_labeling ile bağlanır
  ),
);

final voiceGuideProvider = Provider<VoiceGuide>((ref) => TurkishVoiceGuide());

final locationSourceProvider = Provider<LocationSource>((ref) {
  final source = CampusLocationSource();
  ref.onDispose(source.dispose);
  return source;
});
```

Gerçek 54 düğümlü OSM kampüs grafiğini etkinleştirmek için:
- `assets/data/campus_graph_atauni.json` içeriğini `assets/data/campus_graph.json` üzerine kopyalayın **veya** `campusGraphProvider` içindeki `rootBundle.loadString(...)` yolunu `AppConfig.campusGraphAsset` olarak güncelleyin.
- `geolocator` eklendikten sonra `CampusLocationSource(realGpsStream: Geolocator.getPositionStream(...).map((p) => LatLng(p.latitude, p.longitude)))` ile gerçek GPS akışı doğrudan bağlanır; Sunum Modu (`setSimulatedWaypoint`) kapalı alanda tek dokunuşla GPS'i geçersiz kılar.

---

## 4. Gizli Anahtar ve Güvenlik Kuralı (`AGENTS.md`)

> **ÖNEMLİ:** Depo herkese açıktır (`Hamza1-6Tiryaki/Kampus_Yasam`).
> - `android/app/google-services.json`, imza dosyaları, API anahtarları ve kişisel veriler **asla** Git'e commit edilmez (ekip içinde yerel olarak paylaşılır ve `.gitignore` ile korunur).
> - Cloudinary unsigned upload yapılandırması kaynak koda yazılmaz; yalnızca derleme/çalıştırma anında `--dart-define` ile verilir:
>
> ```bash
> flutter run \
>   --dart-define=CLOUDINARY_CLOUD_NAME=<cloud_name> \
>   --dart-define=CLOUDINARY_UPLOAD_PRESET=<unsigned_preset>
> ```
