import '../contracts/contracts.dart';
import 'assistant.dart';
import 'assistant_model.dart';

const _numbers = {
  'bir': 1, 'iki': 2, 'uc': 3, 'dort': 4, 'bes': 5, 'alti': 6, //
  'yedi': 7, 'sekiz': 8, 'dokuz': 9, 'on': 10,
};
const _number = r'(\d{1,3}|bir|iki|uc|dort|bes|alti|yedi|sekiz|dokuz|on)';

int _parse(String text) => _numbers[text] ?? int.parse(text);

/// Asistanın yorumu: soruda geçen ortalama, AKTS, gün ve haftayı kurala uygular.
/// Söylenmeyeni varsaymaz ("... ise" der); bir şey bulamazsa konunun genel
/// tavsiyesini verir.
String? commentOn(
  AssistantTopic topic,
  String question, {
  required DateTime now,
  required AssistantKnowledge knowledge,
}) {
  final text = AssistantModel.simplify(question);
  final today = DateTime.utc(now.year, now.month, now.day);
  final gpa = Assistant.gpaIn(question);
  final comment = switch (topic.id) {
    'mazeret' => _deadline(text, today, 'Mazeretin'),
    'itiraz' => _deadline(text, today, 'Notun'),
    'devamsizlik' => _absence(text, today, knowledge),
    'kayit_dondurma' => _freeze(today, knowledge),
    'mezuniyet' => _graduation(text, gpa),
    'yaz_okulu' => _summerLoad(text),
    _ => gpa == null ? null : _gpa(topic.id, gpa),
  };
  final body = comment ?? topic.tip;
  if (body == null) return null;
  final worried = RegExp(
    r'\b(nap\w*|ne yap\w*|yandim|bittim|mahvoldum|kork\w*|stres\w*|panik\w*|acil|imdat)\b',
  ).hasMatch(text);
  return worried ? 'Panik yapma, sırayla bakalım. $body' : body;
}

String _two(double n) => n.toStringAsFixed(2);

String? _gpa(String topic, double gpa) {
  final g = _two(gpa);
  String missing(double limit) => _two(limit - gpa);
  return switch (topic) {
    'agno_dusuk' =>
      gpa >= 2
          ? 'Ortalaman $g ise barajın üstündesin; bu kısıt sana uygulanmaz.'
          : 'Ortalaman $g ise baraja ${missing(2)} puan var. En hızlı, AKTS\'si '
                'yüksek FF\'leri düzelterek yükselir: tekrar ettiğin derste son '
                'notun geçerli.',
    'cap' =>
      gpa >= 2.8
          ? 'Ortalaman $g ise not şartı tamam. Asıl belirleyici ilk %20 ya da '
                'taban puan; ikisinden biri tutuyorsa başvur.'
          : gpa >= 2.5
          ? 'Ortalaman $g ise ÇAP için ${missing(2.8)} puan eksik, ama yandalın '
                'not şartı (2.50) tutuyor. Önce yandalı düşünebilirsin.'
          : 'Ortalaman $g ise ÇAP için ${missing(2.8)} puan eksik. Şimdilik '
                'ortalamanı yükseltmeye odaklan.',
    'yandal' =>
      gpa >= 2.5
          ? 'Ortalaman $g ise not şartı tamam. '
                '${gpa < 2.6 ? 'Yalnız sınıra yakınsın: 2.40\'ın altına düşersen kaydın silinir.' : 'Kalan dersin yoksa başvurabilirsin.'}'
          : 'Ortalaman $g ise başvuru için ${missing(2.5)} puan eksik.',
    'yatay_gecis' =>
      gpa >= 2.7
          ? 'Ortalaman $g ise dört yıllık bölümlerde not şartı her iki yolda da '
                'tutuyor. Kontenjan az ve sıralama var; ne kadar yüksekse o kadar '
                'iyi.'
          : gpa >= 2.6
          ? 'Ortalaman $g ise başka üniversiteden geçişte ve kurum içinde 3-4. '
                'yarıyıla not şartı tutuyor; 5-6. yarıyıl için ${missing(2.7)} '
                'puan eksik.'
          : gpa >= 2.4
          ? 'Ortalaman $g ise başka üniversiteden Atatürk\'e geçişte not şartı '
                'tutuyor, dört yıllık bölümler arası kurum içi geçişte tutmuyor.'
          : 'Ortalaman $g ise not şartı tutmuyor. Başka üniversiteden '
                'geliyorsan giriş puanının taban puana yetip yetmediğine bak; o '
                'yolda ortalama aranmıyor.',
    'dc_dd' =>
      gpa >= 2
          ? 'Ortalaman $g ise mezuniyette DC ve DD seni tutmaz. Bütünlemeye '
                'yalnızca ortalamanı yükseltmek için ve kendine güveniyorsan gir.'
          : 'Ortalaman $g ise DC ve DD mezuniyette sayılmaz; önce ortalamayı '
                '2.00\'a çıkarmak gerek. Bütünleme burada işe yarayabilir.',
    _ => null,
  };
}

