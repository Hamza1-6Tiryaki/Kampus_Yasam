import 'dart:math' as math;

import '../config/app_config.dart';
import '../contracts/contracts.dart';

/// Cihaz içi ML Kit sınıflandırıcısından dönen tekil görüntü etiketi.
class DetectedImageLabel {
  const DetectedImageLabel({required this.label, required this.confidence});

  final String label;
  final double confidence;
}

/// Cihaz içi ML ön filtre değerlendirmesinin ayrıntılı sonucu.
class MlClassificationOutcome {
  const MlClassificationOutcome({
    required this.check,
    required this.matchedLabels,
    required this.inferenceMs,
    this.rejectionReason,
  });

  final PhotoCheck check;
  final List<String> matchedLabels;
  final int inferenceMs;
  final String? rejectionReason;

  /// Arayüz bildirimlerinde (toast/snackbar) gösterilebilecek Türkçe özet.
  String get statusMessage {
    switch (check) {
      case PhotoCheck.accepted:
        return "$inferenceMs ms'de cihaz içi doğrulandı";
      case PhotoCheck.rejected:
        return rejectionReason ?? MlLabelFilter.invalidImageReason;
      case PhotoCheck.cancelled:
        return 'Fotoğraf çekimi iptal edildi.';
    }
  }
}

/// Saf Dart, yüzde yüz birim test edilebilir cihaz içi ML etiket filtresi.
///
/// Selfie, kahve/masaüstü veya alakasız iç mekân görsellerini daha sunucuya
/// tek bayt gönderilmeden reddeder; kampüs, kış ve tehlike ortamlarını kabul
/// eder.
class MlLabelFilter {
  const MlLabelFilter._();

  static const String invalidImageReason =
      'Geçersiz görüntü algılandı — sunucuya veri gönderilmedi.';

  static const String unrecognizedImageReason =
      'Görüntüde kampüs veya tehlike unsuru algılanamadı — sunucuya veri gönderilmedi.';

  static const Set<String> blocklistLabels = {
    'selfie',
    'face',
    'smile',
    'person',
    'portrait',
    'food',
    'drink',
    'coffee',
    'cup',
    'mug',
    'laptop',
    'keyboard',
    'computer',
    'monitor',
    'screen',
    'television',
    'phone',
    'cat',
    'dog',
    'pet',
    'toy',
    'cartoon',
    'screenshot',
    'book',
    'pen',
    'desk',
  };

  static const Set<String> allowlistLabels = {
    'ice',
    'snow',
    'icicle',
    'frost',
    'winter',
    'freezing',
    'slush',
    'glacier',
    'road',
    'sidewalk',
    'walkway',
    'asphalt',
    'pavement',
    'stairs',
    'staircase',
    'ramp',
    'roof',
    'building',
    'architecture',
    'outdoor',
    'street',
    'path',
    'ground',
    'concrete',
    'machine',
    'vending',
    'bus',
    'vehicle',
    'transit',
    'wall',
    'ceiling',
    'water',
    'puddle',
  };

  /// Arka planda bir yaya (`person`) görünse bile güçlü kış/dış mekân tehlike
  /// etiketlerinin geçerli görüntüyü kurtarmasını sağlayan çekirdek küme.
  static const Set<String> strongHazardLabels = {
    'ice',
    'snow',
    'icicle',
    'frost',
    'winter',
    'freezing',
    'slush',
    'glacier',
    'road',
    'sidewalk',
    'walkway',
    'asphalt',
    'pavement',
    'stairs',
    'staircase',
    'ramp',
    'roof',
    'puddle',
  };

  static final RegExp _tokenSeparator = RegExp(r'[^a-z0-9]+');

  static bool _matchesAny(String rawLabel, Set<String> keywords) {
    final normalized = rawLabel.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    if (keywords.contains(normalized)) return true;

    for (final token in normalized.split(_tokenSeparator)) {
      if (token.isNotEmpty && keywords.contains(token)) {
        return true;
      }
    }
    return false;
  }

