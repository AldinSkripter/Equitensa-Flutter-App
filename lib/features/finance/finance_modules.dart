import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../pay/pay_modules.dart' show payAction, spaced;
import '../workspace/workspace_widgets.dart';
import 'document_style.dart';

const productFields = [
  Input('name', 'Artikel / Leistung', 'Product or service', required: true),
  Input('sku', 'Artikelnummer', 'Article number'),
  Input('unit', 'Einheit', 'Unit'),
  Input('unitPrice', 'Nettopreis EUR', 'Net price EUR', required: true),
  Input('rate', 'Umsatzsteuer %', 'VAT %', required: true),
  Input('archived', 'Archiviert', 'Archived', kind: 'bool'),
];
const expenseFields = [
  Input('supplier', 'Lieferant', 'Supplier', required: true),
  Input('reference', 'Belegnummer', 'Number', required: true),
  Input('incurredOn', 'Belegdatum (YYYY-MM-DD)', 'Receipt date (YYYY-MM-DD)', kind: 'date', required: true),
  Input('amount', 'Bruttobetrag EUR', 'Gross amount EUR', required: true),
  Input(
    'category',
    'Kategorie',
    'Category',
    options: {
      'software': 'Software',
      'office': 'Büro',
      'travel': 'Reisen',
      'services': 'Dienstleistungen',
      'other': 'Sonstiges',
    },
  ),
  Input('note', 'Notiz', 'Note', kind: 'long'),
];

