/// Yöneticinin herkese gösterdiği kısa duyuru.
class Announcement {
  const Announcement({required this.id, required this.text});

  static const textMax = 160;

  final String id;
  final String text;
}

enum AdminContentKind { event, review, report, card }

/// Panelden kaldırılabilen içerik. Kimin eklediği bilinçli olarak yoktur.
class AdminContent {
  const AdminContent({
    required this.kind,
    required this.id,
    required this.title,
    required this.detail,
    required this.createdAt,
    this.placeId,
    this.imageUrl,
  });

  final AdminContentKind kind;
  final String id;

  /// İhbarda [ReportType] adı, diğerlerinde görünen başlık.
  final String title;
  final String detail;
  final DateTime createdAt;
  final String? placeId;
  final String? imageUrl;
}

class StaffAccount {
  const StaffAccount({required this.email, required this.approved});

  final String email;
  final bool approved;
}

class BlockedPerson {
  const BlockedPerson({
    required this.id,
    required this.person,
    required this.reason,
  });

  final String id;
  final String person;
  final String reason;
}

class AdminLogEntry {
  const AdminLogEntry({
    required this.admin,
    required this.action,
    required this.createdAt,
  });

  final String admin;
  final String action;
  final DateTime createdAt;
}

class AdminOverview {
  const AdminOverview({
    this.members = 0,
    this.activeReports = 0,
    this.unverifiedReports = 0,
    this.weekReports = 0,
    this.openRequests = 0,
    this.events = 0,
    this.lostCards = 0,
    this.staff = const [],
    this.content = const [],
    this.blocked = const [],
    this.log = const [],
  });

  final int members;
  final int activeReports;
  final int unverifiedReports;
  final int weekReports;
  final int openRequests;
  final int events;
  final int lostCards;
  final List<StaffAccount> staff;
  final List<AdminContent> content;
  final List<BlockedPerson> blocked;
  final List<AdminLogEntry> log;

  int get pendingStaff => staff.where((s) => !s.approved).length;
}

/// Yetki her çağrıda sunucuda denetlenir: 0018_yonetim_paneli.sql
abstract interface class AdminRepository {
  Future<bool> isAdmin();

  /// Kod yanlışsa [Exception] yerine nedenini yazan mesaj döner; girişte null.
  Future<String?> signIn(String code);
  Future<void> signOut();

  Future<AdminOverview> loadOverview();
  Future<void> approveStaff(String email);
  Future<void> revokeStaff(String email);
  Future<void> deleteStaff(String email);
  Future<void> removeContent(AdminContent item, {bool blockAuthor = false});
  Future<void> unblock(String blockId);
  Future<void> announce(String text, {required Duration duration});
  Future<void> clearAnnouncement();
}
