import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';


import '../../data/api_client.dart';
import 'auth_widgets.dart';

import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../core/i18n.dart';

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
      if (mounted) setState(() => error = Tr.of(context)('Verbindung fehlgeschlagen. Bitte erneut versuchen.', 'Connection failed. Please try again.'));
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
          Text(t('Dieses Gerät verbinden?', 'Connect this device?'), style: Theme.of(context).textTheme.headlineSmall),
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
                    'The app can read and update Pay and Finance data within your permissions.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (error != null) Text(error!),
          EqButton(label: t('Zugriff erlauben', 'Allow access'), busy: busy, onPressed: connect),
          TextButton(
            onPressed: busy ? null : () => ref.read(sessionProvider.notifier).logout(),
            child: Text(t('Abbrechen', 'Cancel')),
          ),
        ],
      ),
    );
  }
}
