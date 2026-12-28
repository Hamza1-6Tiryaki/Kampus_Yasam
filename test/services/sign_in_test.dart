import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kampus_yasam/services/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Gerçek hesap servisi, sahte sunucuyla.
void main() {
  late HttpServer server;
  late SupabaseAuthService auth;
  late SupabaseClient client;
  late String answer;

  setUp(() async {
    answer = 'wrong';
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await utf8.decodeStream(request);
      final path = request.uri.path;
      String part(Object json) =>
          base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
      final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode(
          path.endsWith('/signup')
              ? {
                  'access_token':
                      '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
                      '${part({'sub': 'u1', 'exp': exp})}.x',
                  'token_type': 'bearer',
                  'expires_in': 3600,
                  'refresh_token': 'r',
                  'user': {
                    'id': 'u1',
                    'aud': 'authenticated',
                    'app_metadata': <String, Object>{},
                    'user_metadata': <String, Object>{},
                    'created_at': '2026-12-28T00:00:00Z',
                  },
                }
              : path.endsWith('_sign_in')
              ? answer
              : path.endsWith('/is_staff')
              ? false
              : <Object>[],
        ),
      );
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'anahtar',
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    auth = SupabaseAuthService(client.auth, client: client);
  });
  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  test('yanlış şifrede giriş ekranı hiç kapanmaz, boş oturum kalmaz', () async {
    final seen = <Account?>[];
    final sub = auth.watchAccount().listen(seen.add);
    for (final signIn in [auth.signInAsStudent, auth.signInAsAdmin]) {
      await expectLater(
        signIn('ayse@ogr.atauni.edu.tr', 'yanlis'),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.message,
            'mesaj',
            'E-posta veya şifre yanlış.',
          ),
        ),
      );
    }
    await pumpEventQueue();
    expect(seen.whereType<Account>(), isEmpty);
    expect(client.auth.currentUser, isNull);
    await sub.cancel();
  });

  test('doğru şifrede hesap tek seferde, tam olarak görünür', () async {
    answer = 'ok';
    final seen = <Account?>[];
    final sub = auth.watchAccount().listen(seen.add);
    await auth.signInAsStudent('ayse@ogr.atauni.edu.tr', 'dogru');
    await pumpEventQueue();
    expect(seen.whereType<Account>().map((a) => a.email).toSet(), {
      'ayse@ogr.atauni.edu.tr',
    });
    await sub.cancel();
  });

  test('yönetici girişi üyelik vermez', () async {
    answer = 'ok';
    await auth.signInAsAdmin(' Admin@Example.com ', 'dogru');
    await pumpEventQueue();
    final account = await auth.watchAccount().first;
    expect((account!.isMember, account.isStaff), (false, false));
  });
}