class FinanceModuleScreen extends ConsumerWidget {
  const FinanceModuleScreen({super.key, required this.module, this.id});
  final String module;
  final String? id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = trOf(ref), fmt = fmtOf(ref);
    final names = {
      'products': t('Artikel & Leistungen', 'Products & services'),
      'bank': t('Bankabgleich', 'Bank reconciliation'),
      'recurring': t('Serienrechnungen', 'Recurring invoices'),
      'receivables': t('Offene Forderungen', 'Outstanding receivables'),
      'exports': t('Exporte & Aktivitäten', 'Exports and activity'),
      'designs': t('Designbibliothek', 'Design library'),
      'documents': t('Dokumente', 'Documents'),
      'actions': t('Dokument verwalten', 'Manage document'),
      'expense': t('Ausgabe & Belege', 'Expense and receipts'),
    };
    return RemotePage(
      title: names[module] ?? module,
      load: (ref) async {
        final api = ref.read(apiClientProvider);
        final responses = await Future.wait([
          api.getJson('/finance'),
          if (module == 'receivables') api.getJson('/finance/receivables'),
        ]);
        return {...responses.first, if (responses.length > 1) 'receivables': responses[1]};
      },
      builder: (context, ref, data, reload) {
        final state = object(data['state']), docs = records(state['documents']);
        final api = ref.read(apiClientProvider);
        Future<Data> mutate(String path, Data value) async {
          final result = await ref.read(repositoryProvider).financeAction(path, state['revision'] as int, value);
          ref.read(financeProvider.notifier).apply(result.state);
          return result.result;
        }

        Future<void> edit(String title, List<Input> fields, Data initial, String path) async {
          final saved = await editData(
            context,
            title: title,
            fields: fields,
            initial: initial,
            save: (v) async {
              await mutate(path, v);
            },
          );
          if (saved != null) reload();
        }

        Widget button(String label, Future<void> Function() action) =>
            spaced(AsyncAction(label: label, action: action));
        List<Widget> children;
        switch (module) {
          case 'products':
            children = [
              button(
                t('Artikel hinzufügen', 'Add item'),
                () => edit(t('Neuer Artikel', 'New article'), productFields, {
                  'unit': 'h',
                  'rate': ref.read(countryProvider).standardRate,
                }, 'products'),
              ),
              for (final product in records(state['products']))
                entryCard(
                  context,
                  '${product['name']}${product['archived'] == true ? ' · ${t('Archiviert', 'Archived')}' : ''}',
                  '${product['sku']} · ${product['unitPrice']} EUR / ${product['unit']} · ${product['rate']} %',
                  onTap: () => edit('${product['name']}', productFields, product, 'products/${product['id']}'),
                  trailing: product['archived'] == true
                      ? null
                      : IconButton(
                          tooltip: t('In Dokument verwenden', 'Use in document'),
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: () => context.push('/finance/compose?kind=invoice&product=${product['id']}'),
                        ),
                ),
            ];
          case 'bank':
            children = [
              NoticeBanner(
                t(
                  'CSV-Abgleich mit manuell bestätigter Zuordnung. Keine automatische Bankverbindung.',
                  'Match CSV entries manually. No automatic bank connection.',
                ),
              ),
              const SizedBox(height: 16),
              button(t('Bank-CSV importieren', 'Import Bank-CSV'), () async {
                final selected = await pickDocument();
                if (selected == null || !context.mounted) return;
                if (selected.bytes.length > 1000000) throw StateError('Maximal 1 MB');
                final input = {
                  'csv': utf8.decode(selected.bytes),
                  'delimiter': ';',
                  'account': object(state['profile'])['iban'],
                  'mapping': <String, dynamic>{},
                };
                final result = await editData(
                  context,
                  title: t('Bankspalten zuordnen', 'Map bank columns'),
                  initial: input,
                  fields: const [
                    Input('account', 'Bankkonto / Kennung', 'Bank account or ID', required: true),
                    Input('delimiter', 'Trennzeichen', 'Delimiter', options: {';': ';', ',': ',', '\t': 'Tab'}),
                    Input(
                      'mapping.externalId',
                      'Spalte: eindeutige Buchungs-ID',
                      'Column: unique transaction ID',
                      required: true,
                    ),
                    Input(
                      'mapping.bookedOn',
                      'Spalte: Buchungstag YYYY-MM-DD',
                      'Column: posting date YYYY-MM-DD',
                      required: true,
                    ),
                    Input('mapping.amount', 'Spalte: Betrag EUR', 'Column: amount EUR', required: true),
                    Input('mapping.description', 'Spalte: Beschreibung', 'Column: Description', required: true),
                  ],
                  action: t('Prüfen', 'Testing'),
                  save: (v) async {
                    final preview = await api.postJson('/finance/bank/preview', v);
                    if (!context.mounted) return;
                    final rows = records(preview['transactions']);
                    if (!await confirmAction(
                      context,
                      t('Bankimport bestätigen', 'Confirm bank import'),
                      '${rows.length} ${t('Buchungen', 'transactions')}\n${rows.take(5).map((r) => '${r['bookedOn']} · ${fmt.money((r['amountCents'] as num).toInt())} · ${r['description']}').join('\n')}',
                    )) {
                      return;
                    }
                    await mutate('bank/import', v);
                  },
                );
                if (result != null) reload();
              }),
              for (final transaction in records(state['bankTransactions']))
                entryCard(
                  context,
                  '${transaction['description']}',
                  '${transaction['bookedOn']} · ${fmt.money((transaction['amountCents'] as num).toInt())}',
                  onTap: (transaction['amountCents'] as num) > 0
                      ? () => edit(
                          t('Zahlung zuordnen', 'Assign payment'),
                          [
                            Input(
                              'documentId',
                              'Rechnung',
                              'Invoice',
                              options: {
                                for (final d in docs.where((d) => d['kind'] == 'invoice' && d['status'] == 'issued'))
                                  d['id'].toString(): '${d['number']} · ${object(d['customer'])['name']}',
                              },
                            ),
                            const Input('amount', 'Betrag EUR', 'EUR', required: true),
                            const Input(
                              'confirm',
                              'Zuordnung geprüft und bestätigt',
                              'Mapping checked and confirmed',
                              kind: 'bool',
                            ),
                          ],
                          {'amount': ((transaction['amountCents'] as num) / 100).toStringAsFixed(2)},
                          'bank/${transaction['id']}/allocate',
                        )
                      : null,
                ),
            ];
          case 'recurring':
            children = [
              NoticeBanner(
                t(
                  'Serien erzeugen ausschließlich Entwürfe. Ausstellung und Versand werden separat bestätigt.',
                  'Recurring invoices create drafts only. Confirm issue and delivery separately.',
                ),
              ),
              const SizedBox(height: 16),
              button(
                t('Serie anlegen', 'Create series'),
                () => edit(
                  t('Neue Serie', 'New series'),
                  [
                    const Input('name', 'Bezeichnung', 'Description', required: true),
                    Input(
                      'documentId',
                      'Rechnung als Vorlage',
                      'Invoice template',
                      options: {
                        for (final d in docs.where((d) => d['kind'] == 'invoice'))
                          d['id'].toString():
                              '${d['number'] ?? t('Entwurf', 'Draft')} · ${object(d['customer'])['name']}',
                      },
                    ),
                    const Input('startDate', 'Beginn (YYYY-MM-DD)', 'Start (YYYY-MM-DD)', kind: 'date'),
                    const Input(
                      'interval',
                      'Intervall',
                      'Interval',
                      options: {
                        '1': 'Monatlich',
                        '3': 'Quartalsweise',
                        '12': 'Jährlich',
                      },
                    ),
                    const Input(
                      'paymentDays',
                      'Zahlungsfrist in Tagen (0–90)',
                      'Payment terms in days (0–90)',
                      kind: 'number',
                    ),
                    const Input(
                      'autoOnOpen',
                      'Bei Öffnung fällige Entwürfe erzeugen',
                      'Generate due drafts on opening',
                      kind: 'bool',
                    ),
                  ],
                  {'startDate': Fmt.today(), 'interval': '1', 'paymentDays': 14},
                  'recurring',
                ),
              ),
              button(t('Fällige Entwürfe erzeugen', 'Generate due drafts'), () async {
                if (!await confirmAction(
                  context,
                  t('Entwürfe erzeugen', 'Generate drafts'),
                  t('Fällige Serienperioden jetzt verarbeiten?', 'Process due periods now?'),
                )) {
                  return;
                }
                await mutate('recurring/run', {});
                reload();
              }),
              for (final series in records(state['recurring']))
                entryCard(
                  context,
                  '${series['name']}',
                  '${series['nextDate']} · ${series['interval']} ${t('Monate', 'months')} · ${series['paused'] == true ? t('Pausiert', 'Paused') : t('Aktiv', 'Active')}',
                  onTap: () => payAction(context, () async {
                    if (!await confirmAction(
                      context,
                      t('Serienstatus ändern', 'Change series status'),
                      '${series['name']}',
                    )) {
                      return;
                    }
                    await mutate('recurring/${series['id']}/toggle', {});
                    reload();
                  }),
                ),
            ];
          case 'receivables':
            final receivables = object(data['receivables']);
            children = [
              button(
                t('Forderungen als CSV', 'Receivables as CSV'),
                () => downloadFile(context, ref, '/finance/receivables.csv', 'equitensa-receivables.csv'),
              ),
              for (final e in receivables.entries.where((e) => e.value is num))
                entryCard(context, e.key, fmt.money((e.value as num).toInt())),
              for (final d in docs.where(
                (d) =>
                    d['kind'] == 'invoice' &&
                    d['status'] == 'issued' &&
                    (d['grossCents'] as num) >
                        records(d['payments']).fold<num>(0, (v, p) => v + (p['amountCents'] as num)),
              ))
                entryCard(
                  context,
                  '${d['number']}',
                  '${object(d['customer'])['name']} · ${d['dueDate']} · ${fmt.money((d['grossCents'] as num).toInt())}',
                  onTap: () => context.push('/finance/document/${d['id']}'),
                ),
            ];
          case 'style':
            final profile = object(state['profile']);
            final design = object(profile['design']);
            children = [
              button(
                t('Design-Einstellungen bearbeiten', 'Edit design settings'),
                () => edit(t('Dokumentdesign', 'Document design'), documentStyleFields, {
                  ...profile,
                  'country': state['country'],
                  'confirmCountry': true,
                }, 'settings'),
              ),
              button(t('Textblock hinzufügen', 'Add text block'), () async {
                if (records(design['blocks']).length >= 8) throw StateError('Maximal 8 Textblöcke');
                await editData(
                  context,
                  title: t('Neuer Textblock', 'New text block'),
                  fields: const [
                    Input('heading', 'Überschrift', 'Heading'),
                    Input('body', 'Text', 'Text', kind: 'long'),
                    Input(
                      'position',
                      'Position',
                      'Position',
                      options: {
                        'intro': 'Einleitung',
                        'afterItems': 'Nach Positionen',
                        'closing': 'Abschluss',
                      },
                    ),
                  ],
                  initial: {'position': 'closing'},
                  save: (v) async {
                    final next = copyData(profile);
                    next['design'] = {
                      ...design,
                      'blocks': [...records(design['blocks']), v],
                    };
                    await mutate('settings', {...next, 'country': state['country'], 'confirmCountry': true});
                  },
                );
                reload();
              }),
              for (var i = 0; i < records(design['blocks']).length; i++)
                entryCard(
                  context,
                  '${records(design['blocks'])[i]['heading'] ?? ''}',
                  '${records(design['blocks'])[i]['position']}',
                  onTap: () async {
                    final result = await editData(
                      context,
                      title: t('Textblock', 'Text block'),
                      initial: records(design['blocks'])[i],
                      fields: const [
                        Input('heading', 'Überschrift', 'Heading'),
                        Input('body', 'Text', 'Text', kind: 'long'),
                        Input(
                          'position',
                          'Position',
                          'Position',
                          options: {
                            'intro': 'Einleitung',
                            'afterItems': 'Nach Positionen',
                            'closing': 'Abschluss',
                          },
                        ),
                        Input('remove', 'Entfernen', 'Remove', kind: 'bool'),
                      ],
                      save: (v) async {
                        final blocks = records(design['blocks']);
                        if (v['remove'] == true) {
                          blocks.removeAt(i);
                        } else {
                          blocks[i] = v;
                        }
                        await mutate('settings', {
                          ...profile,
                          'country': state['country'],
                          'confirmCountry': true,
                          'design': {...design, 'blocks': blocks},
                        });
                      },
                    );
                    if (result != null) reload();
                  },
                ),
            ];
          case 'designs':
            final profile = object(state['profile']);
            children = [
              entryCard(
                context,
                t('Erweitertes Designstudio', 'Advanced design studio'),
                '',
                onTap: () => context.push('/finance/style'),
              ),
              entryCard(
                context,
                t('Firmen-Design bearbeiten', 'Edit company design'),
                t('Vorlage, Schrift, Farben und Logo', 'Template, font, colours and logo'),
                onTap: () => context.push('/finance/company'),
              ),
              button(
                t('Aktuelles Design in Bibliothek speichern', 'Save current design to library'),
                () => edit(
                  t('Design speichern', 'Save design'),
                  const [Input('name', 'Designname', 'Design name', required: true)],
                  {
                    'appearance': {'accent': profile['accent'], 'design': profile['design']},
                  },
                  'designs',
                ),
              ),
              for (final design in records(state['designs']))
                entryCard(
                  context,
                  '${design['name']}',
                  '${object(object(design['appearance'])['design'])['template']}',
                  onTap: () => payAction(context, () async {
                    if (!await confirmAction(
                      context,
                      t('Als Firmendesign verwenden', 'Use as company design'),
                      '${design['name']}',
                    )) {
                      return;
                    }
                    await mutate('settings', {
                      ...profile,
                      'country': state['country'],
                      'confirmCountry': true,
                      ...object(design['appearance']),
                    });
                    reload();
                  }),
                  trailing: IconButton(
                    tooltip: t('Entfernen', 'Remove'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => payAction(context, () async {
                      if (!await confirmAction(
                        context,
                        t('Design entfernen', 'Remove design'),
                        '${design['name']}',
                      )) {
                        return;
                      }
                      await mutate('designs/${design['id']}/remove', {});
                      reload();
                    }),
                  ),
                ),
            ];
          case 'expense':
            final expense = records(state['expenses']).where((e) => e['id'] == id).firstOrNull;
            if (expense == null) {
              children = [Text(t('Nicht gefunden', 'Not found'))];
              break;
            }
            children = [
              entryCard(
                context,
                '${expense['supplier']}',
                '${expense['reference']} · ${expense['incurredOn']} · ${fmt.money((expense['amountCents'] as num).toInt())}',
              ),
              button(
                t('Ausgabe bearbeiten', 'Edit expense'),
                () => edit(t('Ausgabe bearbeiten', 'Edit expense'), expenseFields, {
                  ...expense,
                  'amount': ((expense['amountCents'] as num) / 100).toStringAsFixed(2),
                }, 'expenses/$id'),
              ),
              button(t('Originalbeleg hinzufügen', 'Attach original receipt'), () async {
                final file = await pickDocument();
                if (file == null) return;
                if (!context.mounted ||
                    !await confirmAction(
                      context,
                      t('Originalbeleg speichern', 'Save original receipt'),
                      file.name,
                    )) {
                  return;
                }
                await mutate('expenses/$id/attachments', {'filename': file.name, 'data': base64Encode(file.bytes)});
                reload();
              }),
              for (final file in records(state['attachments']).where((f) => f['expenseId'] == id))
                entryCard(
                  context,
                  '${file['filename']}',
                  '${file['uploadedAt']}',
                  onTap: () => downloadFile(context, ref, '/finance/attachments/${file['id']}', '${file['filename']}'),
                ),
            ];
          case 'actions':
            final doc = docs.where((d) => d['id'] == id).firstOrNull;
            if (doc == null) {
              children = [Text(t('Nicht gefunden', 'Not found'))];
              break;
            }
            final share = object(doc['share']);
            children = [
              entryCard(context, '${doc['number'] ?? t('Entwurf', 'Draft')}', '${object(doc['customer'])['name']}'),
              if (doc['kind'] == 'offer')
                button(
                  t('Angebotsstatus dokumentieren', 'Record quote status'),
                  () => edit(
                    t('Angebotsstatus', 'Quote status'),
                    const [
                      Input(
                        'status',
                        'Neuer Status',
                        'New status',
                        options: {
                          'prepared': 'Vorbereitet',
                          'sent': 'Extern versandt',
                          'accepted': 'Angenommen',
                          'rejected': 'Abgelehnt',
                        },
                      ),
                      Input(
                        'validUntil',
                        'Gültig bis (YYYY-MM-DD, beim Versand erforderlich)',
                        'Valid until (YYYY-MM-DD, required when sending)',
                        kind: 'date',
                      ),
                      Input('note', 'Notiz / Nachweis', 'Note or evidence', kind: 'long'),
                    ],
                    {'note': ''},
                    'documents/$id/offer-status',
                  ),
                ),
              button(t('Befristeten Freigabelink erstellen', 'Create time-limited sharing link'), () async {
                final result = await editData(
                  context,
                  title: t('Freigabelink', 'Sharing link'),
                  initial: {'enabled': true, 'days': '7'},
                  fields: const [
                    Input(
                      'days',
                      'Gültigkeit',
                      'Validity',
                      options: {'7': '7 Tage', '30': '30 Tage', '90': '90 Tage'},
                    ),
                  ],
                  save: (v) async {
                    v['days'] = int.parse(v['days'].toString());
                    final link = await mutate('documents/$id/share', v);
                    if (context.mounted) {
                      await showDialog<void>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text(t('Freigabelink', 'Sharing link')),
                          content: SelectableText('${link['url']}\n${link['expiresAt']}'),
                          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
                        ),
                      );
                    }
                  },
                );
                if (result != null) reload();
              }),
              if (share['url'] != null) ...[
                SelectableText('${share['url']}\n${share['expiresAt']}'),
                const SizedBox(height: 14),
                button(t('Freigabelink widerrufen', 'Revoke sharing link'), () async {
                  if (!await confirmAction(
                    context,
                    t('Freigabe widerrufen', 'Revoke access'),
                    '${doc['number'] ?? id}',
                  )) {
                    return;
                  }
                  await mutate('documents/$id/share', {'enabled': false});
                  reload();
                }),
              ],
              if (doc['kind'] == 'invoice' && doc['status'] == 'issued') ...[
                button(
                  t('Originalpaket ZIP herunterladen', 'Download originals as ZIP'),
                  () => downloadFile(context, ref, '/finance/documents/$id/bundle.zip', '${doc['number']}.zip'),
                ),
                for (final file in records(doc['originals']))
                  button(
                    '${file['filename']}',
                    () => downloadFile(
                      context,
                      ref,
                      '/finance/documents/$id/originals/${Uri.encodeComponent(file['id'].toString())}',
                      '${file['filename']}',
                    ),
                  ),
                button(t('E-Mail-Entwurf mit Originalen', 'Draft email with originals'), () async {
                  await editData(
                    context,
                    title: t('E-Mail-Entwurf', 'Email draft'),
                    fields: const [
                      Input('recipient', 'Empfänger-E-Mail', 'Recipient email', required: true),
                      Input('subject', 'Betreff', 'Subject'),
                      Input('message', 'Nachricht', 'Message', kind: 'long'),
                    ],
                    initial: {'recipient': object(doc['customer'])['email']},
                    action: t('EML herunterladen', 'Download EML'),
                    save: (v) => downloadFile(
                      context,
                      ref,
                      '/finance/documents/$id/email-draft',
                      '${doc['number']}.eml',
                      body: {
                        for (final e in v.entries)
                          if (e.value != null && e.value != '') e.key: e.value,
                      },
                    ),
                  );
                }),
                button(
                  t('Zahlungserinnerung als Entwurf', 'Draft payment reminder'),
                  () => downloadFile(
                    context,
                    ref,
                    '/finance/documents/$id/reminder.eml',
                    '${doc['number']}-reminder.eml',
                  ),
                ),
                button(
                  t('Externen Versand dokumentieren', 'Record external delivery'),
                  () => edit(
                    t('Versandnachweis', 'Proof of delivery'),
                    const [
                      Input(
                        'channel',
                        'Kanal',
                        'Channel',
                        options: {'email': 'E-Mail', 'portal': 'Portal', 'other': 'Sonstiges'},
                      ),
                      Input('recipient', 'Empfänger-E-Mail', 'Recipient email', required: true),
                      Input('sentAt', 'Versandzeit ISO (YYYY-MM-DDTHH:MM:SSZ)', 'Sent at (YYYY-MM-DDTHH:MM:SSZ)', required: true),
                      Input('reference', 'Nachweis / Referenz', 'Evidence or reference', required: true),
                      Input('confirm', 'Externen Versand bestätigen', 'Confirm external delivery', kind: 'bool'),
                    ],
                    {
                      'channel': 'email',
                      'recipient': object(doc['customer'])['email'],
                      'sentAt': DateTime.now().toUtc().toIso8601String(),
                    },
                    'documents/$id/delivery',
                  ),
                ),
                for (final delivery in records(doc['deliveries']))
                  entryCard(
                    context,
                    '${delivery['channel']} · ${delivery['recipient']}',
                    '${delivery['sentAt']} · ${delivery['reference']}',
                  ),
              ],
            ];
          case 'documents':
            children = [
              entryCard(
                context,
                t('Alle Rechnungen & Angebote', 'All invoices and quotes'),
                '',
                onTap: () => context.push('/finance/sales'),
              ),
              entryCard(
                context,
                t('Belege & Ausgaben', 'Receipts and expenses'),
                '',
                onTap: () => context.push('/finance/expenses'),
              ),
              for (final file in records(state['attachments']))
                entryCard(
                  context,
                  '${file['filename']}',
                  '${file['uploadedAt']}',
                  onTap: () => downloadFile(context, ref, '/finance/attachments/${file['id']}', '${file['filename']}'),
                ),
              for (final doc in docs.where((d) => records(d['originals']).isNotEmpty))
                entryCard(
                  context,
                  '${doc['number']}',
                  '${records(doc['originals']).length} ${t('Originale', 'originals')}',
                  onTap: () => context.push('/finance/manage-document/${doc['id']}'),
                ),
            ];
          default:
            children = [
              button(t('CSV herunterladen', 'Download CSV'), () async {
                await editData(
                  context,
                  title: t('CSV-Export', 'CSV export'),
                  initial: {'kind': 'documents', 'year': ''},
                  fields: const [
                    Input(
                      'kind',
                      'Daten',
                      'Data',
                      options: {
                        'documents': 'Dokumente',
                        'payments': 'Zahlungen',
                        'expenses': 'Ausgaben',
                        'contacts': 'Kontakte',
                        'products': 'Artikel',
                      },
                    ),
                    Input('year', 'Jahr (leer = alle)', 'Year (blank for all)'),
                  ],
                  action: t('Herunterladen', 'Download'),
                  save: (v) => downloadFile(
                    context,
                    ref,
                    '/finance/export.csv?${Uri(queryParameters: {'kind': v['kind'], if ('${v['year'] ?? ''}'.isNotEmpty) 'year': v['year']}).query}',
                    'finance-${v['kind']}.csv',
                  ),
                );
              }),
              button(
                t('Alle Daten als JSON', 'All data as JSON'),
                () => downloadFile(context, ref, '/finance/export', 'equitensa-finance.json'),
              ),
              button(
                t('Daten und Originale als ZIP', 'Data and originals as ZIP'),
                () => downloadFile(context, ref, '/finance/archive.zip', 'equitensa-finance-backup.zip'),
              ),
              SectionTitle(t('Aktivitäten', 'Activity')),
              for (final event in records(state['events']).reversed.take(50))
                entryCard(context, '${event['action']}', '${event['at']}'),
            ];
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
      },
    );
  }
}
