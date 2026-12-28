import '../contracts/contracts.dart';
import 'assistant.dart';
import 'assistant_model.dart';

const _roman = {
  '1': 'i',
  '2': 'ii',
  '3': 'iii',
  '4': 'iv',
  '5': 'v',
  '6': 'vi',
};
const _romans = {'i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii'};
const _fillers = {'ve', 'ile', 'icin', 'the', 'of'};
const _points = {
  'aa': 4.0, 'ba': 3.5, 'bb': 3.0, 'cb': 2.5, 'cc': 2.0, //
  'dc': 1.5, 'dd': 1.0, 'ff': 0.0,
};
const _ordinals = {
  'birinci': 1, 'ikinci': 2, 'ucuncu': 3, 'dorduncu': 4, //
  'besinci': 5, 'altinci': 6, 'yedinci': 7, 'sekizinci': 8,
};

final _asksTopics = RegExp(
  r'\b(konu\w*|islen\w*|isled\w*|isliyo\w*|iceri[gk]\w*|anlat\w*|mufredat\w*|bu hafta\w*|\d+ hafta(da|nin|si)?|ne gor\w*)\b',
);
final _asksFacts = RegExp(
  r'\b(akts\w*|kredi\w*|on ?kosul\w*|secmeli mi|zorunlu mu|kacinci (donem|yariyil|sinif)\w*|hangi (donem|yariyil|sinif)\w*|vize\w* (yuzde|etki)\w*|yuzde kac)\b',
);
final _asksAbsence = RegExp(
  r'\b(kacir\w*|gelme(di|z)\w*|gitme(di|z)\w*|gireme\w*|devamsiz\w*|yoklama\w*)\b',
);
final _units = RegExp(r'^(hafta|gun|akts|kredi|yariyil|donem|sinif|yil)');
final _asksAverage = RegExp(r'\b(ortalama\w*|agno\w*)\b');
final _asksPlan = RegExp(
  r'\b(hangi ders\w*|ders plan\w*|dersleri? (neler|ne|hangileri|var|listele\w*)|mufredat\w*|dersleri$)\b',
);
final _termNumber = RegExp(
  '\\b(\\d{1,2}|${_ordinals.keys.join('|')}) (yariyil|donem|sinif)',
);

/// Ders ve ders planı sorularını Ders Bilgi Paketi'nden cevaplar.
class CourseAdvisor {
  CourseAdvisor(this.catalog, this.knowledge);

  final CourseCatalog catalog;
  final AssistantKnowledge knowledge;

  late final _names = {
    for (final p in catalog.programs)
      for (final c in p.courses) c.course: _CourseName(c.course),
  };

  /// Ders adlarında geçen bütün kelimeler; soru bunlarla bir kez karşılaştırılır.
  late final _vocabulary = {for (final n in _names.values) ...n.words};

  final _codes = <String, RegExp?>{};

  late final _programWords = {
    for (final p in catalog.programs)
      p: _tokens(p.name.replaceAll(RegExp(r'\(.*?\)'), '')),
  };

  /// Her dersin ilk planı ve AKTS'si ile yarıyılının bölüme göre değiştiği
  /// dersler.
  late final _everywhere = () {
    final first = <Course, (StudyProgram, PlannedCourse)>{};
    final varying = <Course>{};
    for (final p in catalog.programs) {
      for (final c in p.courses) {
        final seen = first.putIfAbsent(c.course, () => (p, c)).$2;
        if (seen.ects != c.ects || seen.term != c.term) varying.add(c.course);
      }
    }
    return (first, varying);
  }();

