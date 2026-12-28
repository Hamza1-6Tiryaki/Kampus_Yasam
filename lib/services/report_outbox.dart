import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';

import '../contracts/contracts.dart';

/// İnternet yokken verilen, gönderilmeyi bekleyen ihbar.
class QueuedReport {
  const QueuedReport({
    required this.draft,
    required this.userId,
    required this.queuedAt,
  });

  factory QueuedReport.fromJson(Map<String, dynamic> json) => QueuedReport(
    draft: ReportDraft(
      type: ReportType.values.byName(json['type'] as String),
      position: LatLng(
        (json['lat'] as num).toDouble(),
        (json['lng'] as num).toDouble(),
      ),
      severity: json['severity'] as int,
      nearestEdgeId: json['nearestEdgeId'] as String?,
      photoPath: json['photoPath'] as String?,
    ),
    userId: json['userId'] as String,
    queuedAt: DateTime.parse(json['queuedAt'] as String),
  );

  final ReportDraft draft;
  final String userId;
  final DateTime queuedAt;

  /// Sunucu süreyi gönderildiği andan başlatır; eski gözlem yeni sanılmasın.
  Duration get maxAge => draft.type == ReportType.ringSighting
      ? const Duration(minutes: 10)
      : const Duration(hours: 2);

  Map<String, dynamic> toJson() => {
    'type': draft.type.name,
    'lat': draft.position.latitude,
    'lng': draft.position.longitude,
    'severity': draft.severity,
    'nearestEdgeId': draft.nearestEdgeId,
    'photoPath': draft.photoPath,
    'userId': userId,
    'queuedAt': queuedAt.toIso8601String(),
  };
}

/// Bekleyen ihbarları telefonda saklar; uygulama kapansa da kaybolmazlar.
class ReportOutbox {
  ReportOutbox(this._directory);

  final Future<Directory> Function() _directory;
  final _changes = StreamController<void>.broadcast();
  late final Future<List<QueuedReport>> _items = _read();

  Future<File> _file() async =>
      File('${(await _directory()).path}/bekleyen_ihbarlar.json');

  Future<List<QueuedReport>> _read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return [];
      return [
        for (final item in jsonDecode(await file.readAsString()) as List)
          QueuedReport.fromJson(item as Map<String, dynamic>),
      ];
    } catch (_) {
      return []; // Bozuk dosya uygulamayı durdurmasın.
    }
  }

  Future<void> _write(List<QueuedReport> items) async {
    final file = await _file();
    final temp = File('${file.path}.yeni');
    await temp.writeAsString(jsonEncode(items), flush: true);
    await temp.rename(file.path);
  }

  Future<List<QueuedReport>> itemsOf(String? userId) async => [
    for (final item in await _items)
      if (item.userId == userId) item,
  ];

  Future<void> add(QueuedReport item) async {
    var draft = item.draft;
    final photo = draft.photoPath;
    if (photo != null && !photo.startsWith('https://')) {
      // Kameranın geçici dosyasını sistem silebilir.
      final ext = photo.toLowerCase().endsWith('.kucuk.jpg')
          ? '.kucuk.jpg'
          : '.jpg';
      final name = 'bekleyen_${item.queuedAt.microsecondsSinceEpoch}$ext';
      final copy = await File(photo).copy('${(await _directory()).path}/$name');
      draft = draft.withPhoto(copy.path);
    }
    final items = await _items;
    final saved = QueuedReport(
      draft: draft,
      userId: item.userId,
      queuedAt: item.queuedAt,
    );
    await _write([...items, saved]);
    items.add(saved);
    _notify();
  }

  Future<void> remove(QueuedReport item) async {
    final items = await _items;
    items.remove(item);
    await _write(items);
    if (item.draft.photoPath case final photo?
        when !photo.startsWith('https://')) {
      try {
        await File(photo).delete();
      } on FileSystemException {
        // Zaten silinmiş.
      }
    }
    _notify();
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  /// [userId] kullanıcısının bekleyen ihbar sayısı.
  Stream<int> watchCount(String? Function() userId) => Stream.multi((out) {
    Future<void> emit() async {
      final count = (await itemsOf(userId())).length;
      if (!out.isClosed) out.add(count);
    }

    final sub = _changes.stream.listen((_) => emit(), onDone: out.close);
    out.onCancel = () {
      sub.cancel();
    };
    emit();
  });

  Future<void> dispose() => _changes.close();
}
