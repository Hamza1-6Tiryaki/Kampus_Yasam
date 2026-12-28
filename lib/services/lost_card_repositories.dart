import 'dart:async';

import '../contracts/contracts.dart';
import 'live_backend.dart';
import 'live_list.dart';

/// Ad eşleştirme ve gizleme sunucudadır: 0017_kayip_kart.sql
class LiveLostCardRepository implements LostCardRepository {
  LiveLostCardRepository(this._backend);

  final LiveBackend _backend;
  late final _cards = LiveList(_backend, LiveTable.lostCards, _parse);
  late final _search = LiveList(
    _backend,
    LiveTable.lostCardSearch,
    (row) => row['name'] as String,
  );

  Future<void> _call(String function, Map<String, Object?> params) async {
    await _backend.call(function, params);
    await Future.wait([_cards.refresh(), _search.refresh()]);
  }

  @override
  Stream<List<LostCard>> watchCards() => _cards.watch();

  @override
  Stream<String?> watchSearchedName() =>
      _search.watch().map((names) => names.firstOrNull);

  @override
  Future<void> reportFound(LostCardDraft draft) => _call('report_found_card', {
    'p_kind': draft.kind.name,
    'p_name': draft.nameOnCard,
    'p_found_place_id': draft.foundPlaceId,
    'p_delivered_place_id': draft.deliveredPlaceId,
    'p_delivery_note': draft.deliveryNote,
  });

  @override
  Future<void> searchByName(String name) =>
      _call('search_lost_card', {'p_name': name});

  @override
  Future<void> stopSearch() => _call('stop_lost_card_search', const {});

  @override
  Future<void> closeCard(String cardId) =>
      _call('close_lost_card', {'p_id': cardId});

  static LostCard _parse(Map<String, dynamic> row) => LostCard(
    id: row['id'] as String,
    kind: LostCardKind.values.asNameMap()[row['kind']] ?? LostCardKind.other,
    maskedName: row['masked_name'] as String,
    foundPlaceId: row['found_place_id'] as String,
    createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
    isMine: row['is_mine'] as bool,
    isMatch: row['is_match'] as bool,
    mayBeMine: row['may_be_mine'] as bool,
    deliveredPlaceId: row['delivered_place_id'] as String?,
    deliveryNote: row['delivery_note'] as String?,
  );

  Future<void> dispose() async {
    await _cards.dispose();
    await _search.dispose();
  }
}

/// Sunucu ayarlı değilken kartlar yalnızca bu telefonda durur.
class LocalLostCardRepository implements LostCardRepository {
  final _changes = StreamController<void>.broadcast();
  final _cards = <(LostCardDraft, String, DateTime)>[];
  String? _searched;
  int _nextId = 0;

  Stream<T> _watch<T>(T Function() read) => Stream.multi((out) {
    out.add(read());
    final sub = _changes.stream.listen((_) => out.add(read()));
    out.onCancel = () {
      sub.cancel();
    };
  });

  static List<String> _words(String name) => [
    for (final w in name.trim().split(RegExp(r'\s+')))
      if (w.isNotEmpty) w,
  ];

  static Set<String> _tokens(String name) => {
    for (final w in _words(name.replaceAll('İ', 'i').replaceAll('I', 'ı')))
      w.toLowerCase(),
  };

  static void _check(String name) {
    if (_words(name).length < 2) {
      throw const NotAllowedException('Karttaki adı ve soyadı yaz.');
    }
  }

  bool _matches(String nameOnCard) {
    final searched = _searched;
    if (searched == null) return false;
    final a = _tokens(nameOnCard), b = _tokens(searched);
    return a.containsAll(b) || b.containsAll(a);
  }

  @override
  Stream<List<LostCard>> watchCards() => _watch(() {
    final cards = [
      for (final (draft, id, at) in _cards.reversed)
        LostCard(
          id: id,
          kind: draft.kind,
          maskedName: [
            for (final w in _words(draft.nameOnCard))
              '${w[0] == 'i' ? 'İ' : w[0].toUpperCase()}•••',
          ].join(' '),
          foundPlaceId: draft.foundPlaceId,
          createdAt: at,
          isMine: true,
          isMatch: _matches(draft.nameOnCard),
          deliveredPlaceId: draft.deliveredPlaceId,
          deliveryNote: draft.deliveryNote,
        ),
    ];
    return [
      ...cards.where((c) => c.isMatch),
      ...cards.where((c) => !c.isMatch),
    ];
  });

  @override
  Stream<String?> watchSearchedName() => _watch(() => _searched);

  @override
  Future<void> reportFound(LostCardDraft draft) async {
    _check(draft.nameOnCard);
    _cards.add((draft, 'k${_nextId++}', DateTime.now().toUtc()));
    _changes.add(null);
  }

  @override
  Future<void> searchByName(String name) async {
    _check(name);
    _searched = name.trim();
    _changes.add(null);
  }

  @override
  Future<void> stopSearch() async {
    _searched = null;
    _changes.add(null);
  }

  @override
  Future<void> closeCard(String cardId) async {
    _cards.removeWhere((c) => c.$2 == cardId);
    _changes.add(null);
  }

  Future<void> dispose() => _changes.close();
}
