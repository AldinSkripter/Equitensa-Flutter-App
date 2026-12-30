import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/api_client.dart';
import 'auth_widgets.dart';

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
      await api.web(widget.page == 'finance' ? '/finance?page=subscription' : '/');
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = trOf(ref);
    final title = switch (widget.page) {
      'finance' => t('Finance verwalten', 'Upravljanje Finance'),
      'security' => t('Kontosicherheit', 'Varnost računa'),
      'retention' => t('Datenschutz', 'Zasebnost'),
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
                    t(
                      'Öffnen Sie Equitensa im Browser. Kehren Sie anschließend zur App zurück.',
                      'Odprite Equitensa v brskalniku in se nato vrnite v aplikacijo.',
                    ),
                  ),
                  const SizedBox(height: 24),
                  EqButton(
                    label: t('Im Browser öffnen', 'Odpri v brskalniku'),
                    busy: busy,
                    onPressed: open,
                  ),
                  if (failed) Text(t('Bitte erneut versuchen.', 'Poskusite znova.')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DeviceConsent extends ConsumerStatefulWidget {
  const DeviceConsent({super.key});
  @override
  ConsumerState<DeviceConsent> createState() => _DeviceConsentState();
}

class _DeviceConsentState extends ConsumerState<DeviceConsent> {
  bool busy = false;
  String? error;
  Future<void> connect() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).approveDevice();
    } on ApiException catch (e) {
      if (mounted) setState(() => error = errorMessage(trOf(ref), e));
    } catch (_) {
      if (mounted) setState(() => error = 'Verbindung fehlgeschlagen. Bitte erneut versuchen.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = trOf(ref);
    final me = ref.watch(sessionProvider).value;
    if (me == null) return const SizedBox.shrink();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.phonelink_lock, size: 48, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 20),
          Text(t('Dieses Gerät verbinden?', 'Povežem to napravo?'), style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 18),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(me.company.name, style: Theme.of(context).textTheme.titleLarge),
                Text(me.email),
                const SizedBox(height: 16),
                Text(
                  t(
                    'Die App darf Pay- und Finance-Daten mit Ihren Berechtigungen lesen und ändern.',
                    'Aplikacija lahko bere in spreminja podatke Pay in Finance v okviru vaših dovoljenj.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (error != null) Text(error!),
          EqButton(label: t('Zugriff erlauben', 'Dovoli dostop'), busy: busy, onPressed: connect),
          TextButton(
            onPressed: busy ? null : () => ref.read(sessionProvider.notifier).logout(),
            child: Text(t('Abbrechen', 'Prekliči')),
          ),
        ],
      ),
    );
  }
}
