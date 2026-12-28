import '../contracts/contracts.dart';
import 'live_backend.dart';

class LiveAdminRepository implements AdminRepository {
  const LiveAdminRepository(this._backend);

  final LiveBackend _backend;

  @override
  Future<bool> isAdmin() async =>
      await _backend.call('is_admin', const {}) == true;

  @override
  Future<String?> signIn(String code) async =>
      switch (await _backend.call('admin_sign_in', {'p_code': code})) {
        'ok' => null,
        'wait' => 'Çok fazla yanlış kod denendi. 15 dakika sonra tekrar dene.',
        _ => 'Yönetici kodu yanlış.',
      };

  @override
  Future<void> signOut() => _backend.call('admin_sign_out', const {});

  @override
  Future<AdminOverview> loadOverview() async => parseOverview(
    (await _backend.call('admin_overview', const {}))! as Map<String, dynamic>,
  );

  static AdminOverview parseOverview(Map<String, dynamic> json) {
    int count(String key) => (json[key] as num).toInt();
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) => [
      for (final row in json[key] as List) parse(row as Map<String, dynamic>),
    ];
    DateTime time(Map<String, dynamic> row) =>
        DateTime.parse(row['createdAt'] as String).toUtc();
    final kinds = AdminContentKind.values.asNameMap();
    return AdminOverview(
      members: count('members'),
      activeReports: count('activeReports'),
      unverifiedReports: count('unverifiedReports'),
      weekReports: count('weekReports'),
      openRequests: count('openRequests'),
      events: count('events'),
      lostCards: count('lostCards'),
      staff: list(
        'staff',
        (r) => StaffAccount(
          email: r['email'] as String,
          approved: r['approved'] as bool,
        ),
      ),
      content: list(
        'content',
        (r) => AdminContent(
          kind: kinds[r['kind']]!,
          id: r['id'] as String,
          title: r['title'] as String,
          detail: r['detail'] as String,
          placeId: r['placeId'] as String?,
          imageUrl: r['imageUrl'] as String?,
          createdAt: time(r),
        ),
      ),
      blocked: list(
        'blocked',
        (r) => BlockedPerson(
          id: r['id'] as String,
          person: r['person'] as String,
          reason: r['reason'] as String,
        ),
      ),
      log: list(
        'log',
        (r) => AdminLogEntry(
          admin: r['admin'] as String,
          action: r['action'] as String,
          createdAt: time(r),
        ),
      ),
    );
  }

  Future<void> _setStaff(String email, String action) =>
      _backend.call('admin_set_staff', {'p_email': email, 'p_action': action});

  @override
  Future<void> approveStaff(String email) => _setStaff(email, 'approve');

  @override
  Future<void> revokeStaff(String email) => _setStaff(email, 'revoke');

  @override
  Future<void> deleteStaff(String email) => _setStaff(email, 'delete');

  @override
  Future<void> removeContent(AdminContent item, {bool blockAuthor = false}) =>
      _backend.call('admin_remove', {
        'p_kind': item.kind.name,
        'p_id': item.id,
        'p_block': blockAuthor,
      });

  @override
  Future<void> unblock(String blockId) =>
      _backend.call('admin_unblock', {'p_id': blockId});

  @override
  Future<void> announce(String text, {required Duration duration}) => _backend
      .call('admin_announce', {'p_text': text, 'p_hours': duration.inHours});

  @override
  Future<void> clearAnnouncement() =>
      _backend.call('admin_announce', {'p_text': '', 'p_hours': 1});
}