  /// Soru bir ders ya da ders planı sorusu değilse null.
  /// [isOtherTopic]: ağ, soruyu bir yönetmelik konusuna bağladı.
  AssistantReply? reply(
    String question, {
    required DateTime now,
    String? programId,
    bool isOtherTopic = false,
  }) {
    final text = AssistantModel.simplify(question);
    // "2 hafta gelmedim" devamsızlıktır; ders adı geçse de ders anlatılmaz.
    if (_asksAbsence.hasMatch(text)) return null;
    final parts = text.split(' ');
    final words = [
      for (final (i, w) in parts.indexed)
        // "Matematik 2" ders numarasıdır, "2 hafta" değildir.
        i + 1 < parts.length && _units.hasMatch(parts[i + 1])
            ? w
            : _roman[w] ?? w,
    ];
    final chosen = catalog.byId(programId);
    final named = _programIn(words);
    // "Fizik 2" bir derstir; tek kelimelik bölüm adı "bölüm" denirse sayılır.
    final isClear =
        named != null &&
        (_programWords[named]!.length > 1 ||
            RegExp(r'\b(bolum|program|fakulte)').hasMatch(text));
    final program = isClear ? named : chosen;

    final asked = _asks(text, words);
    // Uzun ve ders sormayan cümlede ders adı aranmaz.
    final known = asked || words.length <= 6 || RegExp(r'\d{3}').hasMatch(text)
        ? {
            for (final t in _vocabulary)
              if (words.any((w) => _sameWord(t, w))) t,
          }
        : const <String>{};

    var matches = _match(program?.courses ?? const [], text, words, known);
    var source = program;
    if (matches.isEmpty) {
      // Bölüm bilinmiyor ya da ders o bölümde yok: bütün planlara bakılır.
      final (first, varying) = _everywhere;
      final found = _match(first.values.map((v) => v.$2), text, words, known);
      if (found.length == 1 && !varying.contains(found.single.course)) {
        matches = found;
        source = first[found.single.course]!.$1;
      } else if (found.isNotEmpty &&
          _isCourseQuestion(text, words, found.first, isOtherTopic, known)) {
        if (program == null) return _askProgram;
        return AssistantReply(
          'Bu ders ${program.name} planında görünmüyor. Başka bölümden '
          'soruyorsan o bölümü seç.',
          title: found.first.course.name,
          source: _source(program),
          programId: program.id,
        );
      }
    }
    if (matches.isNotEmpty &&
        _isCourseQuestion(text, words, matches.first, isOtherTopic, known)) {
      if (matches.length > 1) {
        return AssistantReply(
          'Hangi dersi soruyorsun?',
          suggestions: [
            for (final m in matches.take(5)) '${m.code} ${m.course.name}',
          ],
          programId: source?.id,
        );
      }
      return _describe(matches.single, source!, question, text, now);
    }
    return _plan(text, named ?? chosen, named != null, isOtherTopic);
  }

  static const _askProgram = AssistantReply(
    'Ders planı ve AKTS bölüme göre değişiyor. Bölümünü bir kez seç, sorunu '
    'hemen cevaplayayım.',
    title: 'Hangi bölümdesin?',
    asksProgram: true,
  );

  /// Ders adı geçse de soru derse dair olmalı: konu, AKTS, ortalama ya da
  /// yalnızca dersin adı.
  bool _isCourseQuestion(
    String text,
    List<String> words,
    PlannedCourse match,
    bool isOtherTopic,
    Set<String> known,
  ) {
    final name = _names[match.course]!;
    if (_hasCode(match.code, text)) return true;
    final hits = name.words.where(known.contains).length;
    if (_asks(text, words)) {
      // "Matematik kaç AKTS": tek kelimelik ders, kısa soruda yeter.
      return !isOtherTopic ||
          hits > 1 ||
          (hits == name.words.length && words.length <= 5);
    }
    return !isOtherTopic && hits > 0 && hits + 1 >= words.length;
  }

  /// Tek derse ait kodlar (MBM203); "USD" gibi ortak kodlar değil.
  bool _hasCode(String code, String text) =>
      _codes
          .putIfAbsent(code, () {
            final plain = AssistantModel.simplify(code).replaceAll(' ', '');
            if (!RegExp(r'^[a-z]+\d{3}$').hasMatch(plain)) return null;
            final digits = plain.indexOf(RegExp(r'\d'));
            return RegExp(
              '\\b${plain.substring(0, digits)} ?${plain.substring(digits)}\\b',
            );
          })
          ?.hasMatch(text) ??
      false;

  static bool _asks(String text, List<String> words) =>
      _asksTopics.hasMatch(text) ||
      _asksFacts.hasMatch(text) ||
      (_asksAverage.hasMatch(text) && words.any(_points.containsKey));

  /// En iyi eşleşen dersler; eşitlikte hepsi.
  List<PlannedCourse> _match(
    Iterable<PlannedCourse> courses,
    String text,
    List<String> words,
    Set<String> known,
  ) {
    final numbers = words.where(_romans.contains).toSet();
    var best = 0.0;
    var found = <PlannedCourse>[];
    for (final c in courses) {
      final score = _hasCode(c.code, text)
          ? 3.0
          : _names[c.course]!.score(words, known, numbers);
      if (score == 0 || score < best) continue;
      if (score > best) {
        best = score;
        found = [];
      }
      if (!found.any((f) => f.course == c.course)) found.add(c);
    }
    return found;
  }

