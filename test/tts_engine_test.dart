import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/core/device/device_services.dart';

const _samsung = 'com.samsung.SMT';
const _google = 'com.google.android.tts';
const _broken = 'bozuk.motor';

/// Seçili motoru Samsung olan telefonu taklit eder; konuşurken kullanılan
/// motoru ve dili döndürür.
Future<({String engine, String? language, List<String> tried})> _configure({
  required List<String> engines,
  required Set<String> turkish,
}) async {
  var engine = _samsung;
  String? language;
  final tried = <String>[];
  const channel = MethodChannel('flutter_tts');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    switch (call.method) {
      case 'isLanguageAvailable':
        return turkish.contains(engine);
      case 'getDefaultEngine':
        return _samsung;
      case 'getEngines':
        return engines;
      case 'setEngine':
        tried.add(call.arguments as String);
        engine = call.arguments as String;
        if (engine == _broken) throw PlatformException(code: 'TtsError');
      case 'setLanguage':
        if (turkish.contains(engine)) language = call.arguments as String;
    }
    return 1;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  await FlutterTtsBackend().configure(
    language: 'tr-TR',
    speechRate: 0.5,
    pitch: 1,
    volume: 1,
  );
  return (engine: engine, language: language, tried: tried);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('seçili motor Türkçe bilmiyorsa bilen motora geçilir', () async {
    final result = await _configure(
      engines: [_samsung, _broken, _google],
      turkish: {_google},
    );
    expect(result.engine, _google);
    expect(result.language, 'tr-TR');
  });

  test('seçili motor Türkçe biliyorsa değiştirilmez', () async {
    final result = await _configure(
      engines: [_samsung, _google],
      turkish: {_samsung, _google},
    );
    expect(result.tried, isEmpty);
    expect(result.language, 'tr-TR');
  });

  test('hiçbir motor Türkçe bilmiyorsa seçili motora dönülür', () async {
    final result = await _configure(
      engines: [_samsung, _google],
      turkish: const {},
    );
    expect(result.engine, _samsung);
  });
}
