import 'dart:io';
import 'dart:math';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';

import '../../contracts/contracts.dart';
import '../../services/services.dart';

/// Kuruluma özgü rastgele kimlik. İki telefonun ayrı kullanıcı sayılması ve
/// uygulamayı yeniden açanın ikinci kez oy verememesi için saklanır.
Future<String> loadInstallId() async {
  final dir = await getApplicationSupportDirectory();
  final file = File('${dir.path}/kurulum_kimligi');
  if (await file.exists()) {
    final saved = (await file.readAsString()).trim();
    if (saved.isNotEmpty) return saved;
  }
  final random = Random.secure();
  final id = [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  await file.writeAsString(id, flush: true);
  return id;
}

const _lastPositionMaxAge = Duration(minutes: 10);

/// Cihazın konumu. İzin yoksa ya da konum kapalıysa akış hata verir.
Stream<LatLng> gpsPositions() async* {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const LocationServiceDisabledException();
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    throw const PermissionDeniedException('Konum izni verilmedi.');
  }
  // Bina içinde ilk ölçüm uzun sürebilir; yakın zamandaki konumla başla.
  final last = await Geolocator.getLastKnownPosition();
  if (last != null &&
      DateTime.now().difference(last.timestamp) < _lastPositionMaxAge) {
    yield LatLng(last.latitude, last.longitude);
  }
  yield* Geolocator.getPositionStream(
    locationSettings: const LocationSettings(distanceFilter: 5),
  ).map((p) => LatLng(p.latitude, p.longitude));
}

/// Okuma bitene kadar bekler; böylece "Durdur" düğmesi doğru görünür.
class FlutterTtsBackend implements TtsBackend {
  final _tts = FlutterTts();

  @override
  Future<void> configure({
    required String language,
    required double speechRate,
    required double pitch,
    required double volume,
  }) async {
    await _tts.awaitSpeakCompletion(true);
    await _selectEngineFor(language);
    await _tts.setLanguage(language);
    await _tts.setSpeechRate(speechRate);
    await _tts.setPitch(pitch);
    await _tts.setVolume(volume);
  }

  /// Telefonun seçili ses motoru [language] dilini bilmiyorsa (ör. Samsung'un
  /// motorunda Türkçe yok) bilen başka bir motora geçer. Hiçbiri bilmiyorsa
  /// seçili motora döner.
  Future<void> _selectEngineFor(String language) async {
    if (await _tts.isLanguageAvailable(language) == true) return;
    final Object? selected = await _tts.getDefaultEngine;
    final engines = (await _tts.getEngines as List<Object?>? ?? const [])
        .whereType<String>();
    for (final engine in engines.where((e) => e != selected)) {
      if (await _tryEngine(engine) &&
          await _tts.isLanguageAvailable(language) == true) {
        return;
      }
    }
    if (selected is String) await _tryEngine(selected);
  }

  Future<bool> _tryEngine(String engine) async {
    try {
      await _tts.setEngine(engine).timeout(const Duration(seconds: 5));
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> speak(String text) => _tts.speak(text);

  @override
  Future<void> stop() => _tts.stop();
}

/// İhbar fotoğrafı: yalnızca kamera, galeriden seçim yoktur.
Future<String?> captureLivePhoto() async =>
    (await ImagePicker().pickImage(source: ImageSource.camera))?.path;

/// Etkinlik afişi için galeriden tek görsel.
Future<String?> pickGalleryImage() async =>
    (await ImagePicker().pickImage(source: ImageSource.gallery))?.path;

Future<String> compressPhoto(
  String inputPath, {
  required int maxDimensionPx,
  required int quality,
}) async {
  final output = await FlutterImageCompress.compressAndGetFile(
    inputPath,
    '$inputPath.kucuk.jpg',
    minWidth: maxDimensionPx,
    minHeight: maxDimensionPx,
    quality: quality,
  );
  return output?.path ?? inputPath;
}

/// Ön filtreden geçen fotoğrafı küçültür; Cloudinary ayarlıysa yükler ve
/// bağlantısını, değilse telefondaki dosyayı verir.
class UploadingPhotoCapture implements PhotoCapture {
  const UploadingPhotoCapture(this._capture, this._media);

  final PhotoCapture _capture;
  final MediaService _media;

  @override
  Future<PhotoResult> captureAndCheck() async {
    final result = await _capture.captureAndCheck();
    final path = result.path;
    if (result.check != PhotoCheck.accepted || path == null) return result;
    final upload = await _media.uploadPhoto(path);
    return PhotoResult(
      result.check,
      path: upload.urlOrLocalPath,
      labels: result.labels,
      seen: result.seen,
    );
  }
}

Future<List<DetectedImageLabel>> labelImageOnDevice(String path) async {
  final labeler = ImageLabeler(
    options: ImageLabelerOptions(
      // Kararı MlLabelFilter verir; zayıf etiketler yalnızca gösterilir.
      confidenceThreshold: 0.3,
    ),
  );
  try {
    final labels = await labeler.processImage(InputImage.fromFilePath(path));
    return [
      for (final l in labels)
        DetectedImageLabel(label: l.label, confidence: l.confidence),
    ];
  } finally {
    await labeler.close();
  }
}
