import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import 'media_service.dart';

/// Test edilebilir Supabase Storage yükleme delegasyonu.
typedef SupabaseBinaryUploadFn =
    Future<String> Function({
      required String bucket,
      required String objectPath,
      required Uint8List bytes,
      required String contentType,
    });

Future<String> _identityCompressor(
  String inputPath, {
  required int maxDimensionPx,
  required int quality,
}) async => inputPath;

/// İhbar fotoğraflarını doğrudan Supabase Storage (`report-photos`) üzerine
/// yükleyen medya servisi. Ek Cloudinary hesabı gerektirmez; çevrimdışı veya
/// hata durumunda çökmeden yerel dosya yoluna düşer (`isRemote: false`).
class SupabaseStorageMediaService implements MediaService {
  SupabaseStorageMediaService({
    SupabaseClient? client,
    this.bucket = AppConfig.supabasePhotoBucket,
    ImageCompressorFn? compressor,
    this.maxDimensionPx = AppConfig.maxPhotoDimensionPx,
    this.quality = AppConfig.photoCompressQuality,
    this.timeout = const Duration(seconds: 12),
    SupabaseBinaryUploadFn? uploadOverride,
    String? Function()? userIdOverride,
  }) : _client = client,
       _compressor = compressor ?? _identityCompressor,
       _uploadOverride = uploadOverride,
       _userIdOverride = userIdOverride;

  final SupabaseClient? _client;
  final String bucket;
  final ImageCompressorFn _compressor;
  final int maxDimensionPx;
  final int quality;
  final Duration timeout;
  final SupabaseBinaryUploadFn? _uploadOverride;
  final String? Function()? _userIdOverride;

  static final _random = Random.secure();

  SupabaseClient? _resolveClient() {
    if (_client != null) return _client;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<MediaUploadResult> uploadPhoto(
    String localPath, {
    String folder = 'kampus_yasam',
  }) async {
    var workingPath = localPath;
    String? compressWarning;
    try {
      workingPath = await _compressor(
        localPath,
        maxDimensionPx: maxDimensionPx,
        quality: quality,
      );
    } catch (_) {
      workingPath = localPath;
      compressWarning = 'Sıkıştırma başarısız oldu; özgün dosya kullanıldı.';
    }

    final file = File(workingPath);
    final Uint8List fileBytes;
    try {
      if (!await file.exists()) {
        return MediaUploadResult(
          urlOrLocalPath: workingPath,
          isRemote: false,
          byteSize: 0,
          fallbackNote:
              compressWarning ??
              'Yerel fotoğraf dosyası bulunamadı; yerel yol korundu.',
        );
      }
      fileBytes = await file.readAsBytes();
    } catch (_) {
      return MediaUploadResult(
        urlOrLocalPath: workingPath,
        isRemote: false,
        byteSize: 0,
        fallbackNote:
            compressWarning ??
            'Yerel fotoğraf okunamadı; yerel yol ile devam edildi.',
      );
    }

    final client = _uploadOverride == null ? _resolveClient() : null;
    final userId = _userIdOverride != null
        ? _userIdOverride()
        : client?.auth.currentUser?.id;

    if (userId == null || userId.isEmpty) {
      return MediaUploadResult(
        urlOrLocalPath: workingPath,
        isRemote: false,
        byteSize: fileBytes.length,
        fallbackNote:
            'Supabase oturumu hazır değil; fotoğraf yerel olarak saklandı.',
      );
    }

    if (_uploadOverride == null && client == null) {
      return MediaUploadResult(
        urlOrLocalPath: workingPath,
        isRemote: false,
        byteSize: fileBytes.length,
        fallbackNote:
            'Supabase istemcisi başlatılmadı; fotoğraf yerel olarak saklandı.',
      );
    }

    final (ext, contentType) = _inferExtensionAndMime(workingPath);
    final objectPath = _buildObjectPath(userId: userId, extension: ext);

    try {
      final String publicUrl;
      if (_uploadOverride case final uploadFn?) {
        publicUrl = await uploadFn(
          bucket: bucket,
          objectPath: objectPath,
          bytes: fileBytes,
          contentType: contentType,
        ).timeout(timeout);
      } else {
        final storage = client!.storage.from(bucket);
        await storage
            .uploadBinary(
              objectPath,
              fileBytes,
              fileOptions: FileOptions(contentType: contentType, upsert: false),
            )
            .timeout(timeout);
        publicUrl = storage.getPublicUrl(objectPath);
      }

      if (publicUrl.startsWith('https://') && publicUrl.length <= 500) {
        return MediaUploadResult(
          urlOrLocalPath: publicUrl,
          isRemote: true,
          byteSize: fileBytes.length,
        );
      }

      return MediaUploadResult(
        urlOrLocalPath: workingPath,
        isRemote: false,
        byteSize: fileBytes.length,
        fallbackNote:
            'Supabase Storage geçerli HTTPS URL dönmedi; yerel dosya kullanıldı.',
      );
    } catch (_) {
      return MediaUploadResult(
        urlOrLocalPath: workingPath,
        isRemote: false,
        byteSize: fileBytes.length,
        fallbackNote:
            'Supabase Storage yüklemesi başarısız oldu; çevrimdışı güvenlik ağıyla yerel dosya kullanıldı.',
      );
    }
  }

  static String _buildObjectPath({
    required String userId,
    required String extension,
  }) {
    final safeUser = userId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final ts = DateTime.now().toUtc().millisecondsSinceEpoch;
    final suffix = _random.nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return '$safeUser/${ts}_$suffix.$extension';
  }

  static (String, String) _inferExtensionAndMime(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return ('png', 'image/png');
    if (lower.endsWith('.webp')) return ('webp', 'image/webp');
    return ('jpg', 'image/jpeg');
  }
}
