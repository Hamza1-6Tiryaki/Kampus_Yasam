import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/services/services.dart';

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// Küçük, elle yazılmış plan: beklenen sonuçlar gerçek veriye bağlı değildir.
final _catalog = CourseCatalog.fromJson({
  'courses': [
    {
      'name': 'Veri Yapıları ve Algoritmalar',
      'weeks': [for (var i = 1; i <= 14; i++) 'konu $i'],
      'year': 2026,
      'mid': 40,
    },
    {'name': 'Fizik I'},
    {'name': 'Fizik II'},
    {
      'name': 'Lineer Cebir',
      'weeks': ['matrisler'],
      'year': 2024,
    },
    {'name': 'Anatomi'},
  ],
  'programs': [
    {
      'id': 'b',
      'name': 'Bilgisayar Mühendisliği',
      'faculty': 'Mühendislik Fakültesi',
      'year': '2026-2027',
      'plan': [
        [0, 3, 5, 1, 'MBM203'],
        [1, 1, 6, 1, 'FFZ121'],
        [2, 2, 6, 1, 'FFZ122'],
        [3, 2, 5, 0, 'FMT162'],
      ],
    },
    {
      'id': 'f',
      'name': 'Fizik',
      'faculty': 'Fen Fakültesi',
      'year': '2025-2026',
      'plan': [
        [0, 5, 4, 0, 'FVB104'],
        [1, 1, 7, 1, 'FFZ109'],
        [4, 1, 3, 1, 'TIP101'],
      ],
    },
    {
      'id': 'h',
      'name': 'Hemşirelik',
      'faculty': 'Hemşirelik Fakültesi',
      'year': '2026-2027',
      'plan': [
        [4, 1, 8, 1, 'HEM101'],
      ],
    },
  ],
});

