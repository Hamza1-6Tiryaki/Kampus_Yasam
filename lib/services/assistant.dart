import '../contracts/contracts.dart';
import 'assistant_comment.dart';
import 'assistant_model.dart';
import 'course_advisor.dart';

const _months = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', //
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
];

/// AtaAsistan: konuyu ağ bulur; cevap, tarih ve şart hesabı bilgi dosyasından
/// ve düz koddan gelir. Bilmediğini uydurmaz.
class Assistant {
  const Assistant(this.model, this.knowledge, {this.courses});

  /// Bu güvenin altında cevap verilmez, konu sorulur.
  static const sureAt = 0.6;

  /// Bunun altında seçenek de sunulmaz: sınavda en iyi üç tahmin bile tutmuyor.
  static const guessAt = 0.25;

  /// Seçenek olarak gösterilecek en düşük olasılık.
  static const possibleAt = 0.08;

  final AssistantModel model;
  final AssistantKnowledge knowledge;

  /// Ders planları; yoksa ders soruları bilinmiyor sayılır.
  final CourseAdvisor? courses;

  /// [programId]: öğrencinin seçtiği bölüm.
  AssistantReply reply(
    String question, {
    required DateTime now,
    String? programId,
  }) {
    final ranked = model.classify(question);
    if (ranked.isEmpty) return _greeting;
    final (label, confidence) = ranked.first;
    final course = courses?.reply(
      question,
      now: now,
      programId: programId,
      isOtherTopic:
          confidence >= sureAt && label != 'bilinmeyen' && label != 'sohbet',
    );
    if (course != null) return course;
    if (confidence >= sureAt) {
      if (label == 'sohbet') return _greeting;
      final topic = knowledge.topics[label];
      return topic == null
          ? _unknown(question)
          : answer(topic, now: now, question: question);
    }
    if (confidence < guessAt) return _unknown(question);
    final choices = [
      for (final (id, p) in ranked.take(3))
        if (p >= possibleAt) ?knowledge.topics[id],
    ];
    if (choices.isEmpty) return _unknown(question);
    return AssistantReply(
      'Tam emin olamadım. Bunlardan birini mi soruyorsun?',
      choices: choices,
      canAskStaff: true,
    );
  }

  AssistantReply answer(
    AssistantTopic topic, {
    required DateTime now,
    String question = '',
  }) {
    final dates = [
      for (final title in topic.calendarTitles)
        ?_describeDate(title, question, now),
    ];
    final ownFaculty = topic.unitId == AssistantTopic.ownFaculty;
    final unit = ownFaculty
        ? facultyIn(question)
        : knowledge.units[topic.unitId];
    return AssistantReply(
      [
        if (topic.text.isNotEmpty && topic.source != null) topic.text,
        ...dates,
        if (topic.text.isNotEmpty && topic.source == null) topic.text,
        if (dates.isNotEmpty) knowledge.calendarNote,
      ].join('\n\n'),
      title: topic.title,
      comment: commentOn(topic, question, now: now, knowledge: knowledge),
      detail: topic.detail,
      source:
          topic.source ??
          (dates.isEmpty
              ? null
              : AssistantSource(
                  doc: 'Akademik takvim',
                  url: knowledge.calendarUrl,
                )),
      unit: unit,
      asksFaculty: ownFaculty && unit == null,
      hasCheck: topic.hasCheck,
      gpa: gpaIn(question),
    );
  }

  static const _greeting = AssistantReply(
    'Merhaba! Ben AtaAsistan. Sınav, ders kaydı, devamsızlık, mezuniyet, '
    'ÇAP, yaz okulu, staj, ders içeriği ve takvim sorularını yönetmelikteki kaynağıyla cevaplar, hangi '
    'birime gideceğini gösteririm. Derdini kendi cümlelerinle yaz.',
  );

  AssistantReply _unknown(String question) {
    final unit = facultyIn(question);
    return AssistantReply(
      'Bu konuda elimde resmî bir bilgi yok, yanlış yönlendirmemek için tahmin '
      'etmiyorum. İlgili birime sorabilir ya da sorunu görevliye '
      'gönderebilirsin.',
      unit: unit ?? knowledge.units['oidb'],
      canAskStaff: true,
    );
  }

  Iterable<CampusUnit> get faculties =>
      knowledge.units.values.where((u) => u.isFaculty);

  CampusUnit? facultyIn(String question) {
    final text = AssistantModel.simplify(question);
    return faculties
        .where((f) => f.keywords.any((k) => ' $text'.contains(' $k')))
        .firstOrNull;
  }

  /// "agnom 1,87" -> 1.87. Tarih ve saat gibi sayılar alınmaz.
  static double? gpaIn(String question) {
    final match = RegExp(
      r'(?<![\d.,:])([0-4])[.,](\d{1,2})(?![\d:]|[.,]\d)',
    ).firstMatch(question);
    if (match == null) return null;
    final value = double.parse('${match[1]}.${match[2]}');
    return value <= 4 ? value : null;
  }

