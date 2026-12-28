import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';

final userRoleProvider = StreamProvider<UserRole>(
  (ref) => ref.watch(sessionProvider).watchRole(),
);

String mapLayerLabel(MapLayer layer) => switch (layer) {
  MapLayer.route => 'Rota',
  MapLayer.ring => 'Ring',
  MapLayer.bus => 'Otobüs',
  MapLayer.places => 'Mekânlar',
  MapLayer.hazards => 'Tehlikeler',
};

IconData mapLayerIcon(MapLayer layer) => switch (layer) {
  MapLayer.route => Icons.alt_route_rounded,
  MapLayer.ring => Icons.airport_shuttle_rounded,
  MapLayer.bus => Icons.directions_bus_rounded,
  MapLayer.places => Icons.place_rounded,
  MapLayer.hazards => Icons.warning_amber_rounded,
};

String placeCategoryLabel(PlaceCategory category) => switch (category) {
  PlaceCategory.library => 'Kütüphane',
  PlaceCategory.dining => 'Yemekhane',
  PlaceCategory.ringStop => 'Ring Durağı',
  PlaceCategory.building => 'Fakülte / Bina',
  PlaceCategory.dormitory => 'Yurt',
};

IconData placeCategoryIcon(PlaceCategory category) => switch (category) {
  PlaceCategory.library => Icons.local_library_rounded,
  PlaceCategory.dining => Icons.restaurant_rounded,
  PlaceCategory.ringStop => Icons.airport_shuttle_rounded,
  PlaceCategory.building => Icons.account_balance_rounded,
  PlaceCategory.dormitory => Icons.bed_rounded,
};

String reportTypeLabel(ReportType type) => switch (type) {
  ReportType.ice => 'Buzlanma',
  ReportType.icicle => 'Sarkıt',
  ReportType.fault => 'Arıza',
  ReportType.ringSighting => 'Ring Görüldü',
};

IconData reportTypeIcon(ReportType type) => switch (type) {
  ReportType.ice => Icons.ac_unit_rounded,
  ReportType.icicle => Icons.warning_rounded,
  ReportType.fault => Icons.build_rounded,
  ReportType.ringSighting => Icons.directions_bus_filled_rounded,
};

String severityLabel(int severity) => switch (severity) {
  1 => 'Hafif',
  2 => 'Düşük',
  3 => 'Orta',
  4 => 'Yüksek',
  5 => 'Çok tehlikeli',
  _ => 'Orta',
};

String formatMeters(double meters) {
  final rounded = meters.round();
  if (rounded >= 1000) {
    final km = (meters / 1000).toStringAsFixed(1).replaceAll('.', ',');
    return '$km km';
  }
  return '$rounded m';
}

String formatRelativeTime(DateTime utcTime, DateTime nowUtc) {
  final diff = nowUtc.difference(utcTime);
  if (diff.isNegative || diff.inMinutes < 1) return 'Az önce';
  if (diff.inMinutes < 60) return '${diff.inMinutes} dk önce';
  if (diff.inHours < 24) return '${diff.inHours} sa önce';
  return '${diff.inDays} gün önce';
}

String formatRemainingTime(DateTime expiresAtUtc, DateTime nowUtc) {
  final diff = expiresAtUtc.difference(nowUtc);
  if (diff.isNegative || diff.inMinutes < 1) return 'Süresi dolmak üzere';
  if (diff.inMinutes < 60) return '${diff.inMinutes} dk kaldı';
  final hours = diff.inHours;
  final mins = diff.inMinutes % 60;
  if (mins == 0) return '$hours sa kaldı';
  return '$hours sa $mins dk kaldı';
}

String travelModeLabel(TravelMode mode) => switch (mode) {
  TravelMode.walk => 'Yürüme',
  TravelMode.ring => 'Ring',
  TravelMode.bus => 'Otobüs',
};

IconData travelModeIcon(TravelMode mode) => switch (mode) {
  TravelMode.walk => Icons.directions_walk_rounded,
  TravelMode.ring => Icons.airport_shuttle_rounded,
  TravelMode.bus => Icons.directions_bus_rounded,
};