  StudyProgram? _programIn(List<String> words) {
    StudyProgram? best;
    var size = 0;
    for (final p in catalog.programs) {
      final tokens = _programWords[p]!;
      final length = tokens.join().length;
      if (length > size &&
          tokens.isNotEmpty &&
          tokens.every((t) => words.any((w) => _sameWord(t, w)))) {
        best = p;
        size = length;
      }
    }
    return best;
  }

  AssistantReply? _plan(
    String text,
    StudyProgram? program,
    bool isNamed,
    bool isOtherTopic,
  ) {
    if (!_asksPlan.hasMatch(text) ||
        RegExp(r'\b(ne zaman|alabil\w*|sec\w*)\b').hasMatch(text)) {
      return null;
    }
    final match = _termNumber.firstMatch(text);
    if (match == null && (!isNamed || isOtherTopic)) return null;
    if (program == null) return _askProgram;
    final number = match == null
        ? null
        : _ordinals[match[1]] ?? int.parse(match[1]!);
    final terms = match == null
        ? {for (final c in program.courses) c.term}
        : match[2] == 'sinif'
        ? {number! * 2 - 1, number * 2}
        : {number!};
    final courses = program.courses.where((c) => terms.contains(c.term));
    if (courses.isEmpty) {
      return AssistantReply(
        '${program.name} planında bu dönem için ders görünmüyor.',
        title: 'Ders planı',
        source: _source(program),
        programId: program.id,
      );
    }
    String list(bool isRequired) => [
      for (final term in terms.toList()..sort())
        if (courses.where((c) => c.term == term && c.isRequired == isRequired)
            case final rows when rows.isNotEmpty) ...[
          '${_termName(term)}${isRequired ? '' : ' seçmeli havuzu'}',
          for (final c in rows)
            '• ${c.course.name} (${c.code}, ${_number(c.ects)} AKTS)',
          '',
        ],
    ].join('\n').trim();
    final required = list(true), elective = list(false);
    return AssistantReply(
      required.isEmpty ? elective : required,
      title: '${program.name} dersleri',
      detail: required.isEmpty || elective.isEmpty ? null : elective,
      source: _source(program),
      programId: program.id,
    );
  }

  AssistantReply _describe(
    PlannedCourse planned,
    StudyProgram program,
    String question,
    String text,
    DateTime now,
  ) {
    final course = planned.course;
    final asksTopics = _asksTopics.hasMatch(text);
    final week = _weekAnswer(planned, text, now);
    final weeks = [
      for (final (i, topic) in course.weeks.indexed) '${i + 1}. hafta: $topic',
    ].join('\n');
    final year = course.weeksYear;
    final weeksNote = weeks.isEmpty
        ? 'Haftalık konuları Ders Bilgi Paketi\'ne girilmemiş.'
        : 'Konular $year-${year! + 1} planından; hoca farklı sırayla '
              'işleyebilir.';
    final showWeeks = asksTopics && week == null && weeks.isNotEmpty;
    return AssistantReply(
      [
        '${program.name} · ${_termName(planned.term)}\n'
            '${planned.isRequired ? 'Zorunlu' : 'Seçmeli'} · '
            '${_number(planned.ects)} AKTS',
        if (course.prerequisite case final pre?)
          'Bilgi paketinde yazan ön koşul: $pre',
        if (course.midtermPercent case final percent?)
          'Ara sınavın nota etkisi: %${_number(percent)}',
        ?week,
        if (showWeeks) weeks,
        if (asksTopics) weeksNote,
      ].join('\n\n'),
      title: '${planned.code} ${course.name}',
      comment: _effect(planned, question, text),
      detail: showWeeks || weeks.isEmpty ? null : '$weeks\n\n$weeksNote',
      source: _source(program),
      programId: program.id,
    );
  }

  AssistantSource _source(StudyProgram program) => AssistantSource(
    doc: 'Ders Bilgi Paketi',
    article: '${program.year} ders planı',
    url: program.url,
  );

