import 'package:equitensa/core/providers.dart';
import 'package:equitensa/core/i18n.dart';
import 'package:equitensa/domain/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only DE and EN are restored and the last explicit choice wins', () async {
    FlutterSecureStorage.setMockInitialValues({'equitensa_language': 'sl'});
    final app = ProviderContainer();
    addTearDown(app.dispose);
    expect(app.read(languageProvider), 'de');
    await Future<void>.delayed(Duration.zero);
    expect(app.read(languageProvider), 'de');
    await app.read(languageOverrideProvider.notifier).set('en');
    final restarted = ProviderContainer();
    addTearDown(restarted.dispose);
    restarted.read(languageProvider);
    await Future<void>.delayed(Duration.zero);
    expect(restarted.read(languageProvider), 'en');
    expect(restarted.read(authCountryProvider), Country.de);
    final third = ProviderContainer();
    addTearDown(third.dispose);
    await third.read(languageOverrideProvider.notifier).set('de');
    expect(third.read(languageProvider), 'de');
  });

  test('localised labels and server fallback stay independent of business data', () {
    const english = Tr('en');
    expect(english.label('Personalnummer'), 'Employee ID');
    expect(english.label('Rechnungen'), 'Invoices');
    expect(english.localized({'de': 'Original', 'sl': 'Legacy'}), 'Original');
    expect(english.localized({'de': 'Original', 'en': 'Translation'}), 'Translation');
  });
}
