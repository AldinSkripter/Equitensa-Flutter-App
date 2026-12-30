import 'dart:typed_data';

import 'package:equitensa/data/pay_upload.dart';

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:equitensa/data/api_client.dart';
import 'package:equitensa/data/repository.dart';
import 'package:equitensa/domain/models.dart' show Country;
import 'package:equitensa/data/mobile_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('PKCE binding, one renewal for parallel calls, no cookie, no token after logout', () async {
    late Uri login;
    int refresh = 0;
    bool revoked = false;
    final api = ApiClient(
      native: true,
      persist: false,
      baseUrl: 'https://test.invalid',
      client: MockClient((request) async {
        expect(request.headers.containsKey('Cookie'), false);
        expect(request.headers.containsKey('Origin'), false);
        expect(request.followRedirects, false);
        switch (request.url.path) {
          case '/oauth/token':
            if (request.bodyFields['grant_type'] == 'authorization_code') {
              final verifier = request.bodyFields['code_verifier']!;
              expect(
                base64Url.encode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', ''),
                login.queryParameters['code_challenge'],
              );
            } else {
              refresh++;
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
            return http.Response(
              jsonEncode({
                'access_token': (refresh == 0 ? 'a' : 'b') * 43,
                'refresh_token': 'c' * 43,
                'token_type': 'Bearer',
              }),
              200,
            );
          case '/oauth/revoke':
            revoked = true;
            return http.Response('', 200);
          case '/api/v1/me':
            if (request.headers['Authorization'] == 'Bearer ${'a' * 43}') {
              return http.Response('{}', 401, headers: {'www-authenticate': 'Bearer'});
            }
            expect(request.headers['Authorization'], 'Bearer ${'b' * 43}');
            return http.Response('{"ok":true}', 200);
          default:
            throw StateError('Unexpected URL');
        }
      }),
    );
    final session = api.mobile!;
    login = await session.begin();
    final uri = Uri.parse(MobileSession.callback)
        .replace(queryParameters: {'code': 'd' * 43, 'state': login.queryParameters['state']});
    await expectLater(session.finish(uri.replace(scheme: 'other')), throwsA(isA<ApiException>()));
    await expectLater(session.finish(uri.replace(query: 'state=wrong&code=test')), throwsA(isA<ApiException>()));
    await session.finish(uri);
    await expectLater(session.finish(uri), throwsA(isA<ApiException>()));
    await Future.wait([api.getJson('/me'), api.getJson('/me')]);
    expect(refresh, 1);
    await session.logout();
    expect(revoked, true);
    await expectLater(api.getJson('/me'), throwsA(isA<ApiException>()));
  });
  const lab = String.fromEnvironment('MOBILE_LAB');
  test('shared Express API using actual browser consent and bearer session', () async {
    final server = await Process.start('node', ['scripts/mobile-lab.mjs'], workingDirectory: lab);
    addTearDown(() => server.kill());
    final line = await server.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .firstWhere((s) => s.startsWith('Temporary login'));
    const base = 'http://127.0.0.1:3107';
    final api = ApiClient(native: true, persist: false, baseUrl: base);
    final session = api.mobile!;
    final url = await session.begin();
    expect((await http.get(url)).statusCode, 200);
    final headers = {'Origin': base, 'Content-Type': 'application/json'};
    final login = await http.post(
      Uri.parse('$base/api/auth/login'),
      headers: headers,
      body: jsonEncode({'email': 'flutter@example.invalid', 'password': line.split(' ').last}),
    );
    headers['Cookie'] = login.headers['set-cookie']!.split(';').first;
    final web = jsonDecode((await http.get(Uri.parse('$base/api/me'), headers: headers)).body);
    final approve = await http.post(
      Uri.parse('$base/api/mobile/authorize'),
      headers: headers,
      body: jsonEncode({
        ...url.queryParameters,
        'email': web['user']['email'],
        'company': web['company']['id'],
        'decision': 'allow',
      }),
    );
    await session.finish(Uri.parse(jsonDecode(approve.body)['redirect']));
    expect((await api.getJson('/me'))['company'], web['company']);
    expect((await api.getJson('/finance'))['state'], isA<Map>());
    await api.getJson('/billing');
    await api.getJson('/pay-office/spaces');
    await api.getJson('/finance-spaces');
    final upload = PayUpload(api);
    try {
      final bytes = Uint8List(4194304 + 113);
      final progress = <double>[];
      final id = await upload.transfer(
        'test.csv',
        bytes.length,
        Stream.fromIterable([Uint8List.sublistView(bytes, 0, 5000), Uint8List.sublistView(bytes, 5000)]),
        progress.add,
      );
      expect(progress.length, 2);
      expect(progress.last, 1);
      expect((await api.getJson('/pay-imports/$id'))['job']['uploadedBytes'], bytes.length);
    } finally {
      await upload.discard();
    }
    await session.logout();

    final repo = EquitensaRepository(api);
    await repo.login('flutter@example.invalid', line.split(' ').last);
    expect(api.hasSession, isFalse);
    final identity = await repo.me();
    expect(identity.emailVerified, isTrue);
    await repo.approveDevice(identity);
    expect(api.hasSession, isTrue);
    expect(api.account.hasSession, isFalse);
    expect((await repo.me()).company.id, identity.company.id);
    await repo.logout();
    expect(api.hasSession, isFalse);

    api.selectedPlan='finance_business';
    final terms = await api.account.getJson('/contracts/DE');
    await repo.register(companyName:'Flutter Test', email:'new@example.invalid',
      password:line.split(' ').last, country:Country.de, acceptance:{
      'legalVersion':terms['version'], 'signer':'QA Test','street':'Testweg 1','postal':'10115','city':'Berlin',
    });
    final unverified=await repo.me();
    expect(unverified.emailVerified,isFalse);
    await expectLater(repo.approveDevice(unverified),throwsA(isA<ApiException>().having((e)=>e.code,'code','EMAIL_NOT_VERIFIED')));
    expect(api.hasSession,isFalse);
    await repo.logout();
  }, skip: lab.isEmpty);
}
