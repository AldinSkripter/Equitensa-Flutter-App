import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/files.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../data/api_client.dart';
import '../pay/pay_modules.dart' show payAction;
import 'workspace_widgets.dart';
import 'scenario.dart';
import 'hr_review.dart';

final _money = NumberFormat.currency(locale: 'de_DE', symbol: '€');
String money(dynamic cents) => cents is num ? _money.format(cents / 100) : '—';

class MobileTools extends ConsumerWidget {
  const MobileTools({super.key, required this.finance});
  final bool finance;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiClientProvider);
    final owner = ref.watch(sessionProvider).value?.company;
    final active = ref.watch(activeCompaniesProvider)[finance];
    final module = finance ? 'Finance' : 'Pay';
    final team = finance ? '/finance/team' : '/pay-office/team';
    final integrations = finance ? '/finance/accounting' : '/integrations/direct';
    final year = ref.watch(payYearProvider);
    if (owner == null) return const SizedBox.shrink();
    return RemotePage(
      title: '$module · Firmen & Tools',
      load: (_) async {
        final paths = {
          'spaces': finance ? '/finance-spaces' : '/pay-office/spaces',
          if (active == null || (!finance && active.role == 'admin')) 'team': team,
          if (active == null) 'connections': integrations,
          if (!finance && active == null) 'avv': '/pay-office/avv',
          if (active == null && ref.read(activeCompaniesProvider)[false] == null) 'invoices': '/subscription-invoices',
          if (!finance) 'plan': '/billing',
        };
        final data = <String, dynamic>{};
        await Future.wait(
          paths.entries.map((e) async {
            try {
              data[e.key] = await api.getJson(e.value);
            } on ApiException catch (error) {
              data[e.key] = {'failure': error.code};
            }
          }),
        );
        return data;
      },
      builder: (context, ref, d, reload) {
        final spaces = object(d['spaces']);
        final teamData = object(d['team']);
        final members = records(teamData[finance ? 'data' : 'members']);
        final connections = object(d['connections']);
        final plan = object(object(d['plan'])['order']);
        final invoices = object(d['invoices']);
        final avv = object(d['avv']);
        void change(CompanyChoice? choice) {
          ref.read(activeCompaniesProvider.notifier).select(finance, choice);
          context.go(finance ? '/finance' : '/pay');
        }

        Widget company(Data item) {
          final info = finance ? item : object(item['company']);
          final choice = (id: info['id'].toString(), name: info['name'].toString(), role: item['role'].toString());
          final reader = choice.role == 'reader';
          return entryCard(
            context,
            choice.name,
            reader ? 'Leserechte · Mitarbeiterbericht $year (PDF)' : choice.role,
            trailing: Icon(
              reader
                  ? Icons.download
                  : choice.id == active?.id
                  ? Icons.check_circle
                  : Icons.chevron_right,
            ),
            onTap: reader
                ? () => payAction(context, () async {
                    final bytes = await api.mobile!.workerReport(choice.id, year);
                    await shareBytes(bytes, 'Pay-$year.pdf', 'application/pdf');
                  })
                : () => change(choice),
          );
        }

        Future<void> download(String path, String name, String ext) async {
          final bytes = await api.getBytes(path);
          await shareBytes(bytes, '$name.$ext', ext == 'pdf' ? 'application/pdf' : 'application/xml');
        }

        Future<void> add() async {
          final result = await editData(
            context,
            title: 'Teammitglied hinzufügen',
            fields: [
              const Input('email', 'E-Mail', 'E-pošta', required: true),
              Input(
                'role',
                'Rolle',
                'Vloga',
                required: true,
                options: finance
                    ? {'editor': 'Bearbeitung', 'accountant': 'Buchhaltung'}
                    : {
                        if (active == null) 'admin': 'Admin',
                        'hr': 'HR',
                        'reader': 'Betriebsrat',
                        'partner': 'Partner',
                        'entity': 'Unternehmensgruppe',
                      },
              ),
            ],
            save: (v) async {
              if (!await confirmAction(context, 'Zugriff erteilen?', "${v['email']} · ${v['role']}")) return;
              await api.postJson(team, v);
            },
          );
          if (result != null) reload();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle('Arbeitsbereich'),
            entryCard(
              context,
              owner.name,
              'Mein Unternehmen',
              onTap: () => change(null),
              trailing: Icon(active == null ? Icons.check_circle : Icons.chevron_right),
            ),
            if (spaces['failure'] != null) NoticeBanner(spaces['failure'].toString()),
            for (final row in records(spaces[finance ? 'data' : 'clients'])) company(row),
            if (plan.isNotEmpty) entryCard(context, 'Equitensa Pay · ${plan['plan']}', '${plan['status']}'),
            if (!finance)
              entryCard(
                context,
                'Was-wäre-wenn-Simulation',
                'Gehaltsanpassungen · $year',
                trailing: const Icon(Icons.insights),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ScenarioPage(year: year))),
              ),
            if (d.containsKey('team')) ...[
              SectionTitle('Team · ${active?.name ?? owner.name}'),
              if (teamData['failure'] != null)
                NoticeBanner(teamData['failure'].toString())
              else ...[
                for (final member in members)
                  entryCard(
                    context,
                    member['email'].toString(),
                    member['role'].toString(),
                    trailing: IconButton(
                      tooltip: 'Entfernen',
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () => payAction(context, () async {
                        if (!await confirmAction(context, 'Zugriff entfernen?', member['email'].toString())) return;
                        await api.postJson(
                          team,
                          finance ? {'email': member['email'], 'role': 'remove'} : {'remove': member['id']},
                        );
                        reload();
                      }),
                    ),
                  ),
                EqButton(label: 'Teammitglied hinzufügen', onPressed: add),
              ],
            ],
            if (active == null) ...[
              SectionTitle('Integrationen'),
              if (connections['failure'] != null || connections['enabled'] == false)
                NoticeBanner(finance ? 'Buchhaltungszugriff ab Business.' : 'HR-Anbindungen ab Growth.')
              else
                for (final provider in (finance ? accounting : hr).entries)
                  Connector(
                    provider: provider.key,
                    name: provider.value,
                    finance: finance,
                    connected: (connections['connected'] as List? ?? []).contains(provider.key),
                    reload: reload,
                    year: year,
                  ),
            ],
            if (d.containsKey('invoices')) ...[
              SectionTitle('Aborechnungen · ${owner.name}'),
              if (invoices['failure'] != null)
                NoticeBanner(invoices['failure'].toString())
              else if (records(invoices['items']).isEmpty)
                const NoticeBanner('Noch keine Rechnungen.'),
              for (final i in records(invoices['items']))
                entryCard(
                  context,
                  (i['number'] ?? i['product'] ?? 'Rechnung').toString(),
                  "${money(i['gross'])} · ${i['status']}\n${i['due'] ?? ''}",
                  trailing: i['ready'] == true && i['status'] != 'void'
                      ? Wrap(
                          children: [
                            for (final ext in ['pdf', 'xml'])
                              TextButton(
                                onPressed: () => payAction(
                                  context,
                                  () => download("/subscription-invoices/${i['id']}/$ext", "RE-${i['id']}", ext),
                                ),
                                child: Text(ext.toUpperCase()),
                              ),
                          ],
                        )
                      : null,
                ),
            ],
            if (d.containsKey('avv')) ...[
              const SectionTitle('Auftragsverarbeitung'),
              if (avv['failure'] != null) NoticeBanner(avv['failure'].toString()),
              for (final v in records(avv['history']))
                entryCard(
                  context,
                  'AVV · ${v['at'] ?? ''}',
                  'PDF',
                  onTap: () =>
                      payAction(context, () => download("/pay-office/avv/${v['hash']}/pdf", "AVV-${v['hash']}", 'pdf')),
                ),
              EqButton(
                label: 'AVV prüfen',
                onPressed: () => editData(
                  context,
                  title: 'Vertragsdaten',
                  fields: const [
                    Input('name', 'Firma', 'Firma', required: true),
                    Input('street', 'Straße', 'Straße', required: true),
                    Input('postal', 'PLZ', 'PLZ', required: true),
                    Input('city', 'Ort', 'Ort', required: true),
                    Input('vat', 'USt-IdNr.', 'USt-IdNr.', required: true),
                  ],
                  initial: {'name': owner.name},
                  save: (v) async {
                    final preview = await api.postJson('/pay-office/avv', {'client': v});
                    if (!context.mounted) return;
                    final accept = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('AVV prüfen'),
                        content: SingleChildScrollView(child: SelectableText(preview['text'])),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('AVV verbindlich akzeptieren'),
                          ),
                        ],
                      ),
                    );
                    if (accept != true) return;
                    await api.postJson('/pay-office/avv', {'client': v, 'accept': true, 'hash': preview['hash']});
                    reload();
                  },
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