void main() {
  final knowledge = AssistantKnowledge.fromJson(
    _json(AppConfig.assistantKnowledgeAsset),
  );
  final assistant = Assistant(
    AssistantModel.fromJson(_json(AppConfig.assistantModelAsset)),
    knowledge,
    courses: CourseAdvisor(_catalog, knowledge),
  );
  AssistantReply ask(String question, {String? program = 'b', DateTime? at}) =>
      assistant.reply(
        question,
        now: at ?? DateTime(2026, 12, 28),
        programId: program,
      );

  test('ders adı, eki ve koduyla bulunur; kod ve AKTS bölüme göredir', () {
    for (final question in [
      'veri yapıları kaç akts',
      "Veri Yapıları'nın kredisi ne",
      'mbm203',
      'MBM 203 kaç kredi',
    ]) {
      final reply = ask(question);
      expect(reply.title, 'MBM203 Veri Yapıları ve Algoritmalar');
      expect(reply.text, contains('3. yarıyıl\nZorunlu · 5 AKTS'));
      expect(reply.text, contains('%40'));
      expect(reply.detail, contains('14. hafta: konu 14'));
      expect(reply.source!.url, contains('/birimDetay/b/'));
    }
    expect(ask('veri yapıları kaç akts', program: 'f').title, contains('FVB'));
    expect(ask('fizik 2 kaç akts').title, 'FFZ122 Fizik II');
    expect(ask('fizik kaç akts').suggestions, [
      'FFZ121 Fizik I',
      'FFZ122 Fizik II',
    ]);
  });

  test('haftanın konusu takvimden hesaplanır', () {
    expect(
      ask('veri yapılarında 5. hafta konusu').text,
      contains('5. hafta: konu 5'),
    );
    expect(
      ask('veri yapılarında 6. haftada ne var').text,
      contains('6. hafta: konu 6'),
    );
    const week = 'veri yapılarında bu hafta ne işleniyor';
    expect(ask(week).text, contains('Bu hafta (14. hafta): konu 14'));
    expect(
      ask(week, at: DateTime(2026, 9, 28)).text,
      contains('Bu hafta (1. hafta): konu 1'),
    );
    expect(ask(week, at: DateTime(2027, 1, 10)).text, contains('ders dönemi'));
    expect(
      ask('lineer cebirde bu hafta ne işleniyor').text,
      contains('bahar döneminde okutuluyor'),
    );
    expect(ask('lineer cebir konuları').text, contains('2024-2025 planından'));
    expect(ask('fizik 1 konuları').text, contains('girilmemiş'));
  });

  test('bölüm bilinmiyorsa sorulur, soruda geçen bölüm yeter', () {
    expect(ask('veri yapıları kaç akts', program: null).asksProgram, isTrue);
    expect(
      ask('3. yarıyılda hangi dersler var', program: null).asksProgram,
      isTrue,
    );
    // Tek bölümde okutulan derste sormaya gerek yok.
    expect(ask('lineer cebir kaç akts', program: null).programId, 'b');
    final plan = ask(
      'bilgisayar mühendisliği 1. sınıf dersleri neler',
      program: 'f',
    );
    expect(plan.programId, 'b');
    expect(plan.text, contains('Fizik I (FFZ121, 6 AKTS)'));
    expect(plan.text, isNot(contains('Lineer')));
    expect(plan.detail, contains('Lineer Cebir'));
    expect(ask('anatomi kaç akts').text, contains('planında görünmüyor'));
  });

  test('harf notunun ortalamaya etkisi hesaplanır', () {
    // (2.50*90 + 0*5) / 95 = 2.368
    expect(
      ask(
        'ortalamam 2.50 90 akts tamamladım veri yapılarından ff alırsam '
        'ortalamam ne olur',
      ).comment,
      contains('2.37'),
    );
    expect(
      ask('veri yapılarından ff alırsam ortalamam düşer mi').comment,
      contains('toplam AKTS'),
    );
  });

  test('devamsızlık sorusundaki sayı ders numarası sanılmaz', () {
    final reply = ask('fizik dersinden 2 hafta kaçırdım kalır mıyım');
    expect(reply.programId, isNull);
    expect([
      reply.title,
      for (final c in reply.choices) c.title,
    ], contains('Devamsızlık hakkı'));
  });

  test('yönetmelik soruları ders sanılmaz', () {
    for (final (question, title) in [
      ('mezuniyet için kaç akts lazım', 'Mezuniyet şartı'),
      ('yaz okulunda kaç akts alabilirim', 'Yaz okulunda kaç ders?'),
      ('fizik vizesine raporluydum giremedim', 'Mazeret sınavı'),
      ('dersler ne zaman başlıyor', 'Derslerin başlangıcı ve bitişi'),
    ]) {
      expect(ask(question).title, title, reason: question);
    }
  });

  test('gerçek ders dosyası eksiksiz ve tutarlıdır', () {
    final bytes = File(AppConfig.coursesAsset).readAsBytesSync();
    final catalog = CourseCatalog.fromJson(
      jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>,
    );
    expect(catalog.programs.length, greaterThan(120));
    expect(
      catalog.programs.map((p) => p.id).toSet().length,
      catalog.programs.length,
    );
    for (final program in catalog.programs) {
      expect(program.name, isNotEmpty);
      for (final c in program.courses) {
        expect(c.course.name, isNotEmpty, reason: program.name);
        expect(c.course.name, isNot(contains('[')), reason: program.name);
        expect(c.ects, inInclusiveRange(0, 60), reason: c.course.name);
        expect(c.term, inInclusiveRange(0, 12), reason: c.course.name);
        expect(c.course.weeks.isEmpty, c.course.weeksYear == null);
      }
    }
    final computer = catalog.byId('1765')!;
    expect(computer.name, 'Bilgisayar Mühendisliği');
    // Ortak derste her bölümün kendi haftalık planı kullanılır.
    final structures = computer.courses.firstWhere((c) => c.code == 'MBM203');
    expect(structures.course.weeksYear, 2026);
    expect(structures.course.weeks[13], startsWith('Algoritma Analizi'));
    num required(int term) => computer.courses
        .where((c) => c.term == term && c.isRequired)
        .fold(0, (sum, c) => sum + c.ects);
    // Sitedeki "Toplam Zorunlu" satırlarıyla aynı.
    expect([for (var t = 1; t <= 4; t++) required(t)], [30, 30, 30, 30]);
  });
}
