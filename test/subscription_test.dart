import 'dart:convert';

import 'package:equitensa/core/providers.dart';
import 'package:equitensa/data/api_client.dart';
import 'package:equitensa/domain/models.dart';
import 'package:equitensa/features/workspace/subscription.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class SignedIn extends SessionNotifier {
  @override
  Future<Me?> build() async => const Me(
    company: Company(id: 'company', name: 'Test GmbH', country: Country.de),
    email: 'test@example.com',
    role: 'hr_manager',
    emailVerified: true,
    mfaEnabled: true,
    demo: false,
  );
}

void main() {
  test('only Stripe HTTPS pages can launch from subscription controls', () {
    expect(stripeDestination(Uri.parse('https://checkout.stripe.com/c/pay')), isTrue);
    for (final url in [
      'https://equitensa.de',
      'http://billing.stripe.com',
      'https://checkout.stripe.com.example.com',
      'https://user@invoice.stripe.com',
    ]) {
      expect(stripeDestination(Uri.parse(url)), isFalse);
    }
  });
  for (final finance in [false, true]) {
    testWidgets('native ${finance ? 'Finance' : 'Pay'} invoice requires both contract review and order confirmation', (
      t,
    ) async {
      final calls = <Map>[];
      final id = finance ? 'finance_business' : 'growth';
      final client = ApiClient(
        baseUrl: 'https://test.invalid',
        persist: false,
        client: MockClient((req) async {
          if (req.url.path == '/api/contracts/DE') {
            return http.Response(
              jsonEncode({
                'version': 'v1',
                'docs': {'/agb': 'Terms', '/avv': 'Agreement', '/datenschutz': 'Privacy'},
              }),
              200,
            );
          }
          if (req.url.path == '/api/finance/quote') {
            return http.Response('{"paidSeats":2,"chargeCents":1999,"minimumTotalCents":23988}', 200);
          }
          expect(req.url.path, finance ? '/api/finance/checkout' : '/api/billing/checkout');
          calls.add(jsonDecode(req.body));
          return http.Response('{"paymentStatus":"PENDING_PAYMENT"}', 201);
        }),
      )..selectedPlan = id;
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(client), sessionProvider.overrideWith(SignedIn.new)],
      );
      addTearDown(container.dispose);
      container.read(languageOverrideProvider.notifier).set('en');
      await container.read(sessionProvider.future);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SubscriptionActions(
                  finance: finance,
                  order: const {},
                  reload: () {},
                  data: {
                    'mode': 'stripe',
                    'contractVersion': 'c1',
                    'invoiceAvailable': true,
                    'needsSubscription': true,
                    'plans': [
                      {'id': id, 'name': 'Plan', 'monthlyCents': 1999, 'annual': 6490, 'includedSeats': 2},
                    ],
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        await t.pump();
        await t.tap(f);
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        await t.pump();
      }

      await tap(find.byType(SwitchListTile));
      await tap(find.text('Review order'));
      for (var i = 0; i < 4; i++) {
        await t.enterText(find.byType(TextField).at(i), ['Test', 'Street 1', '12345', 'Berlin'][i]);
      }
      await tap(find.byType(CheckboxListTile));
      await tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Review order')));
      expect(calls, isEmpty);
      await tap(find.text('Order with obligation to pay'));
      expect(calls.single['interval'], finance ? 'monthly' : 'annual');
      expect(calls.single['invoice']['name'], 'Test GmbH');
      expect(calls.single['legalVersion'], 'v1');
      expect(calls.single['plan'], id);
      if (finance) {
        expect(calls.single['paidSeats'], 2);
      } else {
        expect(calls.single['contractVersion'], 'c1');
      }
    });
  }
}
