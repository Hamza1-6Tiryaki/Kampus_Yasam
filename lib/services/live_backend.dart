import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../contracts/contracts.dart';

enum LiveTable { reports, pulses, reviews }

/// Telefonların ortak verisi. Kurallar (2 kişi onayı, görevli yetkisi, süreler)
/// sunucudadır: supabase/migrations/.
abstract interface class LiveBackend {
  /// Sunucudaki kullanıcı kimliği; henüz giriş yapılmadıysa null.
  String? get userId;

  Future<List<Map<String, dynamic>>> fetch(LiveTable table);

  /// Sunucu fonksiyonunu çağırır. Yetki yoksa [NotAllowedException].
  Future<Object?> call(String function, Map<String, Object?> params);

  /// Yeniden okunması gereken tablolar.
  Stream<LiveTable> watchChanges();

  /// Son sunucu isteği başarılı mı?
  Stream<bool> watchConnected();
}

class SupabaseBackend implements LiveBackend {
  SupabaseBackend(this._client) {
    _subscribe();
    // Canlı bağlantı sessizce koparsa veri en geç bu sürede tazelenir.
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _subscribe();
      _refreshAll();
    });
  }

  static const _timeout = Duration(seconds: 8);

  final SupabaseClient _client;
  final _changes = StreamController<LiveTable>.broadcast();
  final _connectedChanges = StreamController<bool>.broadcast();
  late final Timer _refreshTimer;
  RealtimeChannel? _channel;
  Future<void>? _signIn;
  bool? _connected;

  @override
  String? get userId => _client.auth.currentUser?.id;

  /// Kullanıcıdan bilgi istemeyen anonim giriş; oturum telefonda saklanır.
  Future<void> _ensureSignedIn() async {
    if (_client.auth.currentSession != null) return;
    try {
      await (_signIn ??= _client.auth.signInAnonymously());
    } finally {
      _signIn = null;
    }
  }

  Future<void> _subscribe() async {
    if (_channel != null) return;
    try {
      await _run(() async {});
    } catch (_) {
      return; // Zamanlayıcı yeniden dener.
    }
    if (_channel != null || _changes.isClosed) return;
    var channel = _client.channel('kampus');
    for (final (name, table) in const [
      ('reports', LiveTable.reports),
      ('place_pulses', LiveTable.pulses),
      ('reviews', LiveTable.reviews),
    ]) {
      channel = channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: name,
        callback: (_) => _notify(table),
      );
    }
    _channel = channel.subscribe((status, _) {
      // Bağlantı kurulana kadar kaçan değişiklikleri al.
      if (status == RealtimeSubscribeStatus.subscribed) _refreshAll();
    });
  }

  void _notify(LiveTable table) {
    if (!_changes.isClosed) _changes.add(table);
  }

  void _refreshAll() => LiveTable.values.forEach(_notify);

  Future<T> _run<T>(Future<T> Function() request) async {
    try {
      final result = await (() async {
        await _ensureSignedIn();
        return request();
      })().timeout(_timeout);
      _setConnected(true);
      return result;
    } on PostgrestException catch (e) {
      // Sunucu cevap verdi ama isteği reddetti.
      _setConnected(true);
      if (e.code == '42501') throw NotAllowedException(e.message);
      rethrow;
    } catch (_) {
      _setConnected(false);
      rethrow;
    }
  }

  void _setConnected(bool value) {
    if (_connected == value || _connectedChanges.isClosed) return;
    _connected = value;
    _connectedChanges.add(value);
  }

  @override
  Future<List<Map<String, dynamic>>> fetch(LiveTable table) => _run(
    () => switch (table) {
      LiveTable.reports =>
        _client
            .from('reports')
            .select()
            .eq('status', 'active')
            .gt('expires_at', DateTime.now().toUtc().toIso8601String())
            .order('created_at')
            .limit(500),
      LiveTable.pulses => _client.from('place_pulses').select(),
      LiveTable.reviews =>
        _client
            .from('reviews')
            .select('id, place_id, text, rating, tags, created_at')
            .order('created_at', ascending: false)
            .limit(300),
    },
  );

  @override
  Future<Object?> call(String function, Map<String, Object?> params) =>
      _run(() async => await _client.rpc<Object?>(function, params: params));

  @override
  Stream<LiveTable> watchChanges() => _changes.stream;

  @override
  Stream<bool> watchConnected() => Stream.multi((out) {
    if (_connected case final value?) out.add(value);
    final sub = _connectedChanges.stream.listen(out.add, onDone: out.close);
    out.onCancel = () {
      sub.cancel();
    };
  });

  Future<void> dispose() async {
    _refreshTimer.cancel();
    if (_channel case final channel?) await _client.removeChannel(channel);
    await _changes.close();
    await _connectedChanges.close();
  }
}
