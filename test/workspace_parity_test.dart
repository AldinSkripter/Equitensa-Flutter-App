import 'dart:async';

import 'package:equitensa/features/workspace/hr_review.dart';

import 'dart:convert';

import 'package:equitensa/data/api_client.dart';
import 'package:equitensa/data/mobile_session.dart';
import 'package:equitensa/features/workspace/scenario.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('Annual merge matches IDs independent of order and rejects missing or duplicate staff', () {
    final staff = [
      {'internal_id': 'a', 'gender': 'M'},
      {'internal_id': 'b', 'gender': 'F'},
    ];
    final annual = [
      {'internal_id': 'b', 'gender': '', 'base_annual': '1200'},
      {'internal_id': 'a', 'base_annual': '2400'},
    ];
    final merged = mergeAnnual(staff, annual);
    expect(merged.first['base_annual'], '2400');
    expect(merged.last['gender'], 'F');
    expect(() => mergeAnnual(staff, [annual.first]), throwsFormatException);
    expect(() => mergeAnnual(staff, [annual.first, annual.first]), throwsFormatException);
    expect(() => mergeAnnual([staff.first, staff.first], annual), throwsFormatException);
  });

  test('Pay simulation checks unrounded gaps and actual hours', () {
    final m = {'id': 'm', 'gender': 'M', 'total': 100000, 'hours': 2000};
    Map<String, dynamic> woman(int total, int hours) => {'id': 'f', 'gender': 'F', 'total': total, 'hours': hours};
    for (final value in [95001, 95000, 94999]) {
      final s = simulate([m, woman(value, 2000)], {});
      expect(s.alert, value <= 95000);
      expect(s.annual, closeTo((100000 - value) / 1000, 1e-10));
    }
    expect(simulate([m], {}).alert, isNull);
    final adjusted = simulate([m, woman(49000, 1000)], {'f': 100000});
    expect(adjusted.cents, 100000);
    expect(adjusted.hourly, 0);
    expect(adjusted.annual, 50);
    expect(() => simulate([m, woman(1, 0)], {}), throwsArgumentError);
  });
  test('Pay and Finance scopes are independent and late replies rejected', () async {
    final started = Completer<void>(), done = Completer<void>();
    final api = ApiClient(
      native: true,
      persist: false,
      baseUrl: 'https://test.invalid',
      client: MockClient((req) async {
        if (req.url.path == '/oauth/token') {
          return http.Response(
            jsonEncode({'access_token': 'a' * 43, 'refresh_token': 'c' * 43, 'token_type': 'Bearer'}),
            200,
          );
        }
        if (req.url.path.endsWith('/slow')) {
          started.complete();
          await done.future;
        }
        return http.Response(jsonEncode({'pay': req.headers['X-Pay-Company'], ...req.url.queryParameters}), 200);
      }),
    );
    final s = api.mobile!;
    Future<void> login() async {
      final login = await s.begin();
      await s.finish(
        Uri.parse(MobileSession.callback)
            .replace(queryParameters: {'code': 'd' * 43, 'state': login.queryParameters['state']}),
      );
    }

    await login();
    s.selectCompany(finance: false, id: '00000000-0000-4000-8000-000000000000');
    s.selectCompany(finance: true, id: '00000000-0000-4000-8000-000000000001');
    expect(await api.getJson('/me'), {'pay': null});
    expect(await api.getJson('/billing'), {'pay': '00000000-0000-4000-8000-000000000000'});
    expect(await api.getJson('/finance/documents?year=2026'), {
      'pay': null,
      'workspace': '00000000-0000-4000-8000-000000000001',
      'year': '2026',
    });
    await expectLater(api.getJson('/finance?workspace=three'), throwsA(isA<ApiException>()));
    final response = expectLater(api.getJson('/finance/slow'), throwsA(isA<ApiException>()));
    await started.future;
    s.selectCompany(finance: true, id: '00000000-0000-4000-8000-000000000002');
    done.complete();
    await response;
    await s.logout();
    await login();
    expect(await api.getJson('/finance'), {'pay': null});
    expect(await api.getJson('/billing'), {'pay': null});
  });
}
