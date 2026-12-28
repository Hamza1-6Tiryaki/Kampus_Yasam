enum EventCategory { culture, sport, academic, career, community, other }

/// Bir öğrencinin eklediği kampüs etkinliği. Zamanlar UTC'dir.
class CampusEvent {
  const CampusEvent({
    required this.id,
    required this.title,
    required this.category,
    required this.placeId,
    required this.organizer,
    required this.startsAt,
    required this.endsAt,
    this.description = '',
    this.locationNote = '',
    this.imageUrl,
    this.isMine = false,
  });

  static const titleMax = 80;
  static const descriptionMax = 500;
  static const maxDuration = Duration(days: 14);

  final String id;
  final String title;
  final String description;
  final EventCategory category;

  /// Haritadaki [Place.id].
  final String placeId;

  /// Bina içindeki yer: "Konferans Salonu".
  final String locationNote;
  final String organizer;
  final DateTime startsAt;
  final DateTime endsAt;

  /// Tanıtım görselinin bağlantısı; yayınlarken telefondaki dosyanın yolu.
  final String? imageUrl;

  /// Kaldırma düğmesi yalnızca ekleyene görünür.
  final bool isMine;

  bool isOngoingAt(DateTime now) =>
      !now.isBefore(startsAt) && now.isBefore(endsAt);
}

enum RequestKind { complaint, request }

enum RequestCategory {
  building,
  cleaning,
  heating,
  dining,
  transport,
  safety,
  other,
}

enum RequestStatus {
  received,
  inReview,
  done,
  declined;

  bool get isClosed => this == done || this == declined;
}

class CampusRequest {
  const CampusRequest({
    required this.id,
    required this.kind,
    required this.category,
    required this.text,
    required this.createdAt,
    required this.isMine,
    this.placeId,
    this.status = RequestStatus.received,
    this.reply = '',
  });

  static const textMin = 10;
  static const textMax = 500;
  static const replyMax = 300;

  final String id;
  final RequestKind kind;
  final RequestCategory category;
  final String text;
  final String? placeId;
  final RequestStatus status;
  final String reply;
  final DateTime createdAt;
  final bool isMine;
}

class RequestDraft {
  const RequestDraft({
    required this.kind,
    required this.category,
    required this.text,
    this.placeId,
  });

  final RequestKind kind;
  final RequestCategory category;
  final String text;
  final String? placeId;
}

abstract interface class EventRepository {
  /// Bitmemiş etkinlikler, başlangıç sırasıyla. Hiç yüklenemediyse hata verir.
  Stream<List<CampusEvent>> watchEvents();

  /// Yalnızca öğrenci. [CampusEvent.id] ve [CampusEvent.isMine] yok sayılır.
  Future<void> publish(CampusEvent event);

  /// Yalnızca ekleyen.
  Future<void> remove(String eventId);
}

abstract interface class RequestRepository {
  /// Öğrenciye kendi başvuruları, görevliye hepsi; bekleyenler üstte.
  Stream<List<CampusRequest>> watchRequests();
  Future<void> submit(RequestDraft draft);

  /// Yalnızca görevli. [RequestStatus.declined] için yanıt zorunludur.
  Future<void> answer(
    String requestId, {
    required RequestStatus status,
    required String reply,
  });
}
