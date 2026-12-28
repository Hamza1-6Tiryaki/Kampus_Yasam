import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/services/services.dart';

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

void main() {
  final knowledge = AssistantKnowledge.fromJson(
    _json(AppConfig.assistantKnowledgeAsset),
  );
  final model = AssistantModel.fromJson(_json(AppConfig.assistantModelAsset));
  final assistant = Assistant(model, knowledge);
  final now = DateTime(2026, 12, 28, 10);
  AssistantReply about(String topic, [String question = '', DateTime? at]) =>
      assistant.answer(
        knowledge.topics[topic]!,
        now: at ?? now,
        question: question,
      );

  test('telefondaki ağ, eğitim betiğiyle aynı sonucu verir', () {
    final fixture = _json('test/support/asistan_ornek.json');
    for (final item in fixture['items'] as List) {
      final row = item as Map<String, dynamic>;
      final (label, p) = model.classify(row['text'] as String).first;
      expect(label, row['label'], reason: row['text'] as String);
      expect(p, closeTo(row['p'] as num, 1e-3));
    }
    expect(model.classify(' ?! '), isEmpty);
  });

  test('ağın bütün konularının cevabı ya da bilinçli karşılığı vardır', () {
    expect(model.labels.toSet(), {
      ...knowledge.topics.keys,
      'bilinmeyen',
      'sohbet',
    });
    final places = {
      for (final p
          in jsonDecode(File(AppConfig.seedPlacesAsset).readAsStringSync())
              as List)
        (p as Map<String, dynamic>)['id'],
    };
    for (final unit in knowledge.units.values) {
      if (unit.placeId != null) expect(places, contains(unit.placeId));
    }
    for (final topic in knowledge.topics.values) {
      final reply = about(topic.id);
      expect(reply.text, isNotEmpty, reason: topic.id);
      expect(
        reply.source != null || reply.unit != null || reply.asksFaculty,
        isTrue,
        reason: '${topic.id}: kaynak ya da birim olmalı',
      );
      if (topic.unitId case final id? when id != AssistantTopic.ownFaculty) {
        expect(knowledge.units, contains(id));
      }
    }
  });

  test('sunumdaki sorular doğru konuya gider', () {
    for (final (question, title) in [
      ('hocam raporluydum vizeye giremedim napcam', 'Mazeret sınavı'),
      ('Raporluydum, vizeye giremedim', 'Mazeret sınavı'),
      ('Finaller ne zaman?', 'Final tarihleri'),
      ('Agnom 1.87, ders alabilir miyim?', "AGNO 2.00'ın altında"),
      ('ÇAP yapabilir miyim?', 'Çift anadal (ÇAP)'),
      ('devamsızlıktan kaldım mı', 'Devamsızlık hakkı'),
      ('final notuma itiraz edeceğim', 'Sınav notuna itiraz'),
      ('tek ders sınavı var mı', 'Tek ders sınavı'),
      ('ekle sil haftası ne zaman', 'Ders ekleme ve bırakma'),
      ('kaydımı dondurmak istiyorum', 'Kayıt dondurma'),
      ('Öğrenci belgesini nereden alırım?', 'Belge, harç ve diploma'),
    ]) {
      expect(assistant.reply(question, now: now).title, title);
    }
  });

  test('verimizde olmayan konuda cevap uydurmaz', () {
    for (final question in [
      'disiplin cezası aldım',
      'vizeler ne zaman',
      'yurt başvurusu nasıl yapılıyor',
      'kyk bursum ne zaman yatar',
    ]) {
      final reply = assistant.reply(question, now: now);
      expect(reply.source, isNull, reason: question);
      expect(reply.canAskStaff, isTrue, reason: question);
    }
  });

  test('kritik süre ve sınırlar resmî metindeki gibidir', () {
    for (final (topic, parts) in [
      ('mazeret', ['3 iş günü', 'quizde yok']),
      ('itiraz', ['3 iş günü', 'maddi hata']),
      ('yandal', ['2.50', '2.40']),
      ('cap', ['2.80', '%20', 'taban puan']),
      ('devamsizlik', ['%80', '%20']),
      ('yaz_okulu', ['20 AKTS']),
      ('kayit_dondurma', ['ilk 10 iş günü']),
      ('tek_ders', ['25 Ocak – 7 Şubat 2027']),
      ('ekle_sil', ['8 – 21 Şubat 2027']),
      ('kayit_kacirdim', ['15 – 21 Şubat 2027']),
      ('yatay_gecis', ['2.40', '2.60', '2.70', '18 – 27 Ocak 2027']),
    ]) {
      final reply = about(topic);
      for (final part in parts) {
        expect(reply.text, contains(part), reason: topic);
      }
      expect(reply.source!.url, startsWith('https://'), reason: topic);
    }
  });

  test('kısa cevap kısa kalır, ayrıntı onu tekrarlamaz', () {
    for (final topic in knowledge.topics.values) {
      expect(topic.text.length, lessThan(260), reason: topic.id);
      expect(topic.detail, isNot(topic.text));
    }
    expect(about('mazeret').detail, contains('ikinci hak verilmez'));
    expect(about('kayit_dondurma').detail, contains('dört dönem'));
  });

  test('yorum, sorudaki sayı ve güne göre hesaplanır', () {
    // 28 Aralık 2026 pazartesi.
    for (final (topic, question, part) in [
      ('yatay_gecis', 'agnom 2.40 geçebilir miyim', "Atatürk'e geçişte not"),
      ('yatay_gecis', 'agnom 2.39', 'not şartı tutmuyor'),
      ('yatay_gecis', 'agnom 2.60', '0.10 puan eksik'),
      ('yatay_gecis', 'agnom 2.70', 'her iki yolda da'),
      ('yatay_gecis', 'geçebilir miyim', 'Ortalamanı yazarsan'),
      ('agno_dusuk', 'agnom 1,87', '0.13 puan var'),
      ('cap', 'ortalamam 2.65', 'yandalın not şartı'),
      ('mezuniyet', '220 akts agnom 2.10', '20 AKTS daha'),
      ('yaz_okulu', '25 akts alsam', 'sınırı 5 aşıyor'),
      ('devamsizlik', 'iki hafta gelmedim', 'sınırın içindesin'),
      ('devamsizlik', '3 hafta gelmedim', 'aşmış görünüyorsun'),
      ('mazeret', 'dün raporum bitti', '2 iş günün daha'),
      // Cuma biten rapor: arada yalnızca pazartesi var.
      ('mazeret', 'raporum 3 gün önce bitti', '2 iş günün daha'),
      ('mazeret', 'dün rapor aldım', 'raporun bittiği günden sonra'),
      ('itiraz', 'notum 5 gün önce açıklandı', 'bugün son gün'),
      ('itiraz', 'geçen hafta açıklandı', 'dolmuş görünüyor'),
      ('kayit_dondurma', 'dondurmak istiyorum', '8 – 19 Şubat 2027'),
      ('mazeret', 'raporluydum napcam', 'Panik yapma'),
    ]) {
      expect(about(topic, question).comment, contains(part), reason: question);
    }
    // "14 haftalık dönem" ve "kaç hafta" kaçırılan süre değildir.
    final tip = about(
      'devamsizlik',
      '14 haftalık dönemde kaç hafta hakkım var',
    );
    expect(tip.comment, isNull);
    expect(about('belge').comment, isNull);
  });

  test('takvim süren, sıradaki ve sorulan dönemi bulur', () {
    expect(about('takvim_final').text, contains('4 – 17 Ocak 2027 (7 gün'));
    expect(
      about('takvim_final', 'bahar finalleri').text,
      contains('31 Mayıs – 13 Haziran 2027'),
    );
    expect(
      about('takvim_ders').text,
      contains('28 Eylül 2026 – 3 Ocak 2027 (şu an sürüyor'),
    );
    String finalsAt(DateTime at) => about('takvim_final', '', at).text;
    expect(finalsAt(DateTime(2027, 1, 3, 23, 59)), contains('yarın başlıyor'));
    expect(finalsAt(DateTime(2027, 1, 17, 23)), contains('bugün son gün'));
    expect(finalsAt(DateTime(2027, 1, 18)), contains('Bahar'));
    // Takvim bitince eski tarih gösterilmez.
    final over = about('takvim_final', '', DateTime(2028));
    expect(over.text, isNot(contains('2027')));
  });

  test('soruda geçen fakülte ve ortalama anlaşılır', () {
    final reply = about('mazeret', 'Mühendislikteyim raporum var');
    expect(reply.unit!.id, 'muhendislik');
    expect(reply.asksFaculty, isFalse);
    expect(about('mazeret', 'raporum var').asksFaculty, isTrue);
    for (final (text, gpa) in [
      ('agnom 1,87', 1.87),
      ('ortalama 3.1 olur mu', 3.1),
      ('4.00 üzerinden', 4.0),
      ('saat 12.30', null),
      ('2.12.2026 tarihinde', null),
      ('4.50 aldım', null),
      ('240 akts', null),
    ]) {
      expect(Assistant.gpaIn(text), gpa, reason: text);
    }
  });

  test('şart hesabı sınır değerlerde doğrudur', () {
    Map<String, bool> check(
      double gpa, {
      int? ects,
      bool passed = true,
      bool top = true,
      bool associate = false,
    }) => {
      for (final r in StudentStatus(
        gpa: gpa,
        ects: ects,
        isAssociate: associate,
        passedAll: passed,
        inTopFifth: top,
        lowLastTerm: false,
      ).check())
        r.title: r.ok,
    };
    const cap = 'Çift anadal başvurusu', yandal = 'Yandal başvurusu';
    expect(check(2.8)[cap], isTrue);
    expect(check(2.79)[cap], isFalse);
    expect(check(3.5, top: false)[cap], isFalse);
    expect(check(3.5, passed: false)[yandal], isFalse);
    expect(check(2.5, top: false)[yandal], isTrue);
    const transfer = 'Yatay geçiş (başka üniversiteden)';
    expect(check(2.4)[transfer], isTrue);
    expect(check(2.39)[transfer], isFalse);
    expect(check(2, ects: 240)['Mezuniyet'], isTrue);
    expect(check(1.99, ects: 240)['Mezuniyet'], isFalse);
    expect(check(3, ects: 239)['Mezuniyet'], isFalse);
    expect(check(3, ects: 120, associate: true)['Mezuniyet'], isTrue);
    expect(check(3)['Mezuniyet'], isFalse, reason: 'AKTS yazılmadı');
  });
}
