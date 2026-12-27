import 'dart:io';
import 'dart:math';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';

import '../../config/app_config.dart';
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

/// Cihazın konumu. İzin yoksa ya da konum kapalıysa akış hata verir; uydurma
/// bir konum göstermez.
class GpsLocationSource implements LocationSource {
  const GpsLocationSource();

  @override
  Stream<LatLng> watchPosition() async* {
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
    yield* Geolocator.getPositionStream(
      locationSettings: const LocationSettings(distanceFilter: 5),
    ).map((p) => LatLng(p.latitude, p.longitude));
  }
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
    await _tts.setLanguage(language);
    await _tts.setSpeechRate(speechRate);
    await _tts.setPitch(pitch);
    await _tts.setVolume(volume);
  }

  @override
  Future<void> speak(String text) => _tts.speak(text);

  @override
  Future<void> stop() => _tts.stop();
}

/// Yalnızca kamera; galeriden seçim yoktur.
Future<String?> captureLivePhoto() async {
  final photo = await ImagePicker().pickImage(
    source: ImageSource.camera,
    maxWidth: AppConfig.maxPhotoDimensionPx.toDouble(),
    maxHeight: AppConfig.maxPhotoDimensionPx.toDouble(),
    imageQuality: AppConfig.photoCompressQuality,
  );
  return photo?.path;
}

Future<List<DetectedImageLabel>> labelImageOnDevice(String path) async {
  final labeler = ImageLabeler(
    options: ImageLabelerOptions(
      confidenceThreshold: AppConfig.mlConfidenceThreshold,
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
