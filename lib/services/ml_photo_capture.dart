import '../contracts/contracts.dart';

/// Cihaz içi ML Kit sınıflandırıcısından dönen tekil görüntü etiketi.
class DetectedImageLabel {
  const DetectedImageLabel({required this.label, required this.confidence});

  final String label;
  final double confidence;
}

/// Cihaz içi etiketlere göre fotoğrafın kampüste, dışarıda çekilip
/// çekilmediğine karar verir. Reddedilen fotoğraf telefondan çıkmaz.
class MlLabelFilter {
  const MlLabelFilter._();

  static const confidenceThreshold = 0.55;

  /// Arka plandaki yayayı ancak bu kadar kesin bir tehlike geçersiz kılar.
  static const _strongFloor = 0.7;

  // Aşağıdaki kelimelerin hepsi ML Kit'in temel modelinde vardır:
  // https://developers.google.com/ml-kit/vision/image-labeling/label-map
  // Modelde "snow" etiketi YOKTUR; karlı yolu gerçek denemede "Sky, Beach,
  // Sand, Monochrome, Asphalt" olarak gördü. Bu yüzden dış mekân görüntüsü de
  // kabul edilir. Listede olmayan bir kelime eklemenin etkisi olmaz.

  /// İnsan yüzü, yiyecek, ekran ve evcil hayvan gibi alakasız görüntüler.
  static const Set<String> blocklistLabels = {
    'selfie',
    'smile',
    'person',
    'hair',
    'beard',
    'moustache',
    'bangs',
    'eyelash',
    'ear',
    'mouth',
    'skin',
    'hand',
    'foot',
    'nail',
    'baby',
    'dude',
    'laugh',
    'glasses',
    'sunglasses',
    'goggles',
    'lipstick',
    'model',
    'food',
    'fast food',
    'meal',
    'lunch',
    'supper',
    'cuisine',
    'eating',
    'coffee',
    'cappuccino',
    'cup',
    'juice',
    'cola',
    'wine',
    'alcohol',
    'bread',
    'cake',
    'cookie',
    'fruit',
    'vegetable',
    'pizza',
    'tableware',
    'cutlery',
    'saucer',
    'cookware and bakeware',
    'mobile phone',
    'computer',
    'television',
    'desk',
    'web page',
    'screenshot',
    'menu',
    'news',
    'newspaper',
    'receipt',
    'poster',
    'comics',
    'icon',
    'money',
    'passport',
    'musical instrument',
    'piano',
    'cat',
    'dog',
    'pet',
    'toy',
    'stuffed toy',
    'plush',
    'lego',
    'pillow',
    'couch',
    'bedroom',
    'bathroom',
    'kitchen',
  };

  /// Arka planda bir yaya görünse bile görüntüyü geçerli kılan etiketler.
  static const Set<String> strongHazardLabels = {
    'ice',
    'icicle',
    'iceberg',
    'glacier',
    'road',
    'asphalt',
    'roof',
    'stairs',
    'handrail',
    'skiing',
    'sled',
    'sledding',
    'snowboarding',
    'bus',
  };

  /// Tek başına tehlike göstermeyen ama dış mekânda çekildiğini gösterenler.
  static const Set<String> outdoorLabels = {
    'sky',
    'beach',
    'sand',
    'soil',
    'dune',
    'desert',
    'mountain',
    'rock',
    'cliff',
    'field',
    'fog',
    'storm',
    'forest',
    'branch',
    'twig',
    'trunk',
    'park',
    'river',
    'lake',
    'waterfall',
    'building',
    'skyline',
    'skyscraper',
    'tower',
    'brick',
    'tile',
    'wall',
    'infrastructure',
    'construction',
    'factory',
    'bridge',
    'track',
    'bench',
    'car',
    'van',
    'vehicle',
    'bumper',
    'tire',
    'windshield',
  };

  static bool _isIn(String label, Set<String> labels) =>
      labels.contains(label.trim().toLowerCase());

  /// Karar ve ona yol açan etiketler, güven sırasıyla.
  static (PhotoCheck, List<String>) evaluate(List<DetectedImageLabel> labels) {
    final sorted = [
      for (final l in labels)
        if (l.confidence >= confidenceThreshold && l.label.trim().isNotEmpty) l,
    ]..sort((a, b) => b.confidence.compareTo(a.confidence));
    final strong = sorted.where((l) => _isIn(l.label, strongHazardLabels));
    final blocked = sorted.where((l) => _isIn(l.label, blocklistLabels));
    final allowed = sorted.where(
      (l) =>
          _isIn(l.label, strongHazardLabels) || _isIn(l.label, outdoorLabels),
    );
    List<String> names(Iterable<DetectedImageLabel> items) =>
        {for (final l in items) l.label.trim()}.toList();

    if (blocked.isNotEmpty) {
      final hazard = strong.firstOrNull?.confidence ?? 0;
      if (hazard < _strongFloor || hazard < blocked.first.confidence) {
        return (PhotoCheck.rejected, names(blocked));
      }
    }
    return allowed.isEmpty
        ? (PhotoCheck.rejected, names(sorted))
        : (PhotoCheck.accepted, names(allowed));
  }
}

/// Canlı kamera (galeri yok) ve cihaz içi ön filtre.
class MlPhotoCapture implements PhotoCapture {
  const MlPhotoCapture({
    required this.captureLivePhoto,
    required this.labelImage,
  });

  /// Kullanıcı vazgeçerse null.
  final Future<String?> Function() captureLivePhoto;
  final Future<List<DetectedImageLabel>> Function(String path) labelImage;

  @override
  Future<PhotoResult> captureAndCheck() async {
    final path = await captureLivePhoto();
    if (path == null) return const PhotoResult(PhotoCheck.cancelled);
    final detected = [...await labelImage(path)]
      ..sort((a, b) => b.confidence.compareTo(a.confidence));
    final (check, labels) = MlLabelFilter.evaluate(detected);
    return PhotoResult(
      check,
      path: check == PhotoCheck.accepted ? path : null,
      labels: labels,
      seen: [
        for (final l in detected) '${l.label} %${(l.confidence * 100).round()}',
      ],
    );
  }
}
