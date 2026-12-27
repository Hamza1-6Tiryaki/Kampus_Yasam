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
