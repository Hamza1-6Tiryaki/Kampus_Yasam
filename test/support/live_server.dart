import 'dart:async';

import 'package:kampus_yasam/contracts/contracts.dart';
import 'package:kampus_yasam/services/services.dart';

/// Sunucunun küçük taklidi. Asıl kurallar supabase/tests/ içinde sınanır.
class LiveServer {
  final reports = <String, Map<String, dynamic>>{};
  final votes = <String, Map<String, bool>>{};
  final pulses = <String, Map<String, dynamic>>{};
  final reviews = <Map<String, dynamic>>[];
  final changes = StreamController<LiveTable>.broadcast();
}

class LivePhone implements LiveBackend {
  LivePhone(this.server, this.userId, {this.isStaff = false});

  final LiveServer server;
  @override
  final String userId;
  final bool isStaff;
  final _connected = StreamController<bool>.broadcast();
  final calls = <(String, Map<String, Object?>)>[];
  bool online = true;

  /// Sunucu isteği işler ama cevap telefona ulaşmaz.
  bool loseReplies = false;

  void _checkOnline() {
    _connected.add(online);
    if (!online) throw TimeoutException('ağ yok');
  }

  @override
  Future<List<Map<String, dynamic>>> fetch(LiveTable table) async {
    _checkOnline();
    return switch (table) {
      LiveTable.reports => [
        for (final r in server.reports.values)
          if (r['status'] == 'active') {...r},
      ],
      LiveTable.pulses => [...server.pulses.values],
      LiveTable.reviews => [...server.reviews],
    };
  }

  @override
  Future<Object?> call(String function, Map<String, Object?> p) async {
    _checkOnline();
    calls.add((function, p));
    final now = DateTime.now().toUtc();
    final id = p['p_report_id'] as String? ?? 'r${server.reports.length}';
    switch (function) {
      case 'submit_report':
        server.votes[id] = {userId: true};
        server.reports[id] = {
          'id': id,
          'type': p['p_type'],
          'lat': p['p_lat'],
          'lng': p['p_lng'],
          'severity': p['p_severity'],
          'nearest_edge_id': p['p_nearest_edge_id'],
          'photo_url': p['p_photo_url'],
          'created_by': userId,
          'created_at': now.toIso8601String(),
          'expires_at': now.add(const Duration(hours: 12)).toIso8601String(),
          'confirm_count': 1,
          'dismiss_count': 0,
          'status': 'active',
        };
        if (loseReplies) throw TimeoutException('cevap gelmedi');
        server.changes.add(LiveTable.reports);
        return id;
      case 'vote_report':
        final votes = server.votes[id]!..[userId] = p['p_still_there']! as bool;
        server.reports[id]!['confirm_count'] = votes.values
            .where((v) => v)
            .length;
        server.changes.add(LiveTable.reports);
      case 'resolve_report':
        if (!isStaff) {
          throw const NotAllowedException('Bu işlem için görevli olmalısın.');
        }
        server.reports[id]!['status'] = 'resolved';
        server.changes.add(LiveTable.reports);
      case 'submit_pulse':
        server.pulses['${p['p_place_id']}'] = {
          'place_id': p['p_place_id'],
          'occupancy_percent': p['p_occupancy_percent'],
          'has_free_outlets': p['p_has_free_outlets'],
          'is_quiet': p['p_is_quiet'],
          'queue_minutes': p['p_queue_minutes'],
          'updated_at': now.toIso8601String(),
        };
        server.changes.add(LiveTable.pulses);
      case 'add_review':
        server.reviews.insert(0, {
          'id': 'y${server.reviews.length}',
          'place_id': p['p_place_id'],
          'text': p['p_text'],
          'rating': p['p_rating'],
          'tags': p['p_tags'],
          'created_at': now.toIso8601String(),
        });
        server.changes.add(LiveTable.reviews);
    }
    return null;
  }

  @override
  Stream<LiveTable> watchChanges() => server.changes.stream;

  @override
  Stream<bool> watchConnected() => _connected.stream;
}
