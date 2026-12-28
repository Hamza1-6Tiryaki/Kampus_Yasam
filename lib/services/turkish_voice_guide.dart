import '../contracts/contracts.dart';

/// Telefonun ses motoru; gerçeği [FlutterTtsBackend].
abstract interface class TtsBackend {
  Future<void> configure({
    required String language,
    required double speechRate,
    required double pitch,
    required double volume,
  });
  Future<void> speak(String text);
  Future<void> stop();
}

/// Türkçe sesli yönlendirme. Aynı cümle kısa sürede yinelenirse okunmaz.
class TurkishVoiceGuide implements VoiceGuide {
  TurkishVoiceGuide(this._backend, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const repeatWindow = Duration(seconds: 3);

  final TtsBackend _backend;
  final DateTime Function() _clock;
  bool _configured = false;
  String? _lastText;
  DateTime? _lastAt;

  @override
  Future<void> speak(String text) async {
    final sentence = text.trim();
    if (sentence.isEmpty) return;
    final now = _clock();
    if (_lastAt case final lastAt?
        when sentence == _lastText &&
            now.difference(lastAt).abs() < repeatWindow) {
      return;
    }
    if (!_configured) {
      await _backend.configure(
        language: 'tr-TR',
        speechRate: 0.5,
        pitch: 1,
        volume: 1,
      );
      _configured = true;
    }
    _lastText = sentence;
    _lastAt = now;
    await _backend.speak(sentence);
  }

  @override
  Future<void> stop() async {
    _lastText = null;
    _lastAt = null;
    await _backend.stop();
  }
}