  /// Sorudaki dönemin, yoksa süren ya da sıradaki etkinliğin tarihi.
  String? _describeDate(String title, String question, DateTime now) {
    final today = DateTime.utc(now.year, now.month, now.day);
    DateTime day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    final text = ' ${AssistantModel.simplify(question)} ';
    final term = text.contains(' guz')
        ? 'Güz'
        : text.contains(' bahar') || text.contains('ikinci donem')
        ? 'Bahar'
        : '';
    final next = knowledge.calendar
        .where(
          (d) =>
              d.title.contains(title) &&
              d.term.contains(term) &&
              !day(d.end).isBefore(today),
        )
        .firstOrNull;
    if (next == null) return null;
    final untilStart = day(next.start).difference(today).inDays;
    final untilEnd = day(next.end).difference(today).inDays;
    final when = untilStart > 1
        ? '$untilStart gün kaldı'
        : untilStart == 1
        ? 'yarın başlıyor'
        : untilEnd == 0
        ? 'bugün son gün'
        : 'şu an sürüyor, bitmesine $untilEnd gün var';
    return '${next.title}\n${next.term}: ${formatRange(next.start, next.end)} '
        '($when)';
  }

  /// "4 – 17 Ocak 2027" ya da "28 Eylül 2026 – 3 Ocak 2027".
  static String formatRange(DateTime start, DateTime end) {
    final sameYear = start.year == end.year;
    final sameMonth = sameYear && start.month == end.month;
    return [
      '${start.day}',
      if (!sameMonth) ' ${_months[start.month - 1]}',
      if (!sameYear) ' ${start.year}',
      ' – ${end.day} ${_months[end.month - 1]} ${end.year}',
    ].join();
  }
}

/// Öğrencinin kendi girdiği durum; hiçbir yere kaydedilmez.
class StudentStatus {
  const StudentStatus({
    required this.gpa,
    required this.ects,
    required this.isAssociate,
    required this.passedAll,
    required this.inTopFifth,
    required this.lowLastTerm,
  });

  final double gpa;
  final int? ects;

  /// Ön lisans (120 AKTS); değilse lisans (240).
  final bool isAssociate;
  final bool passedAll;
  final bool inTopFifth;

  /// Önceki dönem de AGNO 2.00 altındaydı.
  final bool lowLastTerm;

  /// Her şart için sonuç ve eksikler. Yalnızca elimizdeki kurallar sınanır.
  List<({String title, bool ok, String detail})> check() {
    String two(double n) => n.toStringAsFixed(2);
    ({String title, bool ok, String detail}) rule(
      String title,
      List<String> missing,
      String okText,
    ) => (
      title: title,
      ok: missing.isEmpty,
      detail: missing.isEmpty ? okText : 'Eksik: ${missing.join(', ')}.',
    );

    final needed = isAssociate ? 120 : 240;
    return [
      (
        title: 'Başarı barajı',
        ok: gpa >= 2,
        detail: gpa >= 2
            ? 'AGNO 2.00 barajının üzerinde.'
            : lowLastTerm
            ? 'İki dönemdir 2.00 altındasın: yeni ders alamazsın, önce '
                  'FF derslerini almalısın.'
            : 'AGNO 2.00 altında. Bir dönem daha böyle kalırsa yeni ders '
                  'alamazsın.',
      ),
      rule(
        'Mezuniyet',
        [
          if (ects == null)
            'tamamladığın AKTS (yazmadın)'
          else if (ects! < needed)
            '${needed - ects!} AKTS',
          if (gpa < 2) 'AGNO için ${two(2 - gpa)} puan',
        ],
        'AKTS ve AGNO şartı tamam. Zorunlu stajın varsa onu da kontrol et.',
      ),
      rule('Çift anadal başvurusu', [
        if (gpa < 2.8) 'AGNO için ${two(2.8 - gpa)} puan',
        if (!passedAll) 'bütün dersleri geçmek',
        if (!inTopFifth)
          'sınıfta ilk %20 (ya da giriş puanının o programın taban puanına '
              'yetmesi)',
      ], 'Üç şart da tutuyor.'),
      rule('Yandal başvurusu', [
        if (gpa < 2.5) 'AGNO için ${two(2.5 - gpa)} puan',
        if (!passedAll) 'bütün kredili dersleri geçmek',
      ], 'Şartlar tutuyor.'),
      rule(
        'Yatay geçiş (başka üniversiteden)',
        [
          if (gpa < 2.4) 'AGNO için ${two(2.4 - gpa)} puan',
          if (!passedAll) 'bütün dersleri geçmek',
        ],
        'Not şartı tutuyor. Giriş puanın taban puana yetiyorsa bu şart zaten '
            'aranmaz.',
      ),
    ];
  }
}
