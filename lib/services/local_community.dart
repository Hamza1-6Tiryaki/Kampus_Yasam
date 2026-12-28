import 'dart:async';

import '../contracts/contracts.dart';

/// Sunucu ayarlı değilken etkinlik ve başvurular yalnızca bu telefonda durur.
class LocalCommunity implements EventRepository, RequestRepository {
  LocalCommunity({required this.isStaff, DateTime Function()? clock})
    : _now = clock ?? (() => DateTime.now().toUtc());

  final bool Function() isStaff;
  final DateTime Function() _now;
  final _changes = StreamController<void>.broadcast();
  final _events = <CampusEvent>[];
  final _requests = <CampusRequest>[];
  int _nextId = 0;

  Stream<T> _watch<T>(T Function() read) => Stream.multi((out) {
    out.add(read());
    final sub = _changes.stream.listen((_) => out.add(read()));
    out.onCancel = () {
      sub.cancel();
    };
  });

  void _requireStaff() {
    if (!isStaff()) {
      throw const NotAllowedException('Bu işlem için görevli olmalısın.');
    }
  }

  @override
  Stream<List<CampusEvent>> watchEvents() => _watch(() {
    final now = _now();
    return [
      for (final e in _events)
        if (now.isBefore(e.endsAt)) e,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  });

  @override
  Future<void> publish(CampusEvent event) async {
    if (isStaff()) {
      throw const NotAllowedException(
        'Etkinlikleri yalnızca öğrenciler ekler.',
      );
    }
    _events.add(
      CampusEvent(
        id: 'e${_nextId++}',
        title: event.title,
        description: event.description,
        category: event.category,
        placeId: event.placeId,
        locationNote: event.locationNote,
        organizer: event.organizer,
        startsAt: event.startsAt,
        endsAt: event.endsAt,
        imageUrl: event.imageUrl,
        isMine: true,
      ),
    );
    _changes.add(null);
  }

  @override
  Future<void> remove(String eventId) async {
    _events.removeWhere((e) => e.id == eventId);
    _changes.add(null);
  }

  @override
  Stream<List<CampusRequest>> watchRequests() => _watch(
    () => [
      for (final closed in [false, true])
        ..._requests.reversed.where((r) => r.status.isClosed == closed),
    ],
  );

  @override
  Future<void> submit(RequestDraft draft) async {
    _requests.add(
      CampusRequest(
        id: 't${_nextId++}',
        kind: draft.kind,
        category: draft.category,
        text: draft.text,
        placeId: draft.placeId,
        createdAt: _now(),
        isMine: true,
      ),
    );
    _changes.add(null);
  }

  @override
  Future<void> answer(
    String requestId, {
    required RequestStatus status,
    required String reply,
  }) async {
    _requireStaff();
    final i = _requests.indexWhere((r) => r.id == requestId);
    final old = _requests[i];
    _requests[i] = CampusRequest(
      id: old.id,
      kind: old.kind,
      category: old.category,
      text: old.text,
      placeId: old.placeId,
      createdAt: old.createdAt,
      isMine: old.isMine,
      status: status,
      reply: reply,
    );
    _changes.add(null);
  }

  Future<void> dispose() => _changes.close();
}
