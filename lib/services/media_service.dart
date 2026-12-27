import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../config/app_config.dart';
import 'supabase_media_service.dart';

/// Görsel yükleme/sıkıştırma işleminin sonucu.
class MediaUploadResult {
  const MediaUploadResult({
    required this.urlOrLocalPath,
    required this.isRemote,
    required this.byteSize,
    this.fallbackNote,
  });

  /// Cloudinary HTTPS bağlantısı veya çevrimdışı düşüşte yerel dosya yolu.
  final String urlOrLocalPath;
  final bool isRemote;
  final int byteSize;
  final String? fallbackNote;
}

/// Görseli yükleme öncesi sıkıştıran takılabilir delegasyon.
///
/// `flutter_image_compress` bağlanana kadar varsayılan olarak özgün dosya
/// yolunu değiştirilmeden döner.
typedef ImageCompressorFn =
    Future<String> Function(
      String inputPath, {
      required int maxDimensionPx,
      required int quality,
    });

Future<String> _identityCompressor(
  String inputPath, {
  required int maxDimensionPx,
  required int quality,
}) async => inputPath;

/// İhbar ve yorum fotoğraflarını sıkıştırıp buluta yükleyen servis sözleşmesi.
abstract interface class MediaService {
  Future<MediaUploadResult> uploadPhoto(
    String localPath, {
    String folder = 'kampus_yasam',
  });
}

/// Ek paket gerektirmeden doğrudan `dart:io` `HttpClient` ile Cloudinary
/// unsigned `multipart/form-data` yüklemesi yapan medya servisi.
///
/// Cloudinary yapılandırılmamışsa veya ağ erişimi kesilirse çökmeden yerel
/// dosya yoluna düşer (`isRemote: false`).
class CloudinaryMediaService implements MediaService {
  CloudinaryMediaService({
    this.cloudName = AppConfig.cloudinaryCloudName,
    this.uploadPreset = AppConfig.cloudinaryUploadPreset,
    ImageCompressorFn? compressor,
    this.maxDimensionPx = AppConfig.maxPhotoDimensionPx,
    this.quality = AppConfig.photoCompressQuality,
    this.timeout = const Duration(seconds: 12),
    HttpClient Function()? httpClientFactory,
    Uri? endpointOverride,
    MediaService? fallbackMediaService,
    bool enableSupabaseFallback = true,
  }) : _compressor = compressor ?? _identityCompressor,
       _httpClientFactory = httpClientFactory ?? HttpClient.new,
       _endpointOverride = endpointOverride,
       _fallbackMediaService =
           fallbackMediaService ??
           (enableSupabaseFallback && AppConfig.isSupabaseConfigured
               ? SupabaseStorageMediaService(timeout: timeout)
               : null);

  final String cloudName;
  final String uploadPreset;
  final ImageCompressorFn _compressor;
  final int maxDimensionPx;
  final int quality;
  final Duration timeout;
  final HttpClient Function() _httpClientFactory;
  final Uri? _endpointOverride;
  final MediaService? _fallbackMediaService;

  bool get isConfigured => cloudName.isNotEmpty && uploadPreset.isNotEmpty;

  @override
  Future<MediaUploadResult> uploadPhoto(
    String localPath, {
    String folder = 'kampus_yasam',
  }) async {
    String workingPath = localPath;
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

    if (!isConfigured) {
      if (_fallbackMediaService case final fallback?) {
        return fallback.uploadPhoto(workingPath, folder: folder);
      }
      return MediaUploadResult(
        urlOrLocalPath: workingPath,
        isRemote: false,
        byteSize: fileBytes.length,
        fallbackNote:
            'Cloudinary yapılandırılmadı; fotoğraf yerel olarak saklandı.',
      );
    }

    final endpoint =
        _endpointOverride ??
        Uri.https('api.cloudinary.com', '/v1_1/$cloudName/image/upload');
    final boundary =
        '----KampusYasamBoundary${DateTime.now().microsecondsSinceEpoch}';
    final bodyBytes = _buildMultipartBody(
      boundary: boundary,
      uploadPreset: uploadPreset,
      folder: folder,
      fileName: _extractSafeFileName(workingPath),
      fileBytes: fileBytes,
    );

    final client = _httpClientFactory();
    client.connectionTimeout = timeout;
    try {
      final request = await client.postUrl(endpoint).timeout(timeout);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      request.contentLength = bodyBytes.length;
      request.add(bodyBytes);

      final response = await request.close().timeout(timeout);
      final responseBody = await utf8.decodeStream(response).timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return MediaUploadResult(
          urlOrLocalPath: workingPath,
          isRemote: false,
          byteSize: fileBytes.length,
          fallbackNote:
              'Cloudinary yanıt kodu ${response.statusCode}; yerel dosya kullanıldı.',
        );
      }

      final decoded = jsonDecode(responseBody);
      if (decoded is Map<String, dynamic>) {
        final secureUrl = (decoded['secure_url'] ?? decoded['url']) as Object?;
        if (secureUrl is String && secureUrl.isNotEmpty) {
          return MediaUploadResult(
            urlOrLocalPath: secureUrl,
            isRemote: true,
            byteSize: fileBytes.length,
          );
        }
      }

      return MediaUploadResult(
        urlOrLocalPath: workingPath,
        isRemote: false,
        byteSize: fileBytes.length,
        fallbackNote:
            'Cloudinary yanıtında geçerli URL bulunamadı; yerel dosya kullanıldı.',
      );
    } catch (_) {
      return MediaUploadResult(
        urlOrLocalPath: workingPath,
        isRemote: false,
        byteSize: fileBytes.length,
        fallbackNote:
            'Ağ yüklemesi başarısız oldu; çevrimdışı güvenlik ağıyla yerel dosya kullanıldı.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static Uint8List _buildMultipartBody({
    required String boundary,
    required String uploadPreset,
    required String folder,
    required String fileName,
    required Uint8List fileBytes,
  }) {
    final builder = BytesBuilder(copy: false);

    void writeTextField(String name, String value) {
      builder.add(
        utf8.encode(
          '--$boundary\r\n'
          'Content-Disposition: form-data; name="$name"\r\n'
          '\r\n'
          '$value\r\n',
        ),
      );
    }

    writeTextField('upload_preset', uploadPreset);
    if (folder.isNotEmpty) {
      writeTextField('folder', folder);
    }

    final mimeType = _inferMimeType(fileName);
    builder.add(
      utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="file"; filename="$fileName"\r\n'
        'Content-Type: $mimeType\r\n'
        '\r\n',
      ),
    );
    builder.add(fileBytes);
    builder.add(utf8.encode('\r\n--$boundary--\r\n'));

    return builder.takeBytes();
  }

  static String _extractSafeFileName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final raw = normalized.split('/').last.trim();
    final sanitized = raw.replaceAll(RegExp(r'["\r\n]'), '');
    return sanitized.isEmpty ? 'report.jpg' : sanitized;
  }

  static String _inferMimeType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }
}
