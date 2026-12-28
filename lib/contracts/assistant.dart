/// AtaAsistan'ın bilgi dosyası: assets/data/asistan_bilgi.json
class AssistantKnowledge {
  const AssistantKnowledge({
    required this.topics,
    required this.units,
    required this.calendar,
    required this.calendarNote,
    required this.calendarUrl,
  });

  factory AssistantKnowledge.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) => [
      for (final item in json[key] as List) parse(item as Map<String, dynamic>),
    ];
    return AssistantKnowledge(
      topics: {
        for (final t in list('topics', AssistantTopic.fromJson)) t.id: t,
      },
      units: {for (final u in list('units', CampusUnit.fromJson)) u.id: u},
      calendar: list('calendar', AcademicDate.fromJson),
      calendarNote: json['calendarNote'] as String,
      calendarUrl: json['calendarUrl'] as String,
    );
  }

  final Map<String, AssistantTopic> topics;
  final Map<String, CampusUnit> units;
  final List<AcademicDate> calendar;
  final String calendarNote;
  final String calendarUrl;
}

class AssistantSource {
  const AssistantSource({required this.doc, required this.url, this.article});

  final String doc;
  final String? article;
  final String url;
}

class AssistantTopic {
  const AssistantTopic({
    required this.id,
    required this.title,
    required this.text,
    this.source,
    this.unitId,
    this.calendarTitles = const [],
    this.hasCheck = false,
    this.tip,
    this.detail,
  });

  factory AssistantTopic.fromJson(Map<String, dynamic> json) {
    final source = json['source'] as Map<String, dynamic>?;
    return AssistantTopic(
      id: json['id'] as String,
      title: json['title'] as String,
      text: json['text'] as String,
      source: source == null
          ? null
          : AssistantSource(
              doc: source['doc'] as String,
              article: source['article'] as String?,
              url: source['url'] as String,
            ),
      unitId: json['unit'] as String?,
      calendarTitles: [
        for (final title in json['calendar'] as List? ?? const [])
          title as String,
      ],
      hasCheck: json['check'] as bool? ?? false,
      tip: json['tip'] as String?,
      detail: json['detail'] as String?,
    );
  }

  /// [unitId] öğrencinin kendi fakültesi demektir.
  static const ownFaculty = 'fakulte';

  final String id;
  final String title;
  final String text;
  final AssistantSource? source;
  final String? unitId;

  /// Takvimdeki hangi başlıkların tarihi yazılacak.
  final List<String> calendarTitles;

  /// "Durumumu kontrol et" düğmesi çıkar.
  final bool hasCheck;

  /// Soruda hesaplanacak bir şey yoksa verilen genel yorum.
  final String? tip;

  /// Kısa cevabın dışında kalan kurallar; istenince açılır.
  final String? detail;
}

class CampusUnit {
  const CampusUnit({
    required this.id,
    required this.name,
    required this.address,
    required this.phones,
    required this.hours,
    this.email,
    this.placeId,
    this.keywords = const [],
  });

  factory CampusUnit.fromJson(Map<String, dynamic> json) => CampusUnit(
    id: json['id'] as String,
    name: json['name'] as String,
    address: json['address'] as String,
    phones: (json['phones'] as List).cast<String>(),
    hours: json['hours'] as String,
    email: json['email'] as String?,
    placeId: json['placeId'] as String?,
    keywords: (json['keywords'] as List? ?? const []).cast<String>(),
  );

  final String id;
  final String name;
  final String address;
  final List<String> phones;
  final String hours;
  final String? email;

  /// Haritadaki yeri; bilinmiyorsa null.
  final String? placeId;

  /// Yalnızca fakültelerde: cümlede geçerse bu fakülte anlaşılır.
  final List<String> keywords;

  bool get isFaculty => keywords.isNotEmpty;
}

class AcademicDate {
  const AcademicDate({
    required this.title,
    required this.term,
    required this.start,
    required this.end,
  });

  factory AcademicDate.fromJson(Map<String, dynamic> json) => AcademicDate(
    title: json['title'] as String,
    term: json['term'] as String,
    start: DateTime.parse(json['start'] as String),
    end: DateTime.parse(json['end'] as String),
  );

  final String title;

  /// "2026-2027 Güz Yarıyılı"
  final String term;

  /// İlk ve son gün, ikisi de dahil.
  final DateTime start;
  final DateTime end;
}

/// Asistanın bir soruya cevabı.
class AssistantReply {
  const AssistantReply(
    this.text, {
    this.title,
    this.comment,
    this.detail,
    this.source,
    this.unit,
    this.asksFaculty = false,
    this.hasCheck = false,
    this.gpa,
    this.choices = const [],
    this.suggestions = const [],
    this.asksProgram = false,
    this.programId,
    this.canAskStaff = false,
  });

  final String text;
  final String? title;

  /// Asistanın yorumu; resmî kuraldan ayrı gösterilir.
  final String? comment;

  /// İstenince açılan ek kurallar.
  final String? detail;
  final AssistantSource? source;
  final CampusUnit? unit;

  /// Fakülte bilinmiyor; öğrenci seçince birim gösterilir.
  final bool asksFaculty;
  final bool hasCheck;

  /// Soruda geçen ortalama.
  final double? gpa;

  /// Asistan emin değil: "Bunu mu demek istedin?"
  final List<AssistantTopic> choices;

  /// Dokununca sorulacak hazır sorular.
  final List<String> suggestions;

  /// Bölüm bilinmiyor; seçilince soru yeniden cevaplanır.
  final bool asksProgram;

  /// Cevabın alındığı bölüm; öğrenci değiştirebilir.
  final String? programId;

  /// Soru görevliye talep olarak gönderilebilir.
  final bool canAskStaff;
}