String? _graduation(String text, double? gpa) {
  final ects = RegExp(r'\b(\d{2,3}) (akts|kredi)').firstMatch(text);
  final done = ects == null ? null : int.parse(ects[1]!);
  if (gpa == null && done == null) return null;
  return [
    if (gpa != null)
      gpa >= 2
          ? 'Ortalaman ${_two(gpa)} ise not şartı tamam.'
          : 'Ortalaman ${_two(gpa)} ise ${_two(2 - gpa)} puan eksik; bütün '
                'derslerin bittiyse AGNO baraj sınavı tam sana göre.',
    if (done != null)
      done >= 240
          ? '$done AKTS dört yıllık lisans için yeterli.'
          : done >= 120
          ? '$done AKTS ön lisans için yeterli; dört yıllık lisansta '
                '${240 - done} AKTS daha lazım.'
          : '$done AKTS ile ön lisansta ${120 - done}, dört yıllık lisansta '
                '${240 - done} AKTS daha lazım.',
  ].join(' ');
}

String? _summerLoad(String text) {
  final match = RegExp(r'\b(\d{1,2}) akts').firstMatch(text);
  if (match == null) return null;
  final ects = int.parse(match[1]!);
  if (ects == 20) return '20 AKTS tam sınırda; alabilirsin.';
  return ects < 20
      ? '$ects AKTS sınırın içinde; ${20 - ects} AKTS daha yerin var.'
      : '$ects AKTS sınırı ${ects - 20} aşıyor. Hepsi tek dersse ya da '
            'mezuniyetine bir ders kalıyorsa istisna var; değilse birini bırak.';
}

/// "3 gün önce", "dün", "geçen hafta": üç iş gününün ne kadarı geçti?
String? _deadline(String text, DateTime today, String what) {
  final match = RegExp(
    '\\b$_number (gun|hafta) (once|oldu|gecti)\\b',
  ).firstMatch(text);
  final days = match != null
      ? _parse(match[1]!) * (match[2] == 'hafta' ? 7 : 1)
      : RegExp(r'\bdun\b').hasMatch(text)
      ? 1
      : RegExp(r'\bgecen hafta\b').hasMatch(text)
      ? 7
      : null;
  if (days == null) return null;
  // "Dün rapor aldım": rapor alınmış, bittiği söylenmemiş.
  if (what == 'Mazeretin' &&
      RegExp(r'\brapor\w* (al|yaz|ver)').hasMatch(text) &&
      !RegExp(r'\b(bitti|doldu|sona erdi)\b').hasMatch(text)) {
    return 'Süre raporu aldığın gün değil, raporun bittiği günden sonra '
        'başlar. Yine de bekleme; belgen hazırsa hemen başvur.';
  }
  var used = 0;
  for (var i = 0; i < days && used < 4; i++) {
    if (_isWorkday(today.subtract(Duration(days: i)))) used++;
  }
  final event = what == 'Notun' ? 'açıklandıysa' : 'bittiyse';
  final when = '$what $days gün önce $event';
  if (used > 3) {
    return '$when 3 iş günü dolmuş görünüyor. Yine de hemen fakültene sor: '
        'süreyi onlar kesin hesaplar, araya resmî tatil girmiş olabilir.';
  }
  return used == 3
      ? '$when bugün son gün olabilir. Beklemeden bugün başvur.'
      : '$when yaklaşık ${3 - used} iş günün daha var. Son güne bırakma, '
            'belgelerini bugün hazırla.';
}

String? _absence(String text, DateTime today, AssistantKnowledge knowledge) {
  final match = RegExp(
    '\\b$_number hafta(dir)?\\b(?! (once|sonra|var|kaldi))',
  ).firstMatch(text);
  final term = _lessons(knowledge).where((d) => !d.end.isBefore(today));
  if (match == null || term.isEmpty) return null;
  final missed = _parse(match[1]!);
  final weeks = ((term.first.end.difference(term.first.start).inDays + 1) / 7)
      .round();
  if (missed == 0 || missed > weeks) return null;
  final percent = (100 * missed / weeks).round();
  final result = missed * 5 > weeks
      ? 'sınırı aşmış görünüyorsun. Yoklama kaydını hocandan bugün kontrol et; '
            'yanlış işlenen saat olabilir.'
      : 'hâlâ sınırın içindesin, ama en çok ${weeks ~/ 5} tam hafta kaçırabilirsin.';
  return 'Takvime göre dönem $weeks hafta; $missed hafta yaklaşık %$percent '
      'eder: $result';
}

/// Kayıt dondurma: dönemin ilk 10 iş günü geçti mi, sıradaki ne zaman?
String? _freeze(DateTime today, AssistantKnowledge knowledge) {
  for (final term in _lessons(knowledge)) {
    var last = term.start;
    for (var left = _isWorkday(last) ? 9 : 10; left > 0;) {
      last = last.add(const Duration(days: 1));
      if (_isWorkday(last)) left--;
    }
    if (last.isBefore(today)) continue;
    final range = Assistant.formatRange(term.start, last);
    return today.isBefore(term.start)
        ? 'Sağlık nedenin yoksa şu an başvuru zamanı değil; sıradaki pencere '
              'yaklaşık $range. Belgelerini o güne kadar hazırla.'
        : 'Şu an başvuru penceresi açık: yaklaşık $range. Bekleme.';
  }
  return null;
}

bool _isWorkday(DateTime day) => day.weekday <= DateTime.friday;

/// Derslerin olduğu dönemler, eskiden yeniye (UTC gün).
Iterable<AcademicDate> _lessons(AssistantKnowledge knowledge) => knowledge
    .calendar
    .where((d) => d.title.startsWith('Eğitim-Öğretim'))
    .map(
      (d) => AcademicDate(
        title: d.title,
        term: d.term,
        start: DateTime.utc(d.start.year, d.start.month, d.start.day),
        end: DateTime.utc(d.end.year, d.end.month, d.end.day),
      ),
    );