const accounting = {
  'lexware': 'Lexware Office',
  'sevdesk': 'sevDesk',
  'butler': 'BuchhaltungsButler',
  'candis': 'Candis',
};
const hr = {
  'personio': 'Personio',
  'hibob': 'HiBob',
  'bamboohr': 'BambooHR',
  'factorial': 'Factorial',
  'kenjo': 'Kenjo',
};

class Connector extends ConsumerWidget {
  const Connector({
    super.key,
    required this.finance,
    required this.provider,
    required this.name,
    required this.connected,
    required this.reload,
    required this.year,
  });
  final bool finance, connected;
  final String provider, name;
  final VoidCallback reload;
  final int year;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiClientProvider);
    final path = finance ? '/finance/accounting/$provider' : '/integrations/direct/$provider';
    final idLabel = const {
      'personio': 'Client ID',
      'hibob': 'Service User ID',
      'bamboohr': 'Subdomain',
      'butler': 'API Client',
    }[provider];
    Future<void> run(String action, [int page = 0]) async {
      if (action == 'connect') {
        final result = await editData(
          context,
          title: name,
          fields: [
            if (idLabel != null) Input('client', idLabel, idLabel, required: true),
            if (provider == 'candis') const Input('inbox', 'Candis Inbox', 'Candis Inbox', required: true),
            if (provider == 'butler')
              const Input('secret', 'API Secret', 'API Secret', kind: 'password', required: true),
            Input(
              finance ? 'key' : 'secret',
              'API Key / Token',
              'API Key / Token',
              kind: 'password',
              required: provider != 'candis',
            ),
          ],
          save: (v) async {
            await api.postJson(path + (finance ? '/connect' : '/save'), v);
          },
        );
        if (result != null) reload();
        return;
      }
      if (action == 'delete' && !await confirmAction(context, 'Verbindung löschen?', name)) return;
      final data = await api.postJson('$path/$action', {'year': year, 'page': page});
      if (!context.mounted) return;
      if (action == 'delete') {
        reload();
        return;
      }
      if (action == 'contacts') {
        final contacts = records(data['items']);
        if (contacts.isEmpty && page == 0 && data['more'] != true) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Keine Kontakte gefunden.')));
          return;
        }
        final chosen = <int>{};
        final ok = await showDialog<int>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
              title: Text('$name · Kontakte auswählen'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Seite ${page + 1} · Max. 50 Kontakte pro Import'),
                    for (var i = 0; i < contacts.length; i++)
                      CheckboxListTile(
                        value: chosen.contains(i),
                        title: Text(contacts[i]['name'] ?? '—'),
                        subtitle: Text(contacts[i]['city'] ?? ''),
                        onChanged: (v) => update(() {
                          if (v == true && chosen.length < 50) {
                            chosen.add(i);
                          } else {
                            chosen.remove(i);
                          }
                        }),
                      ),
                  ],
                ),
              ),
              actions: [
                if (chosen.isEmpty && page > 0)
                  TextButton(onPressed: () => Navigator.pop(ctx, page - 1), child: const Text('Zurück')),
                if (chosen.isEmpty && data['more'] == true)
                  TextButton(onPressed: () => Navigator.pop(ctx, page + 1), child: const Text('Weiter')),
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
                TextButton(
                  onPressed: chosen.isEmpty ? null : () => Navigator.pop(ctx, -1),
                  child: Text('Importieren (${chosen.length})'),
                ),
              ],
            ),
          ),
        );
        if (ok == null || !context.mounted) return;
        if (ok >= 0) return run(action, ok);
        final revision = (await ref.read(financeProvider.future)).state.revision;
        final response = await api.postJson('$path/import', {
          'items': [for (final i in chosen) contacts[i]],
          'revision': revision,
        });
        if (!context.mounted) return;
        ref.invalidate(financeProvider);
        final result = object(response['result']);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Importiert: ${result['added']} · Übersprungen: ${result['skipped']}")));
        return;
      }
      if (action == 'sync') {
        final rows = records(data['rows']);
        final batch = await Navigator.push<String>(
          context,
          MaterialPageRoute(
            builder: (_) => HrReview(name: name, year: year, rows: rows, path: path),
          ),
        );
        if (batch != null && context.mounted) {
          context.push('/pay/import?batch=${Uri.encodeQueryComponent(batch)}');
        }
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$name · Verbindung erfolgreich')));
    }

    return entryCard(
      context,
      name,
      connected ? 'Verbunden' : 'Nicht verbunden',
      trailing: connected
          ? PopupMenuButton<String>(
              onSelected: (action) => payAction(context, () => run(action)),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'test', child: Text('Verbindung testen')),
                if (!finance) const PopupMenuItem(value: 'sync', child: Text('Datenvorschau')),
                if (finance && provider != 'candis')
                  const PopupMenuItem(value: 'contacts', child: Text('Kontakte importieren')),
                const PopupMenuItem(value: 'delete', child: Text('Verbindung löschen')),
              ],
            )
          : IconButton(
              tooltip: 'Verbinden',
              icon: const Icon(Icons.add_link),
              onPressed: () => payAction(context, () => run('connect')),
            ),
    );
  }
}

