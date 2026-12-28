import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Sorunun konusunu bulan, tool/asistan_egit.py ile eğittiğimiz küçük ağ.
/// Telefonda çalışır; soru hiçbir yere gönderilmez.
class AssistantModel {
  AssistantModel._(
    this.labels,
    this._inputs,
    this._w1,
    this._s1,
    this._b1,
    this._w2,
    this._s2,
    this._b2,
  );

  factory AssistantModel.fromJson(Map<String, dynamic> json) {
    Int8List weights(String key) =>
        Int8List.sublistView(base64Decode(json[key] as String));
    List<double> numbers(String key) => [
      for (final n in json[key] as List) (n as num).toDouble(),
    ];
    return AssistantModel._(
      (json['labels'] as List).cast<String>(),
      json['input'] as int,
      weights('w1'),
      (json['s1'] as num).toDouble(),
      numbers('b1'),
      weights('w2'),
      (json['s2'] as num).toDouble(),
      numbers('b2'),
    );
  }

  final List<String> labels;
  final int _inputs;
  final Int8List _w1;
  final double _s1;
  final List<double> _b1;
  final Int8List _w2;
  final double _s2;
  final List<double> _b2;

  /// Küçük harf, Türkçe harfler sade, harf ve rakam dışı boşluk.
  static String simplify(String text) {
    const from = 'çÇğĞıIİöÖşŞüÜâÂîÎûÛ', to = 'ccggiiioossuuaaiiuu';
    final buffer = StringBuffer();
    for (final char in text.split('')) {
      final i = from.indexOf(char);
      buffer.write(i < 0 ? char : to[i]);
    }
    return buffer
        .toString()
        .toLowerCase()
        .replaceAll(RegExp("['’]"), '')
        .replaceAll(RegExp('[^a-z0-9]+'), ' ')
        .trim();
  }

  int _bucket(String piece, int kind) {
    var h = (2166136261 ^ (kind * 16777619)) & 0xFFFFFFFF;
    for (final c in piece.codeUnits) {
      h = ((h ^ c) * 16777619) & 0xFFFFFFFF;
    }
    return (h ^ (h >> 15)) % _inputs;
  }

  /// Kelimeler, kelime çiftleri, 3 ve 5 harfli parçalar.
  Set<int> _features(String text) {
    final words = simplify(text).split(' ').where((w) => w.isNotEmpty).toList();
    return {
      for (final (i, word) in words.indexed) ...{
        _bucket(word, 1),
        if (i + 1 < words.length) _bucket('$word ${words[i + 1]}', 2),
        for (final n in const [3, 5])
          for (var j = 0; j + n <= word.length + 2; j++)
            _bucket('<$word>'.substring(j, j + n), n),
      },
    };
  }

  /// Konular ve olasılıkları, en olasıdan başlayarak. Boş metinde boş liste.
  List<(String, double)> classify(String text) {
    final features = _features(text);
    if (features.isEmpty) return const [];
    final scale = _s1 / sqrt(features.length);
    final hidden = [
      for (final (j, bias) in _b1.indexed)
        max(
          0.0,
          bias +
              scale *
                  features.fold<int>(
                    0,
                    (sum, f) => sum + _w1[f * _b1.length + j],
                  ),
        ),
    ];
    final scores = [
      for (final (k, bias) in _b2.indexed)
        bias +
            _s2 *
                hidden.indexed.fold<double>(
                  0,
                  (sum, h) => sum + h.$2 * _w2[h.$1 * _b2.length + k],
                ),
    ];
    final top = scores.reduce(max);
    final weights = [for (final s in scores) exp(s - top)];
    final total = weights.reduce((a, b) => a + b);
    return [for (final (k, w) in weights.indexed) (labels[k], w / total)]
      ..sort((a, b) => b.$2.compareTo(a.$2));
  }
}