  /// Etiket listesini [confidenceThreshold] eşiğine göre değerlendirir.
  static MlClassificationOutcome evaluate(
    List<DetectedImageLabel> labels, {
    double confidenceThreshold = AppConfig.mlConfidenceThreshold,
    int inferenceMs = 0,
  }) {
    final safeInferenceMs = inferenceMs < 0 ? 0 : inferenceMs;

    final sorted =
        labels
            .where(
              (item) =>
                  item.label.trim().isNotEmpty &&
                  item.confidence >= confidenceThreshold,
            )
            .toList()
          ..sort((a, b) => b.confidence.compareTo(a.confidence));

    if (sorted.isEmpty) {
      return MlClassificationOutcome(
        check: PhotoCheck.rejected,
        matchedLabels: const [],
        inferenceMs: safeInferenceMs,
        rejectionReason: unrecognizedImageReason,
      );
    }

    final blocked = <DetectedImageLabel>[];
    final allowed = <DetectedImageLabel>[];
    double maxStrongHazardConfidence = 0;

    for (final item in sorted) {
      final isAllowed = _matchesAny(item.label, allowlistLabels);
      final isBlocked = _matchesAny(item.label, blocklistLabels);

      if (isAllowed) {
        allowed.add(item);
        if (_matchesAny(item.label, strongHazardLabels) &&
            item.confidence > maxStrongHazardConfidence) {
          maxStrongHazardConfidence = item.confidence;
        }
      }

      if (isBlocked) {
        blocked.add(item);
      }
    }

    if (blocked.isNotEmpty) {
      final maxBlockedConfidence = blocked.first.confidence;
      final strongOverrideFloor = math.max(confidenceThreshold, 0.70);
      final overriddenByStrongHazard =
          maxStrongHazardConfidence >= strongOverrideFloor &&
          maxStrongHazardConfidence >= maxBlockedConfidence;

      if (!overriddenByStrongHazard) {
        return MlClassificationOutcome(
          check: PhotoCheck.rejected,
          matchedLabels: _uniqueLabelNames(blocked),
          inferenceMs: safeInferenceMs,
          rejectionReason: invalidImageReason,
        );
      }
    }

    if (allowed.isNotEmpty) {
      return MlClassificationOutcome(
        check: PhotoCheck.accepted,
        matchedLabels: _uniqueLabelNames(allowed),
        inferenceMs: safeInferenceMs,
      );
    }

    return MlClassificationOutcome(
      check: PhotoCheck.rejected,
      matchedLabels: _uniqueLabelNames(sorted),
      inferenceMs: safeInferenceMs,
      rejectionReason: unrecognizedImageReason,
    );
  }

  static List<String> _uniqueLabelNames(List<DetectedImageLabel> items) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in items) {
      final trimmed = item.label.trim();
      final key = trimmed.toLowerCase();
      if (trimmed.isNotEmpty && seen.add(key)) {
        result.add(trimmed);
      }
    }
    return List.unmodifiable(result);
  }
}

/// Yalnızca canlı kamera yakalaması yapan yerel delegasyon (galeri yasaktır).
/// Kullanıcı çekimi iptal ederse `null` döner.
typedef LiveCameraCaptureFn = Future<String?> Function();

/// Yerel görsel dosyasını cihaz içi ML Kit ile etiketleyen delegasyon.
typedef OnDeviceImageLabelerFn =
    Future<List<DetectedImageLabel>> Function(String imagePath);

/// Canlı kamera çekimi + cihaz içi ML Kit ön filtresi uygulayan [PhotoCapture].
///
/// Reddedilen hiçbir fotoğraf sunucuya gönderilmez (0 bayt ağ trafiği).
class MlPhotoCapture implements PhotoCapture {
  MlPhotoCapture({
    required LiveCameraCaptureFn captureLivePhoto,
    required OnDeviceImageLabelerFn labelImage,
    this.confidenceThreshold = AppConfig.mlConfidenceThreshold,
  }) : _captureLivePhoto = captureLivePhoto,
       _labelImage = labelImage;

  final LiveCameraCaptureFn _captureLivePhoto;
  final OnDeviceImageLabelerFn _labelImage;
  final double confidenceThreshold;

  int? _lastInferenceMs;
  MlClassificationOutcome? _lastOutcome;

  /// Son cihaz içi ML çıkarım süresi (milisaniye).
  int? get lastInferenceMs => _lastInferenceMs;

  /// Arayüz bildirimleri için son sınıflandırma sonucu.
  MlClassificationOutcome? get lastOutcome => _lastOutcome;

  @override
  Future<PhotoResult> captureAndCheck() async {
    final imagePath = await _captureLivePhoto();
    if (imagePath == null || imagePath.trim().isEmpty) {
      _lastInferenceMs = null;
      _lastOutcome = const MlClassificationOutcome(
        check: PhotoCheck.cancelled,
        matchedLabels: [],
        inferenceMs: 0,
      );
      return const PhotoResult(PhotoCheck.cancelled);
    }

    final stopwatch = Stopwatch()..start();
    final detectedLabels = await _labelImage(imagePath);
    stopwatch.stop();

    final elapsedMs = stopwatch.elapsedMilliseconds;
    final outcome = MlLabelFilter.evaluate(
      detectedLabels,
      confidenceThreshold: confidenceThreshold,
      inferenceMs: elapsedMs,
    );

    _lastInferenceMs = elapsedMs;
    _lastOutcome = outcome;

    if (outcome.check == PhotoCheck.accepted) {
      return PhotoResult(
        PhotoCheck.accepted,
        path: imagePath,
        labels: outcome.matchedLabels,
      );
    }

    return PhotoResult(PhotoCheck.rejected, labels: outcome.matchedLabels);
  }
}
