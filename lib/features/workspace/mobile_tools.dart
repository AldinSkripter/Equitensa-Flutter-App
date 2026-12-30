import '../../core/i18n.dart';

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
      title: Tr.of(context)('$module · Firmen & Tools', '$module · Companies and tools'),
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
            reader
                ? Tr.of(context)(
                    'Leserechte · Mitarbeiterbericht $year (PDF)',
                    'Read-only · employee report $year (PDF)',
                  )
                : choice.role,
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
            title: Tr.of(context)('Teammitglied hinzufügen', 'Add team member'),
            fields: [
              const Input('email', 'E-Mail', 'Email', required: true),
              Input(
                'role',
                'Rolle',
                'Role',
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
              if (!await confirmAction(
                context,
                Tr.of(context)('Zugriff erteilen?', 'Grant access?'),
                "${v['email']} · ${v['role']}",
              )) {
                return;
              }
              await api.postJson(team, v);
            },
          );
          if (result != null) reload();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(Tr.of(context)('Arbeitsbereich', 'Workspace')),
            entryCard(
              context,
              owner.name,
              Tr.of(context)('Mein Unternehmen', 'My company'),
              onTap: () => change(null),
              trailing: Icon(active == null ? Icons.check_circle : Icons.chevron_right),
            ),
            if (spaces['failure'] != null) NoticeBanner(spaces['failure'].toString()),
            for (final row in records(spaces[finance ? 'data' : 'clients'])) company(row),
            if (plan.isNotEmpty) entryCard(context, 'Equitensa Pay · ${plan['plan']}', '${plan['status']}'),
            if (!finance)
              entryCard(
                context,
                Tr.of(context)('Was-wäre-wenn-Simulation', 'What-if simulator'),
                Tr.of(context)('Gehaltsanpassungen · $year', 'Pay adjustments · $year'),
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
                      tooltip: Tr.of(context)('Entfernen', 'Remove'),
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () => payAction(context, () async {
                        if (!await confirmAction(
                          context,
                          Tr.of(context)('Zugriff entfernen?', 'Remove access?'),
                          member['email'].toString(),
                        )) {
                          return;
                        }
                        await api.postJson(
                          team,
                          finance ? {'email': member['email'], 'role': 'remove'} : {'remove': member['id']},
                        );
                        reload();
                      }),
                    ),
                  ),
                EqButton(label: Tr.of(context)('Teammitglied hinzufügen', 'Add team member'), onPressed: add),
              ],
            ],
            if (active == null) ...[
              SectionTitle(Tr.of(context)('Integrationen', 'Integrations')),
              if (connections['failure'] != null || connections['enabled'] == false)
                NoticeBanner(
                  finance
                      ? Tr.of(context)('Buchhaltungszugriff ab Business.', 'Accounting access from Business.')
                      : Tr.of(context)('HR-Anbindungen ab Growth.', 'HR connections from Growth.'),
                )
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
              SectionTitle(Tr.of(context)('Aborechnungen · ${owner.name}', 'Subscription invoices · ${owner.name}')),
              if (invoices['failure'] != null)
                NoticeBanner(invoices['failure'].toString())
              else if (records(invoices['items']).isEmpty)
                NoticeBanner(Tr.of(context)('Noch keine Rechnungen.', 'No invoices yet.')),
              for (final i in records(invoices['items']))
                entryCard(
                  context,
                  (i['number'] ?? i['product'] ?? Tr.of(context)('Rechnung', 'Invoice')).toString(),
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
              SectionTitle(Tr.of(context)('Auftragsverarbeitung', 'Data processing agreement')),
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
                label: Tr.of(context)('AVV prüfen', 'Review DPA'),
                onPressed: () => editData(
                  context,
                  title: Tr.of(context)('Vertragsdaten', 'Contract details'),
                  fields: const [
                    Input('name', 'Firma', 'Company', required: true),
                    Input('street', 'Straße', 'Street', required: true),
                    Input('postal', 'PLZ', 'Postcode', required: true),
                    Input('city', 'Ort', 'City', required: true),
                    Input('vat', 'USt-IdNr.', 'VAT ID', required: true),
                  ],
                  initial: {'name': owner.name},
                  save: (v) async {
                    final preview = await api.postJson('/pay-office/avv', {'client': v});
                    if (!context.mounted) return;
                    final accept = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(Tr.of(context)('AVV prüfen', 'Review DPA')),
                        content: SingleChildScrollView(child: SelectableText(preview['text'])),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text(Tr.of(context)('Abbrechen', 'Cancel')),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: Text(Tr.of(context)('AVV verbindlich akzeptieren', 'Accept binding DPA')),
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
              const Input('secret', 'API Secret', 'API secret', kind: 'password', required: true),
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
      if (action == 'delete' &&
          !await confirmAction(context, Tr.of(context)('Verbindung löschen?', 'Delete connection?'), name)) {
        return;
      }
      final data = await api.postJson('$path/$action', {'year': year, 'page': page});
      if (!context.mounted) return;
      if (action == 'delete') {
        reload();
        return;
      }
      if (action == 'contacts') {
        final contacts = records(data['items']);
        if (contacts.isEmpty && page == 0 && data['more'] != true) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(Tr.of(context)('Keine Kontakte gefunden.', 'No contacts found.'))));
          return;
        }
        final chosen = <int>{};
        final ok = await showDialog<int>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
              title: Text(Tr.of(context)('$name · Kontakte auswählen', '$name · Select contacts')),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      Tr.of(context)(
                        'Seite ${page + 1} · Max. 50 Kontakte pro Import',
                        'Page ${page + 1} · Up to 50 contacts per import',
                      ),
                    ),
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
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, page - 1),
                    child: Text(Tr.of(context)('Zurück', 'Back')),
                  ),
                if (chosen.isEmpty && data['more'] == true)
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, page + 1),
                    child: Text(Tr.of(context)('Weiter', 'Continue')),
                  ),
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text(Tr.of(context)('Abbrechen', 'Cancel'))),
                TextButton(
                  onPressed: chosen.isEmpty ? null : () => Navigator.pop(ctx, -1),
                  child: Text(Tr.of(context)('Importieren (${chosen.length})', 'Import (${chosen.length})')),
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
        ).showSnackBar(
          SnackBar(
            content: Text(
              Tr.of(context)(
                "Importiert: ${result['added']} · Übersprungen: ${result['skipped']}",
                'Imported: ${result['added']} · Skipped: ${result['skipped']}',
              ),
            ),
          ),
        );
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(Tr.of(context)('$name · Verbindung erfolgreich', '$name · Connection successful'))),
      );
    }

    return entryCard(
      context,
      name,
      connected ? Tr.of(context)('Verbunden', 'Connected') : Tr.of(context)('Nicht verbunden', 'Not connected'),
      trailing: connected
          ? PopupMenuButton<String>(
              onSelected: (action) => payAction(context, () => run(action)),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'test', child: Text(Tr.of(context)('Verbindung testen', 'Test connection'))),
                if (!finance)
                  PopupMenuItem(value: 'sync', child: Text(Tr.of(context)('Datenvorschau', 'Preview data'))),
                if (finance && provider != 'candis')
                  PopupMenuItem(
                    value: 'contacts',
                    child: Text(Tr.of(context)('Kontakte importieren', 'Import contacts')),
                  ),
                PopupMenuItem(value: 'delete', child: Text(Tr.of(context)('Verbindung löschen', 'Delete connection'))),
              ],
            )
          : IconButton(
              tooltip: Tr.of(context)('Verbinden', 'Connect'),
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
      title: Tr.of(context)('$label · Paket & Abrechnung', '$label · Plan and billing'),
      load: (ref) => ref.read(apiClientProvider).getJson(finance ? '/finance' : '/billing'),
      builder: (context, ref, d, reload) {
        final order = finance ? object(object(d['state'])['subscription']) : object(d['order']);
        final plans = records(d['plans']);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(active?.name ?? ref.read(sessionProvider).value?.company.name ?? label),
            if (order.isEmpty)
              NoticeBanner(
                d['subscriptionStatus']?.toString() ?? Tr.of(context)('Kein aktives Paket', 'No active plan'),
              ),
            if (order.isNotEmpty)
              entryCard(
                context,
                '$label · ${order['plan']}',
                [
                  order['status'],
                  order['cycle'] ?? order['interval'],
                  if (order['paidSeats'] != null)
                    Tr.of(context)('${order['paidSeats']} Plätze', '${order['paidSeats']} seats'),
                ].whereType<String>().join(' · '),
              ),
            if (plans.isNotEmpty)
              SectionTitle(
                finance
                    ? Tr.of(context)('Monatliche Grundpreise', 'Monthly base prices')
                    : Tr.of(context)('Jährliche Abrechnung', 'Annual billing'),
              ),
            for (final p in plans)
              entryCard(
                context,
                Tr.of(context).label(p['name'].toString()),
                finance
                    ? Tr.of(context)(
                        '${money(p['monthlyCents'])} / Monat · ${p['includedSeats']} inkl.',
                        '${money(p['monthlyCents'])} / month · ${p['includedSeats']} included',
                      )
                    : Tr.of(context)("${_money.format(p['annual'])} / Jahr", '${_money.format(p['annual'])} / year'),
                trailing: p['id'] == order['plan']
                    ? const Icon(Icons.check_circle)
                    : order.isEmpty && p['id'] == ref.read(apiClientProvider).selectedPlan
                    ? Text(Tr.of(context)('Vorauswahl', 'Preselected'))
                    : null,
              ),
            if (active == null) ...[
              const SizedBox(height: 16),
              EqButton(
                label: Tr.of(context)('Im Browser verwalten', 'Manage in browser'),
                onPressed: () => payAction(
                  context,
                  () => ref.read(apiClientProvider).web(finance ? '/finance?page=subscription' : '/'),
                ),
              ),
            ] else
              NoticeBanner(
                Tr.of(context)('Die Abrechnung verwaltet das Unternehmen.', 'Billing is managed by your company.'),
              ),
          ],
        );
      },
    );
  }
}
