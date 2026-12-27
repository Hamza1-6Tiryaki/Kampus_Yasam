import 'package:flutter/services.dart';

import '../contracts/contracts.dart';

/// Ses motoru soyutlaması. Varsayılan uygulama [MethodChannelTtsBackend] ile
/// Android/iOS `flutter_tts` kanalına güvenli biçimde bağlanır; testlerde ve
/// sessiz modda [MemoryTtsBackend] kullanılabilir.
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

/// `flutter_tts` eklentisine veya özel Android TTS method kanalına bağlanan
/// güvenli arka uç. Eklenti henüz `pubspec.yaml`'a eklenmediyse ya da headless
/// test ortamında çalışıyorsa [MissingPluginException] yakalanır ve uygulama
/// asla çökmez.
class MethodChannelTtsBackend implements TtsBackend {
  MethodChannelTtsBackend({
    String channelName = 'flutter_tts',
    MethodChannel? channel,
  }) : _channel = channel ?? MethodChannel(channelName);

  final MethodChannel _channel;
  bool _available = true;

  /// Yerel TTS eklentisinin bu oturumda yanıt verip vermediğini gösterir.
  bool get isAvailable => _available;

  @override
  Future<void> configure({
    required String language,
    required double speechRate,
    required double pitch,
    required double volume,
  }) async {
    await _invokeSafe('setLanguage', language);
    await _invokeSafe('setSpeechRate', speechRate);
    await _invokeSafe('setPitch', pitch);
    await _invokeSafe('setVolume', volume);
    await _invokeSafe('awaitSpeakCompletion', false);
  }

  @override
  Future<void> speak(String text) async {
    await _invokeSafe('speak', text);
  }

  @override
  Future<void> stop() async {
    await _invokeSafe('stop');
  }

  Future<void> _invokeSafe(String method, [Object? arguments]) async {
    if (!_available) return;
    try {
      await _channel.invokeMethod<Object?>(method, arguments);
    } on MissingPluginException {
      _available = false;
    } on PlatformException {
      // Cihazda Türkçe TTS motoru kurulu değilse sessizce devam et.
    }
  }
}

/// Birim testleri ve sessiz hata ayıklama için seslendirilen metinleri bellekte
/// tutan arka uç.
class MemoryTtsBackend implements TtsBackend {
  final List<String> _spoken = <String>[];
  String? _language;
  double? _speechRate;
  double? _pitch;
  double? _volume;
  int _configureCount = 0;
  int _stopCount = 0;

  List<String> get spoken => List<String>.unmodifiable(_spoken);
  String? get language => _language;
  double? get speechRate => _speechRate;
  double? get pitch => _pitch;
  double? get volume => _volume;
  int get configureCount => _configureCount;
  int get stopCount => _stopCount;

  @override
  Future<void> configure({
    required String language,
    required double speechRate,
    required double pitch,
    required double volume,
  }) async {
    _language = language;
    _speechRate = speechRate;
    _pitch = pitch;
    _volume = volume;
    _configureCount++;
  }

  @override
  Future<void> speak(String text) async {
    _spoken.add(text);
  }

  @override
  Future<void> stop() async {
    _stopCount++;
  }

  void clear() {
    _spoken.clear();
    _stopCount = 0;
  }
}

/// Atatürk Üniversitesi kampüs rehberi için Türkçe sesli yönlendirme servisi.
///
/// - Varsayılan Türkçe ayarları: `tr-TR`, hız `0.50`, ton `1.0`, ses `1.0`.
/// - Akıllı tekilleştirme: aynı cümlenin [dedupWindow] (varsayılan 3 sn) içinde
///   tekrarlanmasını engelleyerek canlı sunumda kekelemeyi önler.
class TurkishVoiceGuide implements VoiceGuide {
  TurkishVoiceGuide({
    TtsBackend? backend,
    this.language = defaultLanguage,
    this.speechRate = defaultSpeechRate,
    this.pitch = defaultPitch,
    this.volume = defaultVolume,
    this.dedupWindow = defaultDedupWindow,
    DateTime Function()? clock,
  }) : _backend = backend ?? MethodChannelTtsBackend(),
       _clock = clock ?? (() => DateTime.now().toUtc());

  static const String defaultLanguage = 'tr-TR';
  static const double defaultSpeechRate = 0.50;
  static const double defaultPitch = 1.0;
  static const double defaultVolume = 1.0;
  static const Duration defaultDedupWindow = Duration(seconds: 3);

  final TtsBackend _backend;
  final String language;
  final double speechRate;
  final double pitch;
  final double volume;
  final Duration dedupWindow;
  final DateTime Function() _clock;

