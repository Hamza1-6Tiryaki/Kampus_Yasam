import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class MediaUploadResult {
  const MediaUploadResult({
    required this.urlOrLocalPath,
    required this.isRemote,
  });

  final String urlOrLocalPath;

  /// Yüklenemediyse false; [urlOrLocalPath] telefondaki dosyadır.
  final bool isRemote;
}

abstract interface class MediaService {
  Future<MediaUploadResult> uploadPhoto(String localPath);
}

typedef ImageCompressorFn =
    Future<String> Function(
      String inputPath, {
      required int maxDimensionPx,
      required int quality,
    });

/// Dosyayı depoya koyup herkese açık bağlantısını döndürür.
typedef StorageUploadFn =
    Future<String> Function(
      String objectPath,
      Uint8List bytes,
      String contentType,
    );

/// Görseli küçültüp Supabase Storage'a yükler. Hata fırlatmaz: oturum ya da
/// internet yoksa telefondaki dosyayı döndürür.
class SupabaseStorageMediaService implements MediaService {
  SupabaseStorageMediaService({
    required this.compressor,
    this.maxDimensionPx = 720,
    this.quality = 65,
    this.timeout = const Duration(seconds: 12),
    String? Function()? userId,
    StorageUploadFn? upload,
  }) : _userId = userId ?? _currentUserId,
       _upload = upload ?? _uploadToSupabase;

  static const bucket = 'report-photos';

  /// Küçültülmüş dosyaların uzantısı; yeniden küçültme atlanır.
  static const compressedSuffix = '.kucuk.jpg';

  final ImageCompressorFn compressor;
  final int maxDimensionPx;
  final int quality;
  final Duration timeout;
  final String? Function() _userId;
  final StorageUploadFn _upload;

  static final _random = Random.secure();

  static String? _currentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null; // Sunucu ayarlı değil.
    }
  }

  static Future<String> _uploadToSupabase(
    String objectPath,
    Uint8List bytes,
    String contentType,
  ) async {
    final storage = Supabase.instance.client.storage.from(bucket);
    await storage.uploadBinary(
      objectPath,
      bytes,
      fileOptions: FileOptions(contentType: contentType),
    );
    return storage.getPublicUrl(objectPath);
  }

  @override
  Future<MediaUploadResult> uploadPhoto(String localPath) async {
    var path = localPath;
    // Bekleyen kuyruktaki kopya zaten küçültülmüş; ikinci kez bozulmasın.
    if (!localPath.toLowerCase().endsWith(compressedSuffix)) {
      try {
        path = await compressor(
          localPath,
          maxDimensionPx: maxDimensionPx,
          quality: quality,
        );
      } catch (_) {}
    } // Küçültülemezse özgün dosya yüklenir.
    try {
      final userId = _userId();
      if (userId != null) {
        final (extension, contentType) = switch (path.toLowerCase()) {
          final p when p.endsWith('.png') => ('png', 'image/png'),
          final p when p.endsWith('.webp') => ('webp', 'image/webp'),
          _ => ('jpg', 'image/jpeg'),
        };
        final time = DateTime.now().millisecondsSinceEpoch;
        final suffix = _random.nextInt(0xFFFFFF).toRadixString(16);
        final url = await _upload(
          // Sunucu, kullanıcının yalnızca kendi klasörüne yazmasına izin verir.
          '$userId/${time}_$suffix.$extension',
          await File(path).readAsBytes(),
          contentType,
        ).timeout(timeout);
        if (path != localPath) {
          try {
            await File(path).delete(); // Geçici küçük kopya diskü doldurmasın.
          } on FileSystemException {
            // Zaten silinmiş.
          }
        }
        return MediaUploadResult(urlOrLocalPath: url, isRemote: true);
      }
    } catch (_) {} // Ağ hatası ya da okunamayan dosya.
    return MediaUploadResult(urlOrLocalPath: path, isRemote: false);
  }
}
