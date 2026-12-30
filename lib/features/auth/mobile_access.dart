import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../core/i18n.dart';

class MobileAccess extends ConsumerStatefulWidget {
  const MobileAccess(this.page, {super.key});
  final String page;
  @override
  ConsumerState<MobileAccess> createState() => _AccessState();
}

class _AccessState extends ConsumerState<MobileAccess> {
  bool busy = false, failed = false;
  Future<void> open() async {
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final api = ref.read(apiClientProvider);
      if (widget.page == 'login') {
        final url = await api.mobile!.begin();
        if (!await launchUrl(url, mode: LaunchMode.externalApplication)) throw StateError('Browser');
      } else {
        await api.web(switch (widget.page) {
          'register' => '/?home=1#pricing',
          'finance' => '/finance?page=subscription',
          'forgot' => '/?login=1',
          _ => '/',
        });
      }
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = trOf(ref);
    final login = widget.page == 'login';
    final register = widget.page == 'register';
    final title = switch (widget.page) {
      'login' => t('Sicher anmelden', 'Varna prijava'),
      'register' => t('Paket auswählen', 'Izberite paket'),
      'finance' => t('Finance verwalten', 'Upravljanje Finance'),
      'security' => t('Kontosicherheit', 'Varnost računa'),
      'retention' => t('Datenschutz', 'Zasebnost'),
      'forgot' => t('Passwort vergessen?', 'Pozabljeno geslo?'),
      _ => t('Paket & Abrechnung', 'Paket in obračun'),
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/welcome')),
                  ),
                  const SizedBox(height: 24),
                  Text(title, style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 16),
                  Text(
                    login
                        ? t(
                            'Melden Sie sich im Browser bei Equitensa an. Bestätigen Sie den Zugriff, um zur App zurückzukehren.',
                            'V brskalniku se prijavite v Equitensa in potrdite dostop za vrnitev v aplikacijo.',
                          )
                        : t(
                            'Öffnen Sie Equitensa im Browser. Kehren Sie anschließend zur App zurück.',
                            'Odprite Equitensa v brskalniku in se nato vrnite v aplikacijo.',
                          ),
                  ),
                  const SizedBox(height: 24),
                  EqButton(
                    label: login
                        ? t('Im Browser anmelden', 'Prijava v brskalniku')
                        : t('Im Browser öffnen', 'Odpri v brskalniku'),
                    busy: busy,
                    onPressed: open,
                  ),
                  if (failed) Text(t('Bitte erneut versuchen.', 'Poskusite znova.')),
                  if (login)
                    TextButton(
                      onPressed: () => context.go('/forgot'),
                      child: Text(t('Passwort vergessen?', 'Pozabljeno geslo?')),
                    ),
                  if (register)
                    TextButton(onPressed: () => context.go('/login'), child: Text(t('Zum Login', 'Prijava'))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
