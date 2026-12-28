import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/services/services.dart';

void main() {
  late Directory dir;
  late File photo;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('gorsel');
    photo = File('${dir.path}/buz.jpg')..writeAsBytesSync([1, 2, 3, 4]);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  SupabaseStorageMediaService service({
    String? userId = 'kisi-1',
    StorageUploadFn? upload,
    ImageCompressorFn? compressor,
  }) => SupabaseStorageMediaService(
    compressor:
        compressor ??
        (path, {required maxDimensionPx, required quality}) async => path,
    userId: () => userId,
    upload: upload ?? (_, _, _) async => fail('yüklenmemeliydi'),
  );

  test('küçültülen görsel kişinin kendi klasörüne yüklenir', () async {
    final small = File('${dir.path}/kucuk.png')..writeAsBytesSync([9]);
    final result = await service(
      compressor: (path, {required maxDimensionPx, required quality}) async {
        expect((path, maxDimensionPx, quality), (photo.path, 720, 65));
        return small.path;
      },
      upload: (path, bytes, type) async {
        expect(path, matches(RegExp(r'^kisi-1/\d+_[0-9a-f]+\.png$')));
        expect((bytes.length, type), (1, 'image/png'));
        return 'https://proje.supabase.co/$path';
      },
    ).uploadPhoto(photo.path);
    expect(result.isRemote, isTrue);
    expect(result.urlOrLocalPath, startsWith('https://'));
  });

  test('küçültme başarısızsa özgün dosya yüklenir', () async {
    final result = await service(
      compressor: (_, {required maxDimensionPx, required quality}) =>
          throw Exception('bozuk'),
      upload: (_, bytes, _) async => 'https://x/${bytes.length}',
    ).uploadPhoto(photo.path);
    expect(result.urlOrLocalPath, 'https://x/4');
  });

  test('oturum, internet ya da dosya yoksa yerel yol döner', () async {
    for (final (media, path) in [
      (service(userId: null), photo.path),
      (
        service(upload: (_, _, _) => throw const SocketException('ağ yok')),
        photo.path,
      ),
      (service(), '${dir.path}/yok.jpg'),
    ]) {
      final result = await media.uploadPhoto(path);
      expect((result.isRemote, result.urlOrLocalPath), (false, path));
    }
  });
}
