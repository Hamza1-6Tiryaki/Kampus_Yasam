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

  /// OpenStreetMap yollarından üretilir: tool/kampus_haritasi.py
  static const String campusGraphAsset = 'assets/data/campus_graph.json';
  static const String campusBaseAsset = 'assets/data/campus_base.json';
  static const String busLinesAsset = 'assets/data/bus_lines.json';
  static const String ringLinesAsset = 'assets/data/ring_lines.json';
  static const String assistantKnowledgeAsset =
      'assets/data/asistan_bilgi.json';
  static const String assistantModelAsset = 'assets/data/asistan_model.json';
  static const String coursesAsset = 'assets/data/dersler.json.gz';
  static const String placesAsset = 'assets/data/places.json';
}
