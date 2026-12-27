import 'package:latlong2/latlong.dart';

import 'models.dart';

/// Bu dosyadaki arayüzlerin gerçek uygulaması Kişi 3'e aittir.
/// Sahte karşılıkları: test/support/fake_services.dart

abstract interface class ReportRepository {
  /// Dinleyen herkese önce güncel listeyi verir. Süresi dolan ve çözülen
  /// ihbarları içermez; bir ihbarın süresi dolunca listeyi yeniden yayınlar.
  Stream<List<Report>> watchActive();

  /// Yeni ihbarın kimliğini döndürür. Aynı noktada ihbar var mı kontrolünü
  /// çağıran taraf RoutePlanner.findDuplicate ile önceden yapar.
  /// İnternet yoksa ihbar telefonda bekletilir: [ReportQueuedException].
  Future<String> submit(ReportDraft draft);

  /// Kullanıcı başına tek oy sayılır; tekrar oylamak eski oyu değiştirir.
  Future<void> vote(String reportId, {required bool stillThere});

  /// Yalnızca görevli; değilse [NotAllowedException].
  Future<void> resolve(String reportId);
}

abstract interface class PlaceRepository {
  Stream<List<Place>> watchPlaces();
  Stream<List<Review>> watchReviews(String placeId);
  Future<void> submitPulse(String placeId, PlacePulse pulse);
  Future<void> addReview(String placeId, ReviewDraft draft);
}

enum PhotoCheck { accepted, rejected, cancelled }

class PhotoResult {
  const PhotoResult(
    this.check, {
    this.path,
    this.labels = const [],
    this.seen = const [],
  });

  final PhotoCheck check;

  /// Yalnızca [PhotoCheck.accepted] iken dolu.
  final String? path;
  final List<String> labels;

  /// Modelin gördüğü her şey, güven sırasıyla: "Ice %82".
  final List<String> seen;
}

/// Canlı kamera + cihaz içi ML Kit ön filtresi. Galeri kabul edilmez.
abstract interface class PhotoCapture {
  Future<PhotoResult> captureAndCheck();
}

abstract interface class VoiceGuide {
  /// Önceki okumayı keser. Okuma bitince ya da [stop] çağrılınca tamamlanır.
  Future<void> speak(String text);
  Future<void> stop();
}

/// Gerçek GPS ya da Sunum Modu'ndaki sabit konum.
abstract interface class LocationSource {
  Stream<LatLng> watchPosition();
}

abstract interface class SessionService {
  String get userId;
  Stream<UserRole> watchRole();
}

/// İhbar gönderilemedi ama kaydedildi; bağlantı gelince gönderilecek.
class ReportQueuedException implements Exception {
  const ReportQueuedException();
}

class NotAllowedException implements Exception {
  const NotAllowedException(this.message);

  final String message;

  @override
  String toString() => message;
}