String eventCategoryLabel(EventCategory category) => switch (category) {
  EventCategory.culture => 'Kültür ve sanat',
  EventCategory.sport => 'Spor',
  EventCategory.academic => 'Akademik',
  EventCategory.career => 'Kariyer',
  EventCategory.community => 'Topluluk',
  EventCategory.other => 'Diğer',
};

IconData eventCategoryIcon(EventCategory category) => switch (category) {
  EventCategory.culture => Icons.theater_comedy_rounded,
  EventCategory.sport => Icons.sports_basketball_rounded,
  EventCategory.academic => Icons.school_rounded,
  EventCategory.career => Icons.work_rounded,
  EventCategory.community => Icons.groups_rounded,
  EventCategory.other => Icons.event_rounded,
};

String adminContentLabel(AdminContentKind kind) => switch (kind) {
  AdminContentKind.event => 'Etkinlik',
  AdminContentKind.review => 'Yorum',
  AdminContentKind.report => 'İhbar',
  AdminContentKind.card => 'Kayıp kart',
};

String lostCardKindLabel(LostCardKind kind) => switch (kind) {
  LostCardKind.student => 'Öğrenci kartı',
  LostCardKind.identity => 'Kimlik kartı',
  LostCardKind.license => 'Ehliyet',
  LostCardKind.bank => 'Banka kartı',
  LostCardKind.other => 'Diğer kart',
};

IconData lostCardKindIcon(LostCardKind kind) => switch (kind) {
  LostCardKind.student => Icons.school_rounded,
  LostCardKind.identity => Icons.badge_rounded,
  LostCardKind.license => Icons.directions_car_rounded,
  LostCardKind.bank => Icons.credit_card_rounded,
  LostCardKind.other => Icons.style_rounded,
};

String requestKindLabel(RequestKind kind) => switch (kind) {
  RequestKind.complaint => 'Şikâyet',
  RequestKind.request => 'Talep',
};

String requestCategoryLabel(RequestCategory category) => switch (category) {
  RequestCategory.building => 'Bina ve derslik',
  RequestCategory.cleaning => 'Temizlik',
  RequestCategory.heating => 'Isınma',
  RequestCategory.dining => 'Yemekhane',
  RequestCategory.transport => 'Ulaşım',
  RequestCategory.safety => 'Güvenlik',
  RequestCategory.other => 'Diğer',
};

String requestStatusLabel(RequestStatus status) => switch (status) {
  RequestStatus.received => 'Alındı',
  RequestStatus.inReview => 'İnceleniyor',
  RequestStatus.done => 'Çözüldü',
  RequestStatus.declined => 'Yapılamadı',
};

const _months = [
  'Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', //
  'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara',
];

/// Telefonun saatine göre: "3 Oca".
String formatDay(DateTime time) {
  final local = time.toLocal();
  return '${local.day} ${_months[local.month - 1]}';
}

String formatClock(DateTime time) {
  final local = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

/// "Bugün 14:00 - 16:00" ya da "3 Oca 09:00 - 5 Oca 17:00".
String formatEventTime(CampusEvent event, DateTime now) {
  final start = DateUtils.dateOnly(event.startsAt.toLocal());
  final today = DateUtils.dateOnly(now.toLocal());
  String day(DateTime date, DateTime time) => switch (DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays) {
    0 => 'Bugün',
    1 => 'Yarın',
    _ => formatDay(time),
  };
  final end = DateUtils.dateOnly(event.endsAt.toLocal());
  return '${day(start, event.startsAt)} ${formatClock(event.startsAt)} - '
      '${start == end ? '' : '${day(end, event.endsAt)} '}'
      '${formatClock(event.endsAt)}';
}

/// Aramada büyük/küçük harf ve Türkçe karakter farkı gözetilmez:
/// "muhendislik" yazan "Mühendislik"i bulur.
String foldTurkish(String input) {
  const plain = {
    'ı': 'i',
    'ö': 'o',
    'ü': 'u',
    'ş': 's',
    'ç': 'c',
    'ğ': 'g',
    'â': 'a',
    'î': 'i',
    'û': 'u',
  };
  return input
      .replaceAll('İ', 'i')
      .toLowerCase()
      .replaceAllMapped(RegExp('[ıöüşçğâîû]'), (m) => plain[m[0]]!);
}
