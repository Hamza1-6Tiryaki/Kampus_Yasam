enum LostCardKind { student, identity, license, bank, other }

/// Bulunup bir görevli noktasına bırakılan kart. Karttaki tam ad telefona
/// gelmez; yalnızca baş harfleri görünür.
class LostCard {
  const LostCard({
    required this.id,
    required this.kind,
    required this.maskedName,
    required this.foundPlaceId,
    required this.createdAt,
    this.isMine = false,
    this.isMatch = false,
    this.mayBeMine = false,
    this.deliveredPlaceId,
    this.deliveryNote,
  });

  static const nameMax = 60;
  static const noteMax = 80;

  final String id;
  final LostCardKind kind;

  /// "H••• T•••"
  final String maskedName;
  final String foundPlaceId;
  final DateTime createdAt;

  /// Bildirimi bu kullanıcı yaptı.
  final bool isMine;

  /// Kullanıcının aradığı ad karttaki adla eşleşti.
  final bool isMatch;

  /// E-posta adresi karttaki ada benziyor; kesinleşmesi için ad aranmalı.
  final bool mayBeMine;

  /// Yalnızca adı eşleşene, bulana ve görevliye dolu gelir.
  final String? deliveredPlaceId;
  final String? deliveryNote;

  bool get canClose => deliveredPlaceId != null;
}

class LostCardDraft {
  const LostCardDraft({
    required this.kind,
    required this.nameOnCard,
    required this.foundPlaceId,
    required this.deliveredPlaceId,
    required this.deliveryNote,
  });

  final LostCardKind kind;
  final String nameOnCard;
  final String foundPlaceId;
  final String deliveredPlaceId;
  final String deliveryNote;
}

abstract interface class LostCardRepository {
  /// Eşleşenler üstte. Hiç yüklenemediyse hata verir.
  Stream<List<LostCard>> watchCards();

  /// Aranmakta olan ad; arama yoksa null.
  Stream<String?> watchSearchedName();

  Future<void> reportFound(LostCardDraft draft);

  /// Arama 30 gün sürer; kart sonradan bulunsa da eşleşir.
  Future<void> searchByName(String name);
  Future<void> stopSearch();

  /// Kart sahibine ulaştı: kayıt ve ad silinir.
  Future<void> closeCard(String cardId);
}
