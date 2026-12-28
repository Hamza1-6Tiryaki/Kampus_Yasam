import 'dart:async';

import 'live_backend.dart';

/// Sunucudaki bir tablonun telefondaki son hâli.
class LiveList<T> {
  LiveList(this._backend, this._table, this._parse) {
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
