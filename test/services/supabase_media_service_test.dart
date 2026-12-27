import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/config/app_config.dart';
import 'package:kampus_yasam/services/services.dart';

void main() {
  late Directory tempDir;
  late File samplePhoto;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('kampus_media_test_');
    samplePhoto = File('${tempDir.path}/buzlanma.jpg')
      ..writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('SupabaseStorageMediaService sıkıştırır ve HTTPS URL döner', () async {
    var compressedCalls = 0;
    String? capturedBucket;
    String? capturedPath;
    String? capturedMime;
    int? capturedBytes;

    final service = SupabaseStorageMediaService(
      userIdOverride: () => 'user-123-abc',
      compressor: (input, {required maxDimensionPx, required quality}) async {
        compressedCalls++;
        expect(maxDimensionPx, AppConfig.maxPhotoDimensionPx);
        expect(quality, AppConfig.photoCompressQuality);
        return input;
      },
      uploadOverride:
          ({
            required bucket,
            required objectPath,
            required bytes,
            required contentType,
          }) async {
            capturedBucket = bucket;
            capturedPath = objectPath;
            capturedMime = contentType;
            capturedBytes = bytes.length;
            return 'https://proje.supabase.co/storage/v1/object/public/$bucket/$objectPath';
          },
    );

    final result = await service.uploadPhoto(samplePhoto.path);
    expect(compressedCalls, 1);
    expect(result.isRemote, isTrue);
    expect(result.byteSize, 8);
    expect(capturedBucket, AppConfig.supabasePhotoBucket);
    expect(capturedPath, startsWith('user-123-abc/'));
    expect(capturedPath, endsWith('.jpg'));
    expect(capturedMime, 'image/jpeg');
    expect(capturedBytes, 8);
    expect(result.urlOrLocalPath, startsWith('https://proje.supabase.co/'));
  });

  test(
    'oturum yokken veya ağ hatasında çökmeden yerel dosyaya düşer',
    () async {
      final noSession = SupabaseStorageMediaService(
        userIdOverride: () => null,
        uploadOverride:
            ({
              required bucket,
              required objectPath,
              required bytes,
              required contentType,
            }) async => 'https://never.called',
      );
      final r1 = await noSession.uploadPhoto(samplePhoto.path);
      expect(r1.isRemote, isFalse);
      expect(r1.urlOrLocalPath, samplePhoto.path);
      expect(r1.byteSize, 8);

      final failing = SupabaseStorageMediaService(
        userIdOverride: () => 'user-1',
        uploadOverride:
            ({
              required bucket,
              required objectPath,
              required bytes,
              required contentType,
            }) async => throw const SocketException('ağ yok'),
      );
      final r2 = await failing.uploadPhoto(samplePhoto.path);
      expect(r2.isRemote, isFalse);
      expect(r2.urlOrLocalPath, samplePhoto.path);
      expect(r2.fallbackNote, contains('çevrimdışı'));
    },
  );

  test(
    'Cloudinary yapılandırılmadığında Supabase fallback servisine devreder',
    () async {
      var compressCount = 0;
      final supabaseFallback = SupabaseStorageMediaService(
        userIdOverride: () => 'uid-42',
        uploadOverride:
            ({
              required bucket,
              required objectPath,
              required bytes,
              required contentType,
            }) async =>
                'https://proje.supabase.co/storage/v1/object/public/$bucket/$objectPath',
      );

      final media = CloudinaryMediaService(
        cloudName: '',
        uploadPreset: '',
        compressor: (input, {required maxDimensionPx, required quality}) async {
          compressCount++;
          return input;
        },
        fallbackMediaService: supabaseFallback,
      );

      final result = await media.uploadPhoto(samplePhoto.path);
      expect(compressCount, 1);
      expect(result.isRemote, isTrue);
      expect(result.urlOrLocalPath, contains('/report-photos/uid-42/'));
    },
  );
}
