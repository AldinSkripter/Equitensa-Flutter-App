import '../../core/i18n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../domain/models.dart';
import '../pay/pay_modules.dart' show payAction;
import '../workspace/mobile_tools.dart' show accounting;
import '../workspace/workspace_widgets.dart';

class Dispatch extends ConsumerStatefulWidget {
  const Dispatch({super.key, required this.doc, required this.snapshot});
  final FinDoc doc;
  final FinanceSnapshot snapshot;
  @override
  ConsumerState<Dispatch> createState() => _DispatchState();
}

class _DispatchState extends ConsumerState<Dispatch> {
  bool busy = false;
  Future<void> run(String action) async {
    if (busy) return;
    setState(() => busy = true);
    final api = ref.read(apiClientProvider), d = widget.doc, s = widget.snapshot.state;
    final target = '/finance/documents/${d.id}/$action';
    final enabled = object(s.raw['reminders'])[d.id] == null;
    var changed = false;
    await payAction(context, () async {
      if (action == 'accounting') {
        final data = await api.getJson('/finance/accounting');
        if (!mounted) return;
        final options = [
          for (final entry in accounting.entries)
            if ((data['connected'] as List).contains(entry.key) &&
                object(data['history'])['${entry.key}:${d.id}'] == null)
              {'id': entry.key, 'label': entry.value},
        ];
        final provider = await choose(Tr.of(context)('Buchhaltung', 'Accounting'), options);
        if (provider == null || !mounted) return;
        final path = '/finance/accounting/$provider';
        final body = <String, dynamic>{'document': d.id, 'confirm': true};
        var destination = accounting[provider]!;
        if (provider == 'sevdesk') {
          final accounts = records((await api.postJson('$path/accounts', {'document': d.id}))['accounts']);
          if (!mounted) return;
          final id = await choose(Tr.of(context)('Konto wählen', 'Choose account'), accounts);
          if (id == null || !mounted) return;
          body['account'] = id;
          destination += ' · ${accounts.firstWhere((a) => a['id'] == id)['label']}';
        }
        if (!await confirmAction(context, 'E-Rechnung übertragen?', '${d.number} → $destination') || !mounted) return;
        await api.postJson('$path/send', body);
      } else {
        if (!await confirmAction(
              context,
              action == 'send'
                  ? Tr.of(context)('Original per E-Mail senden?', 'Send original by email?')
                  : enabled
                  ? Tr.of(context)('Automatische Erinnerung aktivieren?', 'Enable automatic reminders?')
                  : Tr.of(context)('Erinnerung deaktivieren?', 'Disable reminders?'),
              '${d.number} · ${d.customer.email}',
            ) ||
            !mounted) {
          return;
        }
        changed = true;
        await api.postJson(target, {
          'revision': s.revision,
          if (action == 'send') 'confirm': true,
          if (action == 'reminder') 'enabled': enabled,
        });
      }
      if (mounted) showSnack(context, action == 'reminder' ? Tr.of(context)('Einstellung gespeichert', 'Settings saved') : Tr.of(context)('Versand bestätigt', 'Delivery confirmed'));
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (changed) ref.invalidate(financeProvider);
  }

  Future<dynamic> choose(String title, List<Data> items) => showDialog<dynamic>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(title),
      children: [
        if (items.isEmpty)
          Padding(
            padding: EdgeInsets.all(20),
            child: Text(Tr.of(context)('Keine verfügbaren Ziele. Verbindungen und bisherige Übertragungen prüfen.', 'No destinations available. Check connections and previous transfers.')),
          ),
        for (final i in items)
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, i['id']), child: Text(i['label'].toString())),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final d = widget.doc, snap = widget.snapshot;
    if (d.raw['demo'] == true || d.raw['cancelledBy'] != null || d.raw['reversalOf'] != null) {
      return const SizedBox.shrink();
    }
    final events = records(d.raw['deliveries']);
    final sent = events.where((e) => e['channel'] == 'smtp' && e['kind'] == 'original').lastOrNull;
    Widget button(String action, String title) =>
        OutlinedButton(onPressed: busy ? null : () => run(action), child: Text(title));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sent != null)
          Text("E-Mail · ${sent['reference']}")
        else if (d.customer.email.isNotEmpty)
          button('send', Tr.of(context)('Original per E-Mail senden', 'Email original')),
        if (d.isUnpaid &&
            snap.hasFeature('expenses') &&
            d.customer.email.isNotEmpty &&
            !events.any((e) => e['kind'] == 'reminder'))
          button(
            'reminder',
            object(snap.state.raw['reminders'])[d.id] == null
                ? Tr.of(context)('Zahlungserinnerung aktivieren', 'Enable payment reminder')
                : Tr.of(context)('Zahlungserinnerung deaktivieren', 'Disable payment reminder'),
          ),
        if (d.isInvoice &&
            snap.hasFeature('accounting') &&
            d.originals.any((f) => ['zugferd', 'xrechnung'].contains(f['format'])))
          button('accounting', Tr.of(context)('An Buchhaltung senden', 'Send to accounting')),
      ],
    );
  }
}