class MobileSubscription extends ConsumerWidget {
  const MobileSubscription({super.key, required this.finance});
  final bool finance;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeCompaniesProvider)[finance];
    final label = finance ? 'Finance' : 'Pay';
    return RemotePage(
      key: ValueKey(active?.id),
      title: '$label · Paket & Abrechnung',
      load: (ref) => ref.read(apiClientProvider).getJson(finance ? '/finance' : '/billing'),
      builder: (context, ref, d, reload) {
        final order = finance ? object(object(d['state'])['subscription']) : object(d['order']);
        final plans = records(d['plans']);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(active?.name ?? ref.read(sessionProvider).value?.company.name ?? label),
            if (order.isEmpty) NoticeBanner(d['subscriptionStatus']?.toString() ?? 'Kein aktives Paket'),
            if (order.isNotEmpty)
              entryCard(
                context,
                '$label · ${order['plan']}',
                [
                  order['status'],
                  order['cycle'] ?? order['interval'],
                  if (order['paidSeats'] != null) '${order['paidSeats']} Plätze',
                ].whereType<String>().join(' · '),
              ),
            if (plans.isNotEmpty) SectionTitle(finance ? 'Monatliche Grundpreise' : 'Jährliche Abrechnung'),
            for (final p in plans)
              entryCard(
                context,
                p['name'].toString(),
                finance
                    ? '${money(p['monthlyCents'])} / Monat · ${p['includedSeats']} inkl.'
                    : "${_money.format(p['annual'])} / Jahr",
                trailing: p['id'] == order['plan'] ? const Icon(Icons.check_circle)
                    : order.isEmpty && p['id']==ref.read(apiClientProvider).selectedPlan
                    ? const Text('Vorauswahl') : null,
              ),
            if (active == null) ...[
              const SizedBox(height: 16),
              EqButton(
                label: 'Im Browser verwalten',
                onPressed: () => payAction(
                  context,
                  () => ref.read(apiClientProvider).web(finance ? '/finance?page=subscription' : '/'),
                ),
              ),
            ] else
              const NoticeBanner('Die Abrechnung verwaltet das Unternehmen.'),
          ],
        );
      },
    );
  }
}
