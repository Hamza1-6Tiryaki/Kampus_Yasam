import 'package:latlong2/latlong.dart';

/// Haritadaki dört katman.
enum MapLayer { route, ring, bus, places, hazards }

enum PlaceCategory { library, dining, ringStop, building, dormitory }

enum ReportType {
  ice(ttl: Duration(hours: 12)),
  icicle(ttl: Duration(hours: 12)),
  fault(ttl: Duration(hours: 12)),
  ringSighting(ttl: Duration(minutes: 10));

  const ReportType({required this.ttl});

  /// Doğrulanmış ihbarın son onaydan sonra haritada kaldığı süre.
  final Duration ttl;

  /// Henüz ikinci kişinin doğrulamadığı ihbarın süresi. Kimsenin
  /// ilgilenmediği ihbar haritayı doldurmasın.
  Duration get pendingTtl =>
      this == ringSighting ? ttl : const Duration(hours: 4);

  /// Yalnızca buzlanma ve sarkıt rotayı etkiler.
  bool get affectsRoute => this == ice || this == icicle;
}

enum ReportStatus { active, resolved }

enum UserRole { student, staff }

/// Harita ihbarı. Zamanlar UTC'dir.
class Report {
  const Report({
    required this.id,
    required this.type,
    required this.position,
    required this.severity,
    required this.createdBy,
    required this.createdAt,
    required this.expiresAt,
    this.nearestEdgeId,
    this.photoUrl,
    this.confirmCount = 1,
    this.dismissCount = 0,
    this.status = ReportStatus.active,
  }) : assert(severity >= 1 && severity <= 5);

  /// Rotayı etkilemek için gereken farklı kullanıcı sayısı.
  static const verifyThreshold = 2;

  final String id;
  final ReportType type;
  final LatLng position;

  /// 1 (hafif) - 5 (çok tehlikeli).
  final int severity;
  final String createdBy;
  final DateTime createdAt;
  final DateTime expiresAt;

  /// Göndermeden önce [RoutePlanner.nearestEdgeId] ile hesaplanır.
  final String? nearestEdgeId;
  final String? photoUrl;

  /// "Var" diyen farklı kullanıcı sayısı; ihbarı açan kişi dahildir.
  final int confirmCount;
  final int dismissCount;
  final ReportStatus status;

  bool get verified => confirmCount >= verifyThreshold;

  bool isActiveAt(DateTime now) =>
      status == ReportStatus.active && now.isBefore(expiresAt);

  Report copyWith({
    int? confirmCount,
    int? dismissCount,
    ReportStatus? status,
    DateTime? expiresAt,
  }) => Report(
    id: id,
    type: type,
    position: position,
    severity: severity,
    createdBy: createdBy,
    createdAt: createdAt,
    expiresAt: expiresAt ?? this.expiresAt,
    nearestEdgeId: nearestEdgeId,
    photoUrl: photoUrl,
    confirmCount: confirmCount ?? this.confirmCount,
    dismissCount: dismissCount ?? this.dismissCount,
    status: status ?? this.status,
  );
}

class ReportDraft {
  const ReportDraft({
    required this.type,
    required this.position,
    required this.severity,
    this.nearestEdgeId,
    this.photoPath,
  }) : assert(severity >= 1 && severity <= 5);

  final ReportType type;
  final LatLng position;
  final int severity;
  final String? nearestEdgeId;

  /// Cihazdaki sıkıştırılmış fotoğraf; yüklemeyi servis yapar.
  final String? photoPath;

  ReportDraft withPhoto(String? path) => ReportDraft(
    type: type,
    position: position,
    severity: severity,
    nearestEdgeId: nearestEdgeId,
    photoPath: path,
  );
}

/// Mekânın anlık durumu. Bilinmeyen alan null kalır.
class PlacePulse {
  const PlacePulse({
    required this.updatedAt,
    this.occupancyPercent,
    this.hasFreeOutlets,
    this.isQuiet,
    this.queueMinutes,
  });

  static const ttl = Duration(minutes: 45);

  final DateTime updatedAt;
  final int? occupancyPercent;
  final bool? hasFreeOutlets;
  final bool? isQuiet;
  final int? queueMinutes;

  bool isFreshAt(DateTime now) => now.difference(updatedAt) < ttl;
}

class Place {
  const Place({
    required this.id,
    required this.name,
    required this.category,
    required this.position,
    this.nodeId,
    this.avgRating,
    this.dailyMenu = const [],
    this.hourlyEstimate = const [],
    this.pulse,
  });

  final String id;
  final String name;
  final PlaceCategory category;
  final LatLng position;

  /// campus_graph.json içindeki giriş düğümü; rota hedefi budur.
  final String? nodeId;
  final double? avgRating;
  final List<String> dailyMenu;

  /// Boş ya da 24 elemanlı, yüzde cinsinden tahmini doluluk.
  final List<int> hourlyEstimate;
  final PlacePulse? pulse;
}

class Review {
  const Review({
    required this.id,
    required this.text,
    required this.rating,
    required this.createdAt,
    this.tags = const [],
    this.photoUrl,
  });

  final String id;
  final String text;
  final int rating;
  final DateTime createdAt;
  final List<String> tags;
  final String? photoUrl;
}

class ReviewDraft {
  const ReviewDraft({
    required this.text,
    required this.rating,
    this.tags = const [],
    this.photoPath,
  }) : assert(rating >= 1 && rating <= 5);

  static const maxLength = 140;

  final String text;
  final int rating;
  final List<String> tags;
  final String? photoPath;
}
