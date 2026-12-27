import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _mail = 'ayse@ogr.atauni.edu.tr';

void main() {
  late Directory dir;
  late HttpServer server;
  late bool online;
  String? serverEmail;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('uye');
    online = true;
    serverEmail = _mail;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (!online) {
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith('/rpc/is_staff')) {
        request.response.write('true');
        await request.response.close();
        return;
      }
      request.response.write(
        jsonEncode([
          if (serverEmail != null) {'email': serverEmail},
        ]),
      );
      await request.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    // Kaydetme sürerken Windows klasörü sildirmez.
    for (var i = 0; dir.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        if (i == 20) rethrow;
      }
    }
  });

  /// Oturumu açık telefonda uygulamayı yeni açar.
  Future<SupabaseAuthService> open() async {
    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'anahtar',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    final expiresAt =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
        1000;
    String part(Object json) =>
        base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
    await client.auth.setInitialSession(
      jsonEncode({
        'access_token':
            '${part({'alg': 'HS256', 'typ': 'JWT'})}'
            '.${part({'exp': expiresAt, 'sub': 'u1'})}.${part('imza')}',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': expiresAt,
        'refresh_token': 'r',
        'user': {
          'id': 'u1',
          'aud': 'authenticated',
          'created_at': '2026-12-27T00:00:00Z',
          'app_metadata': <String, dynamic>{},
          'user_metadata': <String, dynamic>{},
          'is_anonymous': true,
        },
      }),
    );
    return SupabaseAuthService(
      client.auth,
      client: client,
      store: AccountStore(() async => dir),
      retryDelay: const Duration(milliseconds: 100),
    );
  }

  Future<void> waitFor(SupabaseAuthService auth, {required bool member}) => auth
      .watchAccount()
      .firstWhere((a) => a?.isMember == member)
      .timeout(const Duration(seconds: 5));

  test('üye internetsiz açılışta üye kalır', () async {
    await waitFor(await open(), member: true);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    online = false;
    final account = await (await open())
        .watchAccount()
        .firstWhere((a) => a!.isMember)
        .timeout(const Duration(seconds: 5));
    expect(account!.email, _mail);
    expect(account.isStaff, isTrue);
  });

  test('e-posta okunamadıysa bağlantı gelince yeniden okunur', () async {
    online = false;
    final auth = await open();
    final member = waitFor(auth, member: true);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    online = true;
    await member;
  });

  test('sunucuda silinen e-posta telefonda da silinir', () async {
    final store = AccountStore(() async => dir);
    await store.write('u1', const Account(email: _mail));
    serverEmail = null;
    final auth = await open();
    final seen = <bool>[];
    final sub = auth.watchAccount().listen((a) => seen.add(a!.isMember));
    addTearDown(sub.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(seen.last, isFalse);
    expect((await store.read('u1'))!.isMember, isFalse);
    expect(await store.read('baska'), isNull);
  });
}
