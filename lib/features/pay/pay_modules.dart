import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../workspace/workspace_widgets.dart';
import 'import_reconciliation.dart';

Future<void> payAction(BuildContext context, Future<void> Function() work) async {
  try {
    await work();
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}

Widget spaced(Widget child) => Padding(padding: const EdgeInsets.only(bottom: 16), child: child);

class PayModuleScreen extends ConsumerWidget {
  const PayModuleScreen({super.key, required this.module});
  final String module;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = trOf(ref);
    final names = {
      'exports': t('Berichte & Exporte', 'Reports and exports'),
      'rights': t('Auskunftsrechte', 'Information rights'),
      'criteria': t('Entgeltkriterien', 'Criteria'),
      'obligations': t('Arbeitgebernachweise', 'Employer records'),
      'national': t('Nationaler Bericht', 'National report'),
      'payroll': t('Monatliche Abrechnung', 'Monthly billing'),
      'integrations': t('Daten & Integrationen', 'Data & integrations'),
      'retention': t('Datenschutz & Aufbewahrung', 'Privacy and retention'),
      'billing': t('Paket & Abrechnung', 'Plan & billing'),
    };
    return RemotePage(
      title: names[module] ?? module,
      load: (ref) async {
        final api = ref.read(apiClientProvider), y = ref.read(payYearProvider);
        final paths = switch (module) {
          'rights' => ['/requests', '/rights-notice?year=$y'],
          'criteria' => ['/pay-criteria?year=$y'],
          'obligations' => ['/employer-controls?year=$y'],
          'national' => ['/national-report?year=$y'],
          'payroll' => ['/payroll?year=$y'],
          'integrations' => ['/integrations', '/integrations/keys', '/integrations/batches', '/import/history?year=$y'],
          'retention' => ['/data-retention?year=$y', '/data-retention/receipts'],
          'billing' => ['/billing'],
          _ => ['/workflow?year=$y', '/reporting-plan?year=$y&audience=internal'],
        };
        final results = await Future.wait(paths.map((path)=>api.getJson(path)));
        return {'items': results, 'year': y};
      },
      builder: (context, ref, loaded, reload) {
        final items = records(loaded['items']), d = items.first, year = loaded['year'];
        final api = ref.read(apiClientProvider);
        Future<void> edit(
          String title,
          List<Input> fields,
          Data initial,
          String endpoint, {
          String? envelope,
          Data extra = const {},
        }) async {
          final result = await editData(
            context,
            title: title,
            fields: fields,
            initial: initial,
            save: (value) async {
              await api.postJson(endpoint, {
                'year': year,
                ...extra,
                if (envelope != null) envelope: value else ...value,
              });
            },
          );
          if (result != null) reload();
        }

        Widget button(String label, Future<void> Function() action) =>
            spaced(AsyncAction(label: label, action: action));
        Widget formats(String title, String endpoint, Data body) => entryCard(
          context,
          title,
          'PDF · TXT · HTML',
          onTap: () async {
            await editData(
              context,
              title: title,
              initial: {'format': 'pdf'},
              fields: [
                const Input('format', 'Format', 'Format', options: {'pdf': 'PDF', 'txt': 'TXT', 'html': 'HTML'}),
                if (body['kind'] == 'vacancy') Input('categories', 'Kategorien (leer = alle)', 'Categories (blank for all)', kind: 'list', options: {for (final key in object(object(d['document'])['ranges']).keys) key: key}),
              ],
              action: t('Herunterladen', 'Download'),
              save: (v) =>
                  downloadFile(context, ref, endpoint, 'equitensa-$module-$year.${v['format']}', body: {...body, ...v}),
            );
          },
        );
        List<Widget> content;
        switch (module) {
          case 'rights':
            final notice = object(items[1]['notice']);
            content = [
              button(
                t('Anfrage erfassen', 'Enter your request'),
                () => edit(
                  t('Neue Anfrage', 'New request'),
                  const [
                    Input('requesterLabel', 'Anfragende Person / Stelle', 'Requesting person or body', required: true),
                    Input(
                      'receivedOn',
                      'Eingegangen am (YYYY-MM-DD)',
                      'Received on (YYYY-MM-DD)',
                      kind: 'date',
                      required: true,
                    ),
                    Input(
                      'channel',
                      'Kanal',
                      'Channel',
                      options: {
                        'worker': 'Beschäftigte',
                        'representative': 'Vertretung',
                        'equality_body': 'Gleichbehandlungsstelle',
                        'labour_inspectorate': 'Arbeitsaufsicht',
                      },
                    ),
                    Input(
                      'kind',
                      'Anfragetyp',
                      'Request type',
                      options: {
                        'information': 'Entgeltinformation',
                        'clarification': 'Klarstellung',
                      },
                    ),
                    Input('note', 'Notiz', 'Note', kind: 'long'),
                  ],
                  {'receivedOn': Fmt.today(), 'channel': 'worker', 'kind': 'information'},
                  '/requests',
                ),
              ),
              for (final request in records(d['requests']))
                entryCard(
                  context,
                  '${request['requester_label']}',
                  '${request['state']} · ${request['due_on']}',
                  onTap: () async {
                    await showModalBottomSheet<void>(
                      context: context,
                      backgroundColor: context.eq.surface,
                      useSafeArea: true,
                      builder: (c) => ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(24),
                        children: [
                          Text(
                            '${request['requester_label']}',
                            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 20),
                          Text('${request['note'] ?? ''}'),
                          const SizedBox(height: 20),
                          EqButton(
                            label: t('Antwortdokument erstellen', 'Generate response document'),
                            onPressed: () {
                              Navigator.pop(c);
                              editData(
                                context,
                                title: t('Antwort erstellen', 'Create response'),
                                fields: const [
                                  Input(
                                    'internalId',
                                    'Interne Personalnummer (nicht gespeichert)',
                                    'Internal employee ID (not stored)',
                                    required: true,
                                  ),
                                  Input(
                                    'format',
                                    'Format',
                                    'Format',
                                    options: {'pdf': 'PDF', 'txt': 'TXT', 'html': 'HTML', 'json': 'JSON'},
                                  ),
                                ],
                                initial: {'format': 'pdf'},
                                action: t('Erstellen', 'Create'),
                                save: (v) => downloadFile(
                                  context,
                                  ref,
                                  '/requests/${request['id']}/answer',
                                  'equitensa-answer-$year.${v['format']}',
                                  body: {'year': year, ...v},
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          EqButton(
                            label: t('Antwortversand dokumentieren', 'Record response delivery'),
                            kind: BtnKind.secondary,
                            onPressed: () {
                              Navigator.pop(c);
                              edit(
                                t('Versand dokumentieren', 'Record delivery'),
                                const [
                                  Input('answeredOn', 'Beantwortet am (YYYY-MM-DD)', 'Answered on (YYYY-MM-DD)', kind: 'date'),
                                  Input('summary', 'Zusammenfassung / Beleg', 'Summary or evidence', kind: 'long'),
                                ],
                                {'answeredOn': Fmt.today()},
                                '/requests/${request['id']}/close',
                              );
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              SectionTitle(t('Jährliche Information', 'Annual notice')),
              entryCard(
                context,
                t('Information an alle Beschäftigten', 'Notice to all employees'),
                '${notice['contact'] ?? ''} · ${notice['sent_on'] ?? ''}',
                onTap: () => edit(
                  t('Jährliche Information', 'Annual notice'),
                  const [
                    Input('contact', 'Kontaktstelle', 'Contact point', required: true),
                    Input('sentOn', 'Gesendet am (YYYY-MM-DD)', 'Sent on (YYYY-MM-DD)', kind: 'date', required: true),
                  ],
                  {'contact': notice['contact'], 'sentOn': notice['sent_on'] ?? Fmt.today()},
                  '/rights-notice',
                ),
              ),
              button(t('Informationsvorlage herunterladen', 'Download notice template'), () async {
                await editData(
                  context,
                  title: t('Informationsvorlage', 'Notice template'),
                  fields: const [
                    Input('contact', 'Kontaktstelle', 'Contact point', required: true),
                    Input('format', 'Format', 'Format', options: {'pdf': 'PDF', 'txt': 'TXT', 'html': 'HTML'}),
                  ],
                  initial: {'contact': notice['contact'], 'format': 'pdf'},
                  save: (v) => downloadFile(
                    context,
                    ref,
                    '/rights-notice/document',
                    'equitensa-notice-$year.${v['format']}',
                    body: {'year': year, ...v},
                  ),
                );
              }),
            ];
          case 'criteria':
            final document = object(d['document']),
                ranges = object(document['ranges']),
                suggestions = object(d['suggestions']);
            content = [
              NoticeBanner(
                t(
                  'Entgeltbänder werden vom Arbeitgeber auf objektiven Kriterien festgelegt. Vorschläge sind keine automatische Entscheidung.',
                  'Employers set pay bands using objective criteria. Suggestions do not trigger automatic decisions.',
                ),
              ),
              const SizedBox(height: 18),
              button(t('Entgeltband hinzufügen', 'Add pay band'), () async {
                await editData(
                  context,
                  title: t('Entgeltband', 'Pay band'),
                  fields: const [
                    Input('category', 'Kategorie', 'Category', required: true),
                    Input('min', 'Minimum EUR / Jahr', 'Minimum EUR per year', kind: 'number', required: true),
                    Input('max', 'Maximum EUR / Jahr', 'Maximum EUR per year', kind: 'number', required: true),
                    Input('agreement', 'Kollektivvertrag', 'Collective agreement'),
                  ],
                  save: (v) async {
                    final next = copyData(document);
                    final r = object(next['ranges']);
                    r[v['category']] = {'min': v['min'], 'max': v['max'], 'agreement': v['agreement'] ?? ''};
                    next['ranges'] = r;
                    await api.postJson('/pay-criteria', next);
                  },
                );
                reload();
              }),
              for (final name in {...ranges.keys, ...suggestions.keys})
                entryCard(
                  context,
                  name,
                  ranges[name] == null
                      ? '${t('Noch kein bestätigtes Band', 'No confirmed band yet')} · P10 ${object(suggestions[name])['p10'] ?? '—'} · Median ${object(suggestions[name])['median'] ?? '—'} · P90 ${object(suggestions[name])['p90'] ?? '—'} EUR'
                      : '${object(ranges[name])['min']} – ${object(ranges[name])['max']} EUR',
                  onTap: () async {
                    final result = await editData(
                      context,
                      title: name,
                      fields: const [
                        Input('min', 'Minimum EUR / Jahr', 'Minimum EUR per year', kind: 'number'),
                        Input('max', 'Maximum EUR / Jahr', 'Maximum EUR per year', kind: 'number'),
                        Input('agreement', 'Kollektivvertrag', 'Collective agreement'),
                        Input('remove', 'Dieses Band entfernen', 'Remove this band', kind: 'bool'),
                      ],
                      initial: object(ranges[name]),
                      save: (v) async {
                        final next = copyData(document);
                        final r = object(next['ranges']);
                        if (v['remove'] == true) {
                          r.remove(name);
                        } else {
                          r[name] = {'min': v['min'], 'max': v['max'], 'agreement': v['agreement'] ?? ''};
                        }
                        next['ranges'] = r;
                        await api.postJson('/pay-criteria', next);
                      },
                    );
                    if (result != null) reload();
                  },
                ),
              button(
                t('Entgeltentwicklung bearbeiten', 'Edit pay progression'),
                () => edit(
                  t('Entgeltentwicklung', 'Pay progression'),
                  const [
                    Input(
                      'progression',
                      'Objektive Kriterien der Entwicklung',
                      'Objective progression criteria',
                      kind: 'long',
                    ),
                  ],
                  document,
                  '/pay-criteria',
                ),
              ),
              formats(t('Kriterien für Beschäftigte', 'Employee criteria'), '/pay-criteria/document', {
                'year': year,
                'kind': 'criteria',
              }),
              formats(t('Gehaltsangaben für Stellenanzeigen', 'Pay details for job listings'), '/pay-criteria/document', {
                'year': year,
                'kind': 'vacancy',
              }),
            ];
          case 'obligations':
            final document = object(d['document']), entries = object(document['records']), state = object(d['state']);
            const controlNames = {
              'scope': 'Anwendungsbereich',
              'recruitment': 'Einstellung',
              'criteriaAccess': 'Kriterienzugang',
              'payDisclosure': 'Entgelt-Geheimhaltung',
              'accessibility': 'Barrierefreiheit',
              'distribution': 'Berichtszustellung',
              'privacy': 'Datenschutz',
              'socialDialogue': 'Sozialer Dialog',
              'remedies': 'Rechtsdurchsetzung',
              'procurement': 'Öffentliche Aufträge',
              'retaliation': 'Benachteiligungsschutz',
              'nationalReview': 'Nationale Regeln',
            };
            content = [
              NoticeBanner(
                t(
                  'Nachweise sind Angaben des Arbeitgebers und keine unabhängige Rechtsprüfung.',
                  'Evidence is supplied by the employer without independent legal review.',
                ),
              ),
              const SizedBox(height: 16),
              for (final entry in controlNames.entries)
                entryCard(
                  context,
                  t.label(entry.value),
                  '${object(entries[entry.key])['status'] ?? 'open'}${state['stale'] == true ? t(' · veraltet',' · outdated') : ''}',
                  onTap: () async {
                    final result = await editData(
                      context,
                      title: t.label(entry.value),
                      fields: [
                        Input(
                          'status',
                          'Stand',
                          'Status',
                          options: {
                            'open': 'Offen',
                            'recorded': 'Nachweis erfasst',
                            if (entry.key == 'procurement') 'not_applicable': 'Nicht anwendbar',
                          },
                        ),
                        const Input('owner', 'Verantwortlich', 'Responsible'),
                        const Input('reviewedOn', 'Geprüft am (YYYY-MM-DD)', 'Reviewed on (YYYY-MM-DD)', kind: 'date'),
                        const Input('evidence', 'Nachweis / Referenz', 'Evidence or reference', kind: 'long'),
                        const Input('action', 'Offene Maßnahme', 'Pending action', kind: 'long'),
                        const Input('due', 'Frist (YYYY-MM-DD)', 'Deadline (YYYY-MM-DD)', kind: 'date'),
                      ],
                      initial: object(entries[entry.key]),
                      save: (v) async {
                        final next = copyData(document);
                        final r = object(next['records']);
                        r[entry.key] = v;
                        next['records'] = r;
                        next['snapshotId'] = d['snapshotId'];
                        await api.postJson('/employer-controls', {'year': year, 'document': next});
                      },
                    );
                    if (result != null) reload();
                  },
                ),
              for (final format in ['pdf', 'txt', 'html', 'json'])
                button(
                  '${t('Nachweise exportieren', 'Export evidence')} · ${format.toUpperCase()}',
                  () => downloadFile(
                    context,
                    ref,
                    '/employer-controls/$format?year=$year',
                    'equitensa-obligations-$year.$format',
                  ),
                ),
              SectionTitle(t('Alle 37 Artikel', 'All 37 articles')),
              for (final article in records(d['articles']))
                entryCard(context, 'Art. ${article['article']} · ${t.localized(article) ?? ''}', '${article['role']}'),
            ];
          case 'national':
            final country = d['country'], doc = object(d['document']), rule = object(d['rule']);
            content = [
              NoticeBanner('${rule['title']}\n${rule['scope']}'),
              const SizedBox(height: 16),
              if (country != 'DE' || rule['id'] == null)
                NoticeBanner(
                  t(
                    'Nationale Vorlage ist auf dem Backend noch nicht freigegeben.',
                    'The national template is not yet available on the server.',
                  ),
                )
              else ...[
                button(
                  t('Nationale Angaben bearbeiten', 'Edit national details'),
                  () => edit(
                    t('Nationaler Bericht', 'National report'),
                    [
                            const Input(
                              'cycle',
                              'Berichtszyklus',
                              'Report cycle',
                              options: {'three': '3 Jahre', 'five': '5 Jahre'},
                            ),
                            const Input('firstReport', 'Erster Bericht', 'First report', kind: 'bool'),
                            const Input(
                              'equalityMeasures',
                              'Gleichstellungsmaßnahmen',
                              'Equality measures',
                              kind: 'long',
                            ),
                            const Input('equalityEffects', 'Wirkung der Maßnahmen', 'Impact of measures', kind: 'long'),
                            const Input(
                              'equalPayMeasures',
                              'Maßnahmen zur Entgeltgleichheit',
                              'Equal pay measures',
                              kind: 'long',
                            ),
                            for (final group in ['counts', 'previousCounts'])
                              for (final sex in ['men', 'women'])
                                for (final time in ['fullTime', 'partTime'])
                                  Input(
                                    '$group.$sex.$time',
                                    '${group == 'counts' ? 'Aktuell' : 'Vorher'} · $sex · $time',
                                    '${group == 'counts' ? 'Current' : 'Previous'} · $sex · $time',
                                    kind: 'number',
                                  ),
                            const Input(
                              'previousYear',
                              'Vorheriges Berichtsjahr',
                              'Previous reporting year',
                              kind: 'number',
                            ),
                            const Input(
                              'confirmed',
                              'Angaben geprüft und bestätigt',
                              'Details checked and confirmed',
                              kind: 'bool',
                            ),
                          ],
                    {'firstReport': false, ...doc},
                    '/national-report',
                  ),
                ),
                formats(
                  t('Nationalen Bericht herunterladen', 'Download national report'),
                  '/national-report/document',
                  {'year': year},
                ),
              ],
            ];
          case 'payroll':
            final codes = records(d['codes']);
            final totals = object(d['reconciliation']);
            content = [
              entryCard(
                context,
                t('Dateien hinzufügen', 'Add files'),
                t('Personalstamm und monatliche Buchungen', 'Employee records and monthly transactions'),
                onTap: () => context.push('/pay/import'),
              ),
              NoticeBanner(
                '${t('Arbeitsstand', 'Working version')}: ${d['version']} · ${d['ready'] == true ? t('Bereit', 'Ready') : t('Unvollständig', 'Incomplete')}',
              ),
              const SizedBox(height: 18),
              for (final code in codes)
                entryCard(
                  context,
                  '${code['source']} · ${code['code']}',
                  '${code['classification']}',
                  onTap: () async {
                    final result = await editData(
                      context,
                      title: '${code['code']}',
                      fields: const [
                        Input(
                          'classification',
                          'Entgeltbestandteil',
                          'Remuneration',
                          options: {
                            'unknown': 'Offen',
                            'ordinary': 'Grundvergütung',
                            'variable': 'Variabel',
                            'excluded': 'Ausgeschlossen',
                          },
                        ),
                        Input(
                          'reason',
                          'Geprüfte Grundlage / Begründung',
                          'Verified basis or justification',
                          kind: 'long',
                          required: true,
                        ),
                      ],
                      initial: code,
                      save: (v) async {
                        await api.postJson('/payroll/codes', {
                          'year': year,
                          'version': d['version'],
                          'codes': [v],
                        });
                      },
                    );
                    if (result != null) reload();
                  },
                ),
              for (final error in records(d['errors']))
                NoticeBanner('${error['error']} · ${error['period'] ?? ''} · ${error['pay_code'] ?? ''}'),
              if (totals.isNotEmpty) ImportReconciliation(totals: totals),
              button(t('Jahresdaten berechnen', 'Calculate annual data'), () async {
                if (!await confirmAction(
                  context,
                  t('Jahresdaten berechnen', 'Calculate annual data'),
                  t(
                    'Jahresumfang, Monate, Entgeltbestandteile und Stunden geprüft? Dieser Stand ersetzt den Arbeitsdatenstand des Berichts.',
                    'Have you checked the annual scope, months, pay components and hours? This replaces the working dataset.',
                  ),
                )) {
                  return;
                }
                await api.postJson('/payroll/finalize', {
                  'year': year,
                  'version': d['version'],
                  'contextConfirmed': true,
                });
                ref.invalidate(payAnalysisProvider);
                ref.invalidate(payReadinessProvider);
                reload();
              }),
              button(t('Monatlichen Entwurf leeren', 'Clear monthly draft'), () async {
                if (!await confirmAction(
                  context,
                  t('Entwurf leeren', 'Clear draft'),
                  t(
                    'Monatliche Arbeitsdaten entfernen? Bestehende Jahresdatenstände bleiben erhalten.',
                    'Remove monthly working data? Existing annual datasets will be kept.',
                  ),
                )) {
                  return;
                }
                await api.postJson('/payroll/reset', {'year': year, 'version': d['version'], 'confirmReset': true});
                reload();
              }),
            ];
          case 'integrations':
            content = [
              entryCard(
                context,
                t('Dateiimport', 'File import'),
                t('Vorschau, Zuordnung und Bestätigung', 'Preview, mapping and confirmation'),
                onTap: () => context.push('/pay/import'),
              ),
              entryCard(
                context,
                t('Monatliche Abrechnung', 'Monthly billing'),
                '',
                onTap: () => context.push('/pay/payroll'),
              ),
              ...[
              SectionTitle(t('API-Schlüssel', 'API keys')),
              button(t('API-Schlüssel erstellen', 'Create API key'), () async {
                Data? created;
                final result = await editData(
                  context,
                  title: t('Neuer API-Schlüssel', 'New API key'),
                  fields: const [Input('label', 'Bezeichnung', 'Description', required: true)],
                  save: (v) async {
                    created = await api.postJson('/integrations/keys', v);
                  },
                );
                if (result == null || !context.mounted) return;
                await showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (c) => AlertDialog(
                    title: Text(t('Schlüssel einmalig sichern', 'Save this key now')),
                    content: SelectableText('${created?['key']}'),
                    actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(t('Gesichert', 'Saved')))],
                  ),
                );
                reload();
              }),
              for (final key in records(items[1]['keys']))
                entryCard(
                  context,
                  '${key['label']}',
                  'eqt_${key['prefix']}… · ${key['revoked_at'] ?? 'aktiv'}',
                  onTap: key['revoked_at'] != null
                      ? null
                      : () => payAction(context, () async {
                          if (!await confirmAction(
                            context,
                            t('Schlüssel sperren', 'Revoke key'),
                            '${key['label']}',
                          )) {
                            return;
                          }
                          await api.postJson('/integrations/keys/${key['id']}/revoke', {});
                          reload();
                        }),
                ),
              ],
              SectionTitle(t('API-Lieferungen', 'API delivery')),
              for (final batch in records(items[2]['batches']))
                entryCard(
                  context,
                  '${batch['source']} · ${batch['record_count']}',
                  '${batch['reporting_year']} · ${batch['status']}',
                  onTap: batch['status'] == 'pending' ? () => context.push('/pay/import?batch=${batch['id']}') : null,
                  trailing: batch['status'] == 'pending'
                      ? IconButton(
                          tooltip: t('Verwerfen', 'Distinctive'),
                          icon: const Icon(Icons.close),
                          onPressed: () => payAction(context, () async {
                            if (!await confirmAction(
                              context,
                              t('Lieferung verwerfen', 'Discard batch'),
                              '${batch['source']}',
                            )) {
                              return;
                            }
                            await api.postJson('/integrations/batches/${batch['id']}/discard', {});
                            reload();
                          }),
                        )
                      : null,
                ),
              NoticeBanner('HTTPS API: ${object(d['push'])['endpoint'] ?? '/api/ingest/v1/employees'}\nAuthorization: Bearer <API key>'),
              const SizedBox(height: 16),
              for (final line in t.localized(object(d['requiredData'])) as List? ?? []) entryCard(context, line.toString(), ''),
              for (final guide in records(d['guides'])) ExpansionTile(title: Text('${guide['name']}'), subtitle: Text('${guide['mode'] ?? ''}'), children: [Padding(padding: const EdgeInsets.all(16), child: Text(t.localized(object(guide['note']))?.toString() ?? '')), for (final line in t.localized(object(guide['steps'])) as List? ?? []) ListTile(title: Text(line.toString()))]),
              SectionTitle(t('Integrationen', 'Integrations')),
              for (final provider in records(d['providers']))
                entryCard(
                  context,
                  '${provider['name'] ?? provider['id']}',
                  '${provider['status'] ?? ''} · ${provider['description'] ?? ''}',
                ),
              for (final batch in records(items[3]['batches']))
                entryCard(
                  context,
                  t('Importverlauf', 'Import profile'),
                  '${batch['created_at']} · ${batch['format']} · v${batch['mapping_version']}',
                ),
            ];
          case 'retention':
            final policy = object(d['policy']);
            content = [
              NoticeBanner(
                '${t('Aufbewahrung bis', 'Retain until')}: ${d['reviewDue'] ?? '—'} · ${d['held'] == true ? t('Sperre aktiv', 'Hold active') : ''}',
              ),
              const SizedBox(height: 18),
              button(
                t('Aufbewahrungsrichtlinie bearbeiten', 'Edit retention policy'),
                () => edit(
                  t('Aufbewahrungsrichtlinie', 'Retention policy'),
                  const [
                    Input('purpose', 'Zweck', 'Purpose', kind: 'long', required: true),
                    Input('legalBasis', 'Rechtsgrundlage', 'Legal basis', kind: 'long', required: true),
                    Input(
                      'retentionMonths',
                      'Monate ab Jahresende',
                      'Months from year end',
                      kind: 'number',
                      required: true,
                    ),
                    Input('owner', 'Verantwortlich', 'Responsible', required: true),
                    Input('reviewedOn', 'Geprüft am (YYYY-MM-DD)', 'Reviewed on (YYYY-MM-DD)', kind: 'date', required: true),
                    Input(
                      'backupProcedure',
                      'Backups und Empfänger',
                      'Backups and recipients',
                      kind: 'long',
                      required: true,
                    ),
                    Input(
                      'confirmed',
                      'Fachlich geprüft und bestätigt',
                      'Reviewed and confirmed',
                      kind: 'bool',
                    ),
                  ],
                  policy,
                  '/data-retention',
                  envelope: 'policy',
                ),
              ),
              button(t('Aufbewahrungssperre hinzufügen', 'Add retention hold'), () async {
                await editData(
                  context,
                  title: t('Aufbewahrungssperre', 'Retention hold'),
                  initial: {'year': year},
                  fields: const [
                    Input('year', 'Jahr', 'year', kind: 'number'),
                    Input('reason', 'Grund', 'Reason', kind: 'long', required: true),
                  ],
                  save: (v) async {
                    final next = copyData(policy);
                    next['holds'] = [...records(next['holds']), v];
                    await api.postJson('/data-retention', {'policy': next});
                  },
                );
                reload();
              }),
              for (final hold in records(policy['holds']))
                entryCard(
                  context,
                  '${hold['year']}',
                  '${hold['reason']}',
                  onTap: () => payAction(context, () async {
                    if (!await confirmAction(
                      context,
                      t('Sperre entfernen', 'Release hold'),
                      '${hold['year']} · ${hold['reason']}',
                    )) {
                      return;
                    }
                    final next = copyData(policy);
                    next['holds'] = records(next['holds']).where((h) => h['year'] != hold['year']).toList();
                    await api.postJson('/data-retention', {'policy': next});
                    reload();
                  }),
                ),
              for (final count in object(d['counts']).entries) entryCard(context, count.key, '${count.value}'),
              button(t('Löschung dieses Jahres vorbereiten', 'Prepare to delete this year'), () async {
                final country = ref.read(countryProvider).code;
                final confirmation = '$country $year DELETE';
                await editData(
                  context,
                  title: t('Jahr unwiderruflich löschen', 'Permanently delete year'),
                  initial: {'year': year, 'fingerprint': d['fingerprint']},
                  fields: [
                    Input(
                      'confirmation',
                      'Zum Löschen exakt eingeben: $confirmation',
                      'To delete, type exactly: $confirmation',
                      required: true,
                    ),
                    const Input('password', 'Aktuelles Passwort', 'Current password', kind: 'password'),
                    const Input(
                      'legalReviewConfirmed',
                      'Rechtliche Prüfung der Löschung bestätigt',
                      'Legal review of deletion confirmed',
                      kind: 'bool',
                    ),
                    const Input(
                      'exceptionReason',
                      'Begründung bei vorzeitiger Löschung',
                      'Reason for early deletion',
                      kind: 'long',
                    ),
                    const Input(
                      'exceptionReviewed',
                      'Ausnahme fachlich geprüft',
                      'Exception reviewed',
                      kind: 'bool',
                    ),
                  ],
                  action: t('Unwiderruflich löschen', 'Delete permanently'),
                  save: (v) async {
                    await api.postJson('/data-retention/delete-year', v);
                    ref.invalidate(payAnalysisProvider);
                    ref.invalidate(payReadinessProvider);
                  },
                );
                reload();
              }),
              SectionTitle(t('Löschbelege', 'Deletion records')),
              for (final receipt in records(items[1]['receipts']))
                entryCard(
                  context,
                  '${receipt['year']} · ${receipt['id']}',
                  '${receipt['backupStatus'] ?? ''}',
                  onTap: () => edit(
                    t('Backup-Löschung dokumentieren', 'Record backup deletion'),
                    const [
                      Input('evidence', 'Nachweis / Referenz', 'Evidence or reference', kind: 'long', required: true),
                      Input('confirmed', 'Durch Operator bestätigt', 'Confirmed by operator', kind: 'bool'),
                    ],
                    {'receiptId': receipt['id']},
                    '/data-retention/backup-complete',
                  ),
                ),
            ];
          case 'billing':
            final order = object(d['order']);
            content = [
              NoticeBanner('${t('Abrechnung', 'Billing')}: ${d['mode']}'),
              const SizedBox(height: 16),
              entryCard(
                context,
                '${order['plan'] ?? t('Kein Paket', 'No plan')}',
                '${order['status'] ?? ''} · ${order['interval'] ?? ''}',
              ),
              for (final plan in records(d['plans']))
                entryCard(
                  context,
                  '${plan['name'] ?? plan['id']}',
                  '${plan['monthly']} EUR / Monat · ${plan['annual']} EUR / Jahr',
                  onTap: () async {
                    Data? checkout;
                    final selected = await editData(
                      context,
                      title: '${plan['name'] ?? plan['id']}',
                      fields: const [
                        Input(
                          'interval',
                          'Zahlungsweise · Mindestlaufzeit 12 Monate',
                          'Billing · minimum term 12 months',
                          options: {'monthly': 'Monatlich', 'annual': 'Jährlich'},
                        ),
                        Input(
                          'accepted',
                          'Vertrag, 12 Monate Mindestlaufzeit, automatische Verlängerung, Nettopreis zzgl. USt. und Zahlungspflicht akzeptieren',
                          'Accept contract, 12-month minimum term, automatic renewal, net price plus VAT and obligation to pay',
                          kind: 'bool',
                        ),
                      ],
                      initial: {'interval': 'annual'},
                      action: t('Zur Bestellung', 'Review order'),
                      save: (v) async {
                        if (v['accepted'] != true) throw StateError('CONTRACT_ACCEPTANCE_REQUIRED');
                        if (!await confirmAction(
                          context,
                          t('Bestellung bestätigen', 'Confirm order'),
                          '${plan['name'] ?? plan['id']} · ${v['interval']} · ${v['interval'] == 'annual' ? plan['annual'] : plan['monthly']} EUR · ${t('12 Monate Mindestlaufzeit; zzgl. USt.', '12-month minimum term plus VAT')}',
                        )) {
                          return;
                        }
                        checkout = await api.postJson('/billing/checkout', {
                          'plan': plan['id'],
                          'contractVersion': d['contractVersion'],
                          ...v,
                        });
                      },
                    );
                    if (selected == null || checkout == null) return;
                    if (checkout!['url'] != null) {
                      await launchUrl(Uri.parse(checkout!['url']), mode: LaunchMode.externalApplication);
                    } else if (checkout!['mode'] == 'sandbox' &&
                        context.mounted &&
                        await confirmAction(
                          context,
                          'Sandbox',
                          t('Testpaket ohne Zahlung aktivieren?', 'Activate test plan without payment?'),
                        )) {
                      await api.postJson('/billing/sandbox-confirm', {'orderId': object(checkout!['order'])['id']});
                    }
                    reload();
                  },
                ),
              if (order['mode'] == 'stripe')
                button(t('Zahlungsmittel und Rechnungen', 'Payment methods and invoices'), () async {
                  final result = await api.postJson('/billing/portal', {});
                  await launchUrl(Uri.parse(result['url']), mode: LaunchMode.externalApplication);
                }),
              if (['active', 'sandbox_active', 'past_due'].contains(order['status']))
                button(t('Kündigung zum Vertragsende', 'Cancel at end of term'), () async {
                  final preview = await api.getJson('/billing/cancellation');
                  if (!context.mounted ||
                      !await confirmAction(
                        context,
                        t('Kündigung bestätigen', 'Confirm cancellation'),
                        '${preview['cancelAt']}',
                      )) {
                    return;
                  }
                  await api.postJson('/billing/cancellation', {'confirm': true, 'orderId': preview['orderId']});
                  reload();
                }),
            ];
          default:
            content = [
              button(t('Empfänger und Meldeplan prüfen', 'Check recipient and reporting schedule'), () async {
                await editData(context, title: t('Meldeplan', 'Reporting schedule'), initial: {'audience':'internal'}, fields: const [Input('audience','Empfänger','Recipient',options:{'internal':'Management & Vertretung','authority':'Meldestelle','workers':'Beschäftigte','public':'Öffentlich'})], action: t('Prüfen','Testing'), save: (value) async {
                  final plan = await api.getJson('/reporting-plan?year=$year&audience=${value['audience']}');
                  if (!context.mounted) return;
                  await showDialog<void>(context: context, builder: (c) => AlertDialog(title: Text(t('Meldeplan','Reporting schedule')), content: SingleChildScrollView(child: Text('${plan['country']} · ${plan['referenceYear']}\n${t('Bestätigte Beschäftigte', 'Confirmed employees')}: ${plan['headcount'] ?? '—'}\n${t('EU-Mindestfrist', 'EU minimum deadline')}: ${object(plan['euMinimum'])['dueForReferenceYear'] ?? '—'}\n${object(plan['recipient'])['description']}\n${object(plan['national'])['status']}\n${t('Manueller Download; keine automatische Einreichung.', 'Manual download. No automatic submission.')}\n${plan['source']}')), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))]));
                });
              }),
              for (final format in ['pdf','txt','html','json']) button('${t('Umsetzungsnachweis', 'Implementation evidence')} $format', () => downloadFile(context,ref,'/evidence/$format?year=$year','equitensa-evidence-$year.$format')),
              button(t('Bericht herunterladen', 'Download report'), () async {
                await editData(
                  context,
                  title: t('Berichtsexport', 'Report export'),
                  fields: const [
                    Input(
                      'audience',
                      'Empfänger',
                      'Recipient',
                      options: {
                        'internal': 'Management & Vertretung',
                        'authority': 'Meldestelle',
                        'workers': 'Beschäftigte',
                        'public': 'Öffentlich',
                      },
                    ),
                    Input(
                      'type',
                      'Berichtstyp',
                      'Report type',
                      options: {
                        'report': 'Entgeltbericht',
                        'assessment': 'Gemeinsame Entgeltbewertung',
                      },
                    ),
                    Input(
                      'format',
                      'Format',
                      'Format',
                      options: {
                        'pdf': 'PDF',
                        'csv': 'CSV',
                        'xml': 'XML',
                        'txt': 'TXT',
                        'xlsx': 'XLSX',
                        'json': 'JSON',
                        'html': 'HTML',
                      },
                    ),
                    Input(
                      'prepared',
                      'Freigegebenen Stand exportieren (Paket & Vollständigkeit erforderlich)',
                      'Export approved version (requires eligible plan and complete data)',
                      kind: 'bool',
                    ),
                  ],
                  initial: {'audience': 'internal', 'type': 'report', 'format': 'pdf', 'prepared': false},
                  action: t('Herunterladen', 'Download'),
                  save: (v) async {
                    final query = Uri(
                      queryParameters: {
                        'year': '$year',
                        'audience': v['audience'],
                        'type': v['type'],
                        'prepared': '${v['prepared'] == true}',
                      },
                    ).query;
                    await downloadFile(
                      context,
                      ref,
                      '/reports/${v['format']}?$query',
                      'equitensa-report-$year.${v['format']}',
                    );
                  },
                );
              }),
              NoticeBanner(
                t(
                  'Entwürfe und freigegebene Berichte werden vom Backend unterschieden. Die App reicht nichts automatisch bei Behörden ein.',
                  'The server distinguishes drafts from approved reports. The app does not automatically submit reports to authorities.',
                ),
              ),
              const SizedBox(height: 16),
              for (final check in records(object(d['readiness'])['checks']))
                entryCard(
                  context,
                  '${check['id']}',
                  check['done'] == true ? t('Erledigt', 'Done') : t('Offen', 'Open'),
                ),
              entryCard(
                context,
                t('Nationaler Bericht', 'National report'),
                '',
                onTap: () => context.push('/pay/national'),
              ),
            ];
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (module != 'billing') ...[const YearSelector(), const SizedBox(height: 24)],
            ...content,
          ],
        );
      },
    );
  }
}
