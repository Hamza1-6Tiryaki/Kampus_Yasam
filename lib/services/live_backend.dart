import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../contracts/contracts.dart';

enum LiveTable { reports, pulses, reviews, dining }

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
    _authChanges = _client.auth.onAuthStateChange.listen(
      (state) => _onSession(state.session),
      onError: (_) {}, // Ağ hatası; zamanlayıcı yeniden dener.
    );
    // Canlı bağlantı sessizce koparsa veri en geç bu sürede tazelenir.
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _refreshAll(),
    );
  }

  static const _timeout = Duration(seconds: 8);

  final SupabaseClient _client;
  final _changes = StreamController<LiveTable>.broadcast();
  final _connectedChanges = StreamController<bool>.broadcast();
  late final Timer _refreshTimer;
  RealtimeChannel? _channel;
  String? _channelUserId;
  late final StreamSubscription<AuthState> _authChanges;
  bool? _connected;

  @override
  String? get userId => _client.auth.currentUser?.id;

  /// Oturum açılınca ya da kullanıcı değişince canlı bağlantıyı yeniler.
  Future<void> _onSession(Session? session) async {
    if (session?.user.id == _channelUserId) return;
    _channelUserId = session?.user.id;
    final old = _channel;
    _channel = null;
    if (old != null) await _client.removeChannel(old);
    // Beklerken kullanıcı yeniden değişmiş olabilir.
    if (session == null || session.user.id != _channelUserId) return;
    _refreshAll();
    var channel = _client.channel('kampus');
    for (final (name, table) in const [
      ('reports', LiveTable.reports),
      ('place_pulses', LiveTable.pulses),
      ('reviews', LiveTable.reviews),
      ('dining_attendance', LiveTable.dining),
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
    if (_client.auth.currentSession == null) {
      throw const NotAllowedException('Giriş gerekli.');
    }
    try {
      final result = await request().timeout(_timeout);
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
      LiveTable.dining => _fetchDiningAttendance(),
    },
  );

  Future<List<Map<String, dynamic>>> _fetchDiningAttendance() async {
    final result = await _client.rpc<Object?>('dining_attendance_today');
    if (result is! List) return const [];
    return [
      for (final item in result)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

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
    await _authChanges.cancel();
    if (_channel case final channel?) await _client.removeChannel(channel);
    await _changes.close();
    await _connectedChanges.close();
  }
}