  /// "5. hafta" ya da "bu hafta" sorulduysa o haftanın konusu.
  String? _weekAnswer(PlannedCourse planned, String text, DateTime now) {
    final weeks = planned.course.weeks;
    if (weeks.isEmpty) return null;
    String topic(int week, String label) => week < 1 || week > weeks.length
        ? 'Planda ${weeks.length} hafta var; $label için konu yazmıyor.'
        : '$label ($week. hafta): ${weeks[week - 1]}';
    final asked = RegExp(r'\b(\d{1,2}) hafta').firstMatch(text);
    if (asked != null) {
      final week = int.parse(asked[1]!);
      return week < 1 || week > weeks.length
          ? 'Planda ${weeks.length} hafta var; $week. hafta yok.'
          : '$week. hafta: ${weeks[week - 1]}';
    }
    final next = text.contains('gelecek hafta') || text.contains('haftaya');
    if (!next && !text.contains('bu hafta')) return null;
    final today = DateTime.utc(now.year, now.month, now.day);
    for (final d in knowledge.calendar) {
      if (!d.title.startsWith('Eğitim-Öğretim')) continue;
      final start = DateTime.utc(d.start.year, d.start.month, d.start.day);
      final end = DateTime.utc(d.end.year, d.end.month, d.end.day);
      if (today.isBefore(start) || today.isAfter(end)) continue;
      final isFall = d.term.contains('Güz');
      if (planned.term != 0 && planned.term.isOdd != isFall) {
        return 'Bu ders ${isFall ? 'bahar' : 'güz'} döneminde okutuluyor, şu '
            'an işlenmiyor.';
      }
      final week = today.difference(start).inDays ~/ 7 + 1;
      return next ? topic(week + 1, 'Gelecek hafta') : topic(week, 'Bu hafta');
    }
    return 'Şu an ders dönemi değil.';
  }

  /// "FF alırsam ortalamam ne olur": bu dersin AGNO'ya etkisi.
  String? _effect(PlannedCourse planned, String question, String text) {
    if (!_asksAverage.hasMatch(text)) return null;
    final letter = text.split(' ').where(_points.containsKey).firstOrNull;
    if (letter == null) return null;
    final gpa = Assistant.gpaIn(question);
    final total = RegExp(r'\b(\d{2,3}) (akts|kredi)').firstMatch(text);
    if (gpa == null || total == null) {
      return 'Ortalamanı ve şimdiye kadarki toplam AKTS\'ni de yazarsan '
          'hesaplarım. Örnek: "2.50 ortalamam, 90 AKTS\'im var, '
          '${planned.course.name} dersinden ${letter.toUpperCase()} alırsam '
          'ortalamam ne olur?"';
    }
    final ects = int.parse(total[1]!);
    final after =
        (gpa * ects + _points[letter]! * planned.ects) / (ects + planned.ects);
    return 'Bu dersi ilk kez alıyorsan: $ects AKTS\'de ${gpa.toStringAsFixed(2)} '
        'olan ortalaman, ${letter.toUpperCase()} ile yaklaşık '
        '${after.toStringAsFixed(2)} olur. Tekrar alıyorsan eski notun silinir, '
        'sonuç değişir.';
  }

  static String _termName(int term) =>
      term == 0 ? 'Yarıyılı yazmıyor' : '$term. yarıyıl';

  static String _number(num n) =>
      n == n.roundToDouble() ? '${n.round()}' : '$n';
}

List<String> _tokens(String name) => [
  for (final w in AssistantModel.simplify(name).split(' '))
    if (w.isNotEmpty && !_fillers.contains(w)) _roman[w] ?? w,
];

/// Ekli hâlleri de tanır: "yapıları" ile "yapılarında", "grafiği" ile
/// "grafikte".
bool _sameWord(String token, String word) {
  if (token == word) return true;
  if (token.length < 4 || word.length < 4) return false;
  final stem = token.length > 6 ? token.length - 2 : token.length - 1;
  return word.startsWith(token.substring(0, stem < 4 ? 4 : stem));
}

class _CourseName {
  _CourseName(Course course)
    : words = [
        for (final t in _tokens(course.name))
          if (!_romans.contains(t)) t,
      ],
      _number = _tokens(course.name).where(_romans.contains).firstOrNull;

  final List<String> words;
  final String? _number;

  late final int _length = words.join().length;

  /// 0: ilgisiz. Adın tamamı 1'den, bir kısmı 0.5'ten başlar.
  double score(List<String> asked, Set<String> known, Set<String> numbers) {
    if (words.isEmpty) return 0;
    if (numbers.isNotEmpty && _number != null && !numbers.contains(_number)) {
      return 0;
    }
    final found = words.where(known.contains).toList();
    final share = found.join().length / _length;
    if (share < 0.5 || (found.length < 2 && share < 1)) return 0;
    // Ders adının kelimeleri soruda yan yana olmalı.
    final places = [
      for (final t in found) asked.indexWhere((w) => _sameWord(t, w)),
    ]..sort();
    if (places.last - places.first > found.length) return 0;
    if (found.length > 1 && places.toSet().length < found.toSet().length) {
      return 0;
    }
    return share + found.length / 100;
  }
}
