import 'dart:async';

import '../contracts/contracts.dart';
import 'live_backend.dart';
import 'media_service.dart';

/// Sunucudaki bir tablonun telefondaki son hâli.
class _LiveList<T> {
  _LiveList(this._backend, this._table, this._parse) {
    _changes = _backend.watchChanges().listen((table) {
      if (table == _table) refresh();
    });
    refresh();
  }

  final LiveBackend _backend;
  final LiveTable _table;
  final T Function(Map<String, dynamic>) _parse;
  final _updates = StreamController<void>.broadcast();
  late final StreamSubscription<LiveTable> _changes;
  int _latestRequest = 0;
  int _latestSuccess = 0;
  List<T>? _items;
  Object? _error;

  Future<void> refresh() async {
    final request = ++_latestRequest;
    final userId = _backend.userId;
    List<T>? items;
    Object? error;
    try {
      items = [for (final row in await _backend.fetch(_table)) _parse(row)];
    } catch (e) {
      error = e;
    }
    // Geç gelen eski cevap yenisini ezmesin; başka hesabın verisi görünmesin.
    if (_updates.isClosed ||
        request < _latestSuccess ||
        userId != _backend.userId) {
      return;
    }
    if (items == null) {
      _error = error;
      if (_items != null) return; // Son bilinen liste kalır.
    } else {
      _latestSuccess = request;
      _items = items;
    }
    _updates.add(null);
  }

  Stream<List<T>> watch() => Stream.multi((out) {
    void emit() {
      if (_items case final items?) {
        out.add(items);
      } else if (_error case final error?) {
        out.addError(error);
      }
    }

    emit();
    final sub = _updates.stream.listen((_) => emit(), onDone: out.close);
    out.onCancel = () {
      sub.cancel();
    };
  });

  Future<void> dispose() async {
    await _changes.cancel();
    await _updates.close();
  }
}

class LiveEventRepository implements EventRepository {
  LiveEventRepository(this._backend, {this.media});

  final LiveBackend _backend;
  final MediaService? media;

  /// Yayın başarısız olup yeniden denenince görsel bir daha yüklenmesin.
  (String, String)? _uploaded;

  late final _list = _LiveList(_backend, LiveTable.events, _parse);

  @override
  Stream<List<CampusEvent>> watchEvents() => _list.watch();

  @override
  Future<void> publish(CampusEvent event) async {
    final image = event.imageUrl;
    final imageUrl = image == null ? null : await _upload(image);
    await _backend.call('publish_event', {
      'p_title': event.title,
      'p_description': event.description,
      'p_category': event.category.name,
      'p_place_id': event.placeId,
      'p_location_note': event.locationNote,
      'p_organizer': event.organizer,
      'p_starts_at': event.startsAt.toUtc().toIso8601String(),
      'p_ends_at': event.endsAt.toUtc().toIso8601String(),
      'p_image_url': ?imageUrl,
    });
    _uploaded = null;
    await _list.refresh();
  }

  @override
  Future<void> remove(String eventId) async {
    await _backend.call('delete_event', {'p_id': eventId});
    await _list.refresh();
  }

  Future<String> _upload(String path) async {
    if (_uploaded case (final from, final url) when from == path) return url;
    final result = await media?.uploadPhoto(path);
    if (result == null || !result.isRemote) {
      throw const NotAllowedException(
        'Görsel yüklenemedi. İnternetini kontrol et ya da görseli kaldır.',
      );
    }
    _uploaded = (path, result.urlOrLocalPath);
    return result.urlOrLocalPath;
  }

  static CampusEvent _parse(Map<String, dynamic> row) => CampusEvent(
    id: row['id'] as String,
    title: row['title'] as String,
    description: row['description'] as String,
    category:
        EventCategory.values.asNameMap()[row['category']] ??
        EventCategory.other,
    placeId: row['place_id'] as String,
    locationNote: row['location_note'] as String,
    organizer: row['organizer'] as String,
    startsAt: DateTime.parse(row['starts_at'] as String).toUtc(),
    endsAt: DateTime.parse(row['ends_at'] as String).toUtc(),
    imageUrl: row['image_url'] as String?,
    isMine: row['is_mine'] as bool,
  );

  Future<void> dispose() => _list.dispose();
}

class LiveRequestRepository implements RequestRepository {
  LiveRequestRepository(this._backend);

  final LiveBackend _backend;
  late final _list = _LiveList(_backend, LiveTable.requests, _parse);

  @override
  Stream<List<CampusRequest>> watchRequests() => _list.watch();

  @override
  Future<void> submit(RequestDraft draft) async {
    await _backend.call('submit_request', {
      'p_kind': draft.kind.name,
      'p_category': draft.category.name,
      'p_place_id': draft.placeId,
      'p_text': draft.text,
    });
    await _list.refresh();
  }

  @override
  Future<void> answer(
    String requestId, {
    required RequestStatus status,
    required String reply,
  }) async {
    await _backend.call('answer_request', {
      'p_id': requestId,
      'p_status': status.name,
      'p_reply': reply,
    });
    await _list.refresh();
  }

  static CampusRequest _parse(Map<String, dynamic> row) => CampusRequest(
    id: row['id'] as String,
    kind: RequestKind.values.asNameMap()[row['kind']] ?? RequestKind.request,
    category:
        RequestCategory.values.asNameMap()[row['category']] ??
        RequestCategory.other,
    text: row['text'] as String,
    placeId: row['place_id'] as String?,
    status:
        RequestStatus.values.asNameMap()[row['status']] ??
        RequestStatus.received,
    reply: row['reply'] as String,
    createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
    isMine: row['is_mine'] as bool,
  );

  Future<void> dispose() => _list.dispose();
}
