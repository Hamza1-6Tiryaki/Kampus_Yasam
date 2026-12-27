import 'package:latlong2/latlong.dart';

import '../contracts/contracts.dart';

class DemoWaypoint {
  final String id;
  final String label;
  final String nodeId;
  final LatLng position;

  const DemoWaypoint({
    required this.id,
    required this.label,
    required this.nodeId,
    required this.position,
  });
}

/// ATADEV27 Kampüs Yaşamı merkezi yapılandırması (Kişi 3 & Kişi 4).
/// Supabase ve Cloudinary değerleri derlemede `--dart-define-from-file` ile
/// verilir, repoya commit edilmez.
class AppConfig {
  AppConfig._();

  // --- Supabase (iki telefon senkronu) ---
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  static const String supabasePhotoBucket = 'report-photos';

  // --- Cloudinary (0 TL, kartsız unsigned upload) ---
  static const String cloudinaryCloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: '',
  );
  static const String cloudinaryUploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: '',
  );

  static bool get isCloudinaryConfigured =>
      cloudinaryCloudName.isNotEmpty && cloudinaryUploadPreset.isNotEmpty;

  // --- Görsel Sıkıştırma Hedefleri (Blueprint 8.2) ---
  static const int maxPhotoDimensionPx = 720;
  static const int photoCompressQuality = 65;

  // --- Anti-Troll & Tekilleştirme Kuralları (AGENTS.md & SOZLESME.md) ---
  static const double deduplicationRadiusMeters = 30.0;

  /// Rota yalnızca 2 farklı kullanıcının doğruladığı ihbarla değişir.
  static const int verificationConfirmThreshold = Report.verifyThreshold;
  static const int dismissResolveThreshold = Report.verifyThreshold;
  static const double mlConfidenceThreshold = 0.55;

  // --- Kampüs Puanı & 3 Temel Rozet (Altın Kesme Kuralı) ---
  static const int pointsNewReport = 20;
  static const int pointsConfirmReport = 5;
  static const int pointsPlacePulse = 10;
  static const int pointsNewReview = 15;
  static const int pointsStaffResolvedBonus = 30;

  // --- Atatürk Üniversitesi Erzurum Kampüs Geofence (OSM Doğrulamalı) ---
  static const LatLng campusCenter = LatLng(39.899500, 41.245000);
  static const double geofenceMinLat = 39.888000;
  static const double geofenceMaxLat = 39.914000;
  static const double geofenceMinLng = 41.228000;
  static const double geofenceMaxLng = 41.268000;

  static bool isInsideCampusGeofence(LatLng point) {
    return point.latitude >= geofenceMinLat &&
        point.latitude <= geofenceMaxLat &&
        point.longitude >= geofenceMinLng &&
        point.longitude <= geofenceMaxLng;
  }

  // --- Sunum Modu Gerçek OSM GPS Noktaları ---
  static const List<DemoWaypoint> demoWaypoints = [
    DemoWaypoint(
      id: 'wp_kyk',
      label: 'KYK Yurtları Bölgesi',
      nodeId: 'n_kyk_yurtlar',
      position: LatLng(39.894605, 41.248609),
    ),
    DemoWaypoint(
      id: 'wp_fuat_sezgin',
      label: 'Fuat Sezgin Kütüphanesi',
      nodeId: 'n_fuat_sezgin',
      position: LatLng(39.901188, 41.245700),
    ),
    DemoWaypoint(
      id: 'wp_garaj',
      label: 'Garaj / Çalışma Salonu',
      nodeId: 'n_garaj_okuma',
      position: LatLng(39.897456, 41.245570),
    ),
    DemoWaypoint(
      id: 'wp_muhendislik',
      label: 'Mühendislik Fakültesi',
      nodeId: 'n_muhendislik',
      position: LatLng(39.900924, 41.243549),
    ),
    DemoWaypoint(
      id: 'wp_yemekhane',
      label: 'Merkezi Yemekhane (Mediko)',
      nodeId: 'n_merkezi_yemekhane',
      position: LatLng(39.898068, 41.246658),
    ),
    DemoWaypoint(
      id: 'wp_mta',
      label: 'Milli Teknoloji Atölyesi / Teknokent',
      nodeId: 'n_milli_teknoloji',
      position: LatLng(39.892850, 41.239408),
    ),
  ];

  // --- Asset Yolları ---
  /// OpenStreetMap yollarından üretilir: tool/kampus_haritasi.py
  static const String campusGraphAsset = 'assets/data/campus_graph.json';
  static const String campusBaseAsset = 'assets/data/campus_base.json';
  static const String busLinesAsset = 'assets/data/bus_lines.json';
  static const String ringLinesAsset = 'assets/data/ring_lines.json';
  static const String seedPlacesAsset = 'assets/data/seed_places.json';
  static const String seedReviewsAsset = 'assets/data/seed_reviews.json';
}
