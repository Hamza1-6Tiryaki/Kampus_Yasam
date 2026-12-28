import 'package:latlong2/latlong.dart';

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

/// Supabase değerleri derlemede `--dart-define-from-file` ile verilir, depoya
/// eklenmez.
class AppConfig {
  AppConfig._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  /// Aynı türden iki ihbar bu kadar yakınsa aynı ihbar sayılır.
  static const double deduplicationRadiusMeters = 30;

  /// Sunum Modu'nda seçilebilen sabit konumlar.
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

  /// OpenStreetMap yollarından üretilir: tool/kampus_haritasi.py
  static const String campusGraphAsset = 'assets/data/campus_graph.json';
  static const String campusBaseAsset = 'assets/data/campus_base.json';
  static const String busLinesAsset = 'assets/data/bus_lines.json';
  static const String ringLinesAsset = 'assets/data/ring_lines.json';
  static const String assistantKnowledgeAsset =
      'assets/data/asistan_bilgi.json';
  static const String assistantModelAsset = 'assets/data/asistan_model.json';
  static const String coursesAsset = 'assets/data/dersler.json.gz';
  static const String seedPlacesAsset = 'assets/data/seed_places.json';
  static const String seedReviewsAsset = 'assets/data/seed_reviews.json';
}