  bool _configured = false;
  bool _enabled = true;
  String? _lastSpokenText;
  DateTime? _lastSpokenAt;

  TtsBackend get backend => _backend;
  bool get isEnabled => _enabled;

  /// Sesli yönlendirmeyi açar veya kapatır. Kapatıldığında devam eden konuşmayı
  /// durdurur.
  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
    if (!enabled) {
      await stop();
    }
  }

  /// TTS motorunu Türkçe varsayılanlarıyla önceden hazırlar.
  Future<void> initialize() async {
    if (_configured) return;
    await _backend.configure(
      language: language,
      speechRate: speechRate,
      pitch: pitch,
      volume: volume,
    );
    _configured = true;
  }

  @override
  Future<void> speak(String text) async {
    if (!_enabled) return;
    final normalized = text.trim();
    if (normalized.isEmpty) return;

    final now = _clock();
    if (_isDuplicate(normalized, now)) return;

    await initialize();
    _lastSpokenText = normalized;
    _lastSpokenAt = now;
    await _backend.speak(normalized);
  }

  @override
  Future<void> stop() async {
    _lastSpokenText = null;
    _lastSpokenAt = null;
    await _backend.stop();
  }

  /// Yeni bir kampüs rotası başladığında kullanıcıyı Türkçe bilgilendirir.
  Future<void> speakRouteStarted(
    CampusRoute route, {
    required RouteOptions options,
    String? destinationName,
  }) async {
    final modeLabel = _routeModeLabel(options);
    final meters = route.meters.round();
    final trimmedDestination = destinationName?.trim();
    final targetPrefix =
        trimmedDestination != null && trimmedDestination.isNotEmpty
        ? '$trimmedDestination hedefine '
        : '';

    final buffer = StringBuffer()
      ..write('$targetPrefix$modeLabel hazırlandı. ')
      ..write('Toplam mesafe $meters metre.');

    if (route.steps.isNotEmpty) {
      final firstInstruction = route.steps.first.instruction.trim();
      if (firstInstruction.isNotEmpty) {
        buffer.write(' $firstInstruction');
      }
    }

    await speak(buffer.toString());
  }

  /// Rota üzerindeki sıradaki adımı seslendirir.
  Future<void> speakRouteStep(RouteStep step) async {
    final instruction = step.instruction.trim();
    if (instruction.isNotEmpty) {
      await speak(instruction);
      return;
    }
    await speak('${step.meters.round()} metre ilerleyin.');
  }

  /// Doğrulanmış bir tehlike nedeniyle rota değiştiğinde uyarı seslendirir.
  Future<void> speakHazardReroute(
    ReportType hazardType, {
    required double newMeters,
  }) async {
    final hazardLabel = _hazardLabel(hazardType);
    final roundedMeters = newMeters.round();
    await speak(
      'Dikkat! Önünüzdeki yolda $hazardLabel bildirildi. '
      'Güvenli alternatif rotaya yönlendiriliyorsunuz. '
      'Yeni mesafe $roundedMeters metre.',
    );
  }

  /// Seçilen güvenlik ve erişilebilirlik koşullarına uygun yol bulunamadığında
  /// kullanıcıyı uyarır; asla güvensiz yol önermez.
  Future<void> speakNoSafeRoute() async {
    await speak(
      'Uygun güvenli ve engelsiz yol bulunamadı. Lütfen dikkatli olun.',
    );
  }

  /// Görevli tehlikeyi çözdüğünde ve rota güncellendiğinde bilgi verir.
  Future<void> speakHazardResolved() async {
    await speak(
      'Önünüzdeki tehlike kampüs görevlisi tarafından çözüldü. Rota güncellendi.',
    );
  }

  bool _isDuplicate(String text, DateTime now) {
    final lastText = _lastSpokenText;
    final lastAt = _lastSpokenAt;
    if (lastText == null || lastAt == null) return false;
    if (lastText != text) return false;
    final elapsed = now.difference(lastAt);
    return !elapsed.isNegative && elapsed < dedupWindow;
  }

  static String _routeModeLabel(RouteOptions options) {
    if (options.warm && options.accessible) {
      return 'sıcak ve engelsiz rota';
    }
    if (options.warm) {
      return 'sıcak rota';
    }
    if (options.accessible) {
      return 'engelsiz rota';
    }
    return 'en kısa rota';
  }

  static String _hazardLabel(ReportType hazardType) {
    return switch (hazardType) {
      ReportType.ice => 'buzlanma',
      ReportType.icicle => 'sarkıt tehlikesi',
      ReportType.fault => 'altyapı arızası',
      ReportType.ringSighting => 'ring yoğunluğu',
    };
  }
}
