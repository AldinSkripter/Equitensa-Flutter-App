import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../workspace/workspace_widgets.dart';
import 'pay_readiness.dart';

const factors = ['skills', 'effort', 'responsibility', 'conditions'];
const factorNames = ['Fähigkeiten', 'Belastung', 'Verantwortung', 'Arbeitsbedingungen'];
const factorEn = ['Skills', 'Effort', 'Responsibility', 'Working conditions'];
const profileInputs = [
  Input('headcount', 'Beschäftigte insgesamt', 'Total employees', kind: 'number', required: true),
  Input(
    'payrollComplete',
    'Alle Entgeltbestandteile und bezahlten Stunden geprüft',
    'All pay components and paid hours checked',
    kind: 'bool',
  ),
];
const payrollSourceInputs = [
  Input('payrollReference', 'Referenz der Lohnabrechnung', 'Payroll summary reference'),
  Input('payrollEmployees', 'Personenzahl laut Abrechnung', 'People covered by payroll'),
  Input('payrollBase', 'Grundvergütung laut Abrechnung (EUR)', 'Base pay per payroll summary (EUR)'),
  Input('payrollVariable', 'Zusätzliche Vergütung laut Abrechnung (EUR)', 'Additional pay per payroll summary (EUR)'),
  Input('payrollHours', 'Bezahlte Stunden laut Abrechnung', 'Paid hours per payroll summary'),
];

class PayWorkflowScreen extends ConsumerWidget {
  const PayWorkflowScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = trOf(ref);
    return RemotePage(
      title: t('Bericht vorbereiten', 'Prepare report'),
      load: (ref) async {
        final api = ref.read(apiClientProvider), year = ref.read(payYearProvider);
        final responses = await Future.wait([
          api.getJson('/workflow?year=$year'),
          api.getJson('/employer-context?year=$year'),
        ]);
        return {...responses[0], 'context': responses[1], 'year': year};
      },
      builder: (context, ref, data, reload) {
        final year = data['year'];
        final employer = object(data['context']);
        final workflow = copyData(object(data['workflow']));
        final current = workflow['snapshotId'] == employer['snapshotId'];
        // Retain the snapshot loaded with this editor. A concurrent web import must fail on the server.
        if (!current) {
          workflow.clear();
        }
        workflow['snapshotId'] = employer['snapshotId'];
        workflow['profile'] ??= {
          'legalName': ref.read(sessionProvider).value?.company.name,
          'headcount': null,
          'payrollComplete': false,
        };
        Future<void> save(Data next) async {
          await ref.read(apiClientProvider).postJson('/workflow', {'year': year, 'workflow': next});
          ref.invalidate(payReadinessProvider);
          ref.invalidate(payAnalysisProvider);
        }

        Future<void> editSection(String key, String title, List<Input> fields, {Data? initial}) async {
          final edited = await editData(
            context,
            title: title,
            fields: fields,
            initial: initial ?? object(workflow[key]),
            save: (value) async {
              final next = copyData(workflow);
              next[key] = value;
              await save(next);
            },
          );
          if (edited != null) reload();
        }

        Future<void> editCategory(String key, String category, List<Input> fields, {Data? initial}) async {
          final edited = await editData(
            context,
            title: category,
            fields: fields,
            initial: initial ?? object(object(workflow[key])[category]),
            save: (value) async {
              final next = copyData(workflow);
              final section = object(next[key]);
              section[category] = value;
              next[key] = section;
              await save(next);
            },
          );
          if (edited != null) reload();
        }

        final readiness = object(data['readiness']);
        final categories = records(employer['categories']);
        final anchors = {
          for (final id in [...reportSteps, 'assessment']) id: GlobalKey(),
        };
        void goToStep(String id) {
          if (id == 'export') {
            context.push('/pay/exports');
          } else if (id == 'data') {
            context.push('/pay/import');
          } else {
            final target = anchors[id]?.currentContext;
            if (target != null) {
              Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 400), alignment: 0.02);
            } else {
              context.push('/pay/import');
            }
          }
        }

        Widget section(String id, {String? description}) => ReportSectionStatus(
          key: anchors[id],
          title: reportStepTitle(id, t),
          done: records(readiness['checks']).any((c) => c['id'] == id && c['done'] == true),
          missing: records(readiness['missing']).where((m) => m['step'] == id).toList(),
          description: description,
          t: t,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const YearSelector(),
            const SizedBox(height: 20),
            ReportProgress(readiness: readiness, t: t, onStep: goToStep),
            section(
              'data',
              description: t(
                'Jahresdaten importieren oder aus monatlichen Abrechnungen abschließen.',
                'Import annual data or finalise monthly payroll.',
              ),
            ),
            entryCard(
              context,
              t('1 · Daten importieren', '1 · Import data'),
              t('Jahresdaten oder monatliche Abrechnung', 'Annual data or monthly payroll'),
              onTap: () => context.push('/pay/import'),
            ),
            if (employer['snapshotId'] == null)
              NoticeBanner(t('Zuerst Gehaltsdaten importieren.', 'Import payroll data first.'))
            else ...[
              if (!current)
                NoticeBanner(
                  t(
                    'Neuer Datenstand: Angaben und Freigaben erneut prüfen.',
                    'New dataset: review details and approvals again.',
                  ),
                ),
              section('profile'),
              entryCard(
                context,
                t('2 · Unternehmensprofil', '2 · Company profile'),
                object(workflow['profile'])['legalName']?.toString() ?? '',
                onTap: () => editSection('profile', t('Unternehmensprofil', 'Company profile'), profileInputs),
              ),
              entryCard(
                context,
                t('Lohnabrechnung abgleichen', 'Reconcile payroll'),
                t(
                  'Summen aus der Lohnabrechnung für denselben Personenkreis eingeben. Keine Tausendertrennzeichen.',
                  'Enter payroll summary totals for the same people. Omit thousands separators.',
                ),
                onTap: () =>
                    editSection('profile', t('Lohnabrechnung abgleichen', 'Reconcile payroll'), payrollSourceInputs),
              ),
              section(
                'categories',
                description: t(
                  'Kriterien vereinbaren, Tätigkeiten vergleichen und die Bewertung mit Belegen dokumentieren.',
                  'Agree criteria, compare jobs and document the evaluation with evidence.',
                ),
              ),
              entryCard(
                context,
                t('3 · Vereinbarung der Kriterien', '3 · Agree criteria'),
                switch (object(workflow['criteriaAgreement'])['status']) {
                  'agreed' => t('Mit Vertretung vereinbart', 'Agreed with representatives'),
                  'no_representatives' => t(
                    'Keine Arbeitnehmervertretung dokumentiert',
                    'No employee representation recorded',
                  ),
                  _ => t('Vereinbarung noch offen', 'Agreement pending'),
                },
                onTap: () => editSection('criteriaAgreement', t('Vereinbarung', 'Agreement'), [
                  Input(
                    'status',
                    'Stand',
                    'Status',
                    options: {
                      'pending': t('Offen', 'Open'),
                      'agreed': t('Mit Vertretung vereinbart', 'Agreed with representatives'),
                      'no_representatives': t('Keine Arbeitnehmervertretung', 'No employee representation'),
                    },
                  ),
                  const Input('note', 'Begründung / Referenz', 'Reason or reference', kind: 'long'),
                ]),
              ),
              SectionTitle(t('Gleiche und gleichwertige Arbeit', 'Equal work and work of equal value')),
              for (final category in categories)
                entryCard(
                  context,
                  category['category'].toString(),
                  t('Vier Kriterien dokumentieren', 'Document four criteria'),
                  trailing: const Icon(LucideIcons.pencil, size: 17),
                  onTap: () => editCategory('classification', category['category'].toString(), [
                    for (var i = 0; i < 4; i++)
                      Input(factors[i], factorNames[i], factorEn[i], kind: 'long', required: true),
                  ]),
                ),
              entryCard(
                context,
                t('Arbeitsbewertung · Methodik', 'Job evaluation · method'),
                switch (object(workflow['jobEvaluation'])['mode']) {
                  'documented' => t('Dokumentiertes Verfahren', 'Documented procedure'),
                  'scored' => t('Punktebewertung', 'Point scoring'),
                  _ => t('Bewertungsmethode festlegen', 'Set evaluation method'),
                },
                onTap: () => editSection('jobEvaluation', t('Arbeitsbewertung', 'Job evaluation'), [
                  Input(
                    'mode',
                    'Verfahren',
                    'Procedure',
                    options: {
                      'documented': t('Dokumentiert', 'Documented'),
                      'scored': t('Punktebewertung', 'Point scoring'),
                    },
                  ),
                  const Input('methodology', 'Methodik', 'Methodology', kind: 'long'),
                  const Input('reference', 'Beleg / Referenz', 'Evidence or reference'),
                  const Input('assessedBy', 'Bewertet durch', 'Rated by'),
                  const Input('assessedOn', 'Bewertet am (YYYY-MM-DD)', 'Evaluated on (YYYY-MM-DD)', kind: 'date'),
                  const Input(
                    'genderNeutralConfirmed',
                    'Geschlechtsneutrale Anwendung geprüft',
                    'Gender-neutral application verified',
                    kind: 'bool',
                  ),
                  for (var i = 0; i < 4; i++)
                    Input(
                      'weights.${factors[i]}',
                      '${factorNames[i]} · Gewicht % (zusammen 100)',
                      '${factorEn[i]} · weight % (total 100)',
                      kind: 'number',
                    ),
                ]),
              ),
              for (final category in categories)
                entryCard(
                  context,
                  '${t('Bewertung', 'Evaluation')}: ${category['category']}',
                  (category['titles'] as List? ?? []).join(' · '),
                  onTap: () async {
                    final evaluation = object(workflow['jobEvaluation']);
                    final entries = object(evaluation['categories']);
                    final name = category['category'].toString();
                    final entry = object(entries[name]);
                    final titles = (category['titles'] as List? ?? []).cast<String>();
                    final oldRoles = records(entry['roles']);
                    entry['roles'] = [
                      for (final title in titles)
                        oldRoles.where((r) => r['title'] == title).firstOrNull ?? {'title': title, 'scores': {}},
                    ];
                    final result = await editData(
                      context,
                      title: name,
                      initial: entry,
                      fields: [
                        const Input(
                          'rationale',
                          'Zuordnung und Begründung',
                          'Mapping and justification',
                          kind: 'long',
                        ),
                        const Input('evidence', 'Belege', 'Receipts', kind: 'long'),
                        if (evaluation['mode'] == 'scored')
                          for (var j = 0; j < titles.length; j++) ...[
                            for (var i = 0; i < 4; i++)
                              Input(
                                'roles.$j.scores.${factors[i]}',
                                '${titles[j]} · ${factorNames[i]} (1–5)',
                                '${titles[j]} · ${factorEn[i]} (1–5)',
                                kind: 'number',
                              ),
                            Input(
                              'roles.$j.evidence',
                              '${titles[j]} · Belege',
                              '${titles[j]} · evidence',
                              kind: 'long',
                            ),
                          ],
                      ],
                      save: (value) async {
                        final next = copyData(workflow);
                        entries[name] = value;
                        evaluation['categories'] = entries;
                        next['jobEvaluation'] = evaluation;
                        await save(next);
                      },
                    );
                    if (result != null) reload();
                  },
                ),
              entryCard(
                context,
                t('4 · Analyse', '4 · Analysis'),
                t('Kennzahlen und Gruppen vergleichen', 'Compare metrics and groups'),
                onTap: () => context.push('/pay'),
              ),
              section(
                'reviews',
                description: t(
                  'Die erforderlichen Erklärungen und Maßnahmen ergeben sich aus der Serveranalyse.',
                  'The server analysis determines which explanations and actions are required.',
                ),
              ),
              for (final category in categories)
                entryCard(
                  context,
                  category['category'].toString(),
                  object(object(workflow['reviews'])[category['category']])['explanation']?.toString() ??
                      t('Prüfung offen', 'Review pending'),
                  onTap: () => editCategory('reviews', category['category'].toString(), const [
                    Input('explanation', 'Objektive Begründung', 'Objective justification', kind: 'long'),
                    Input(
                      'justified',
                      'Unterschied objektiv gerechtfertigt',
                      'Difference objectively justified',
                      kind: 'bool',
                    ),
                    Input('action', 'Maßnahme', 'Action', kind: 'long'),
                    Input('owner', 'Verantwortlich', 'Responsible'),
                    Input('due', 'Frist (YYYY-MM-DD)', 'Deadline (YYYY-MM-DD)', kind: 'date'),
                    Input('proof.completedOn', 'Abhilfe abgeschlossen am', 'Remedy completed on', kind: 'date'),
                    Input('proof.evidence', 'Abhilfe · Beleg', 'Evidence of remedy', kind: 'long'),
                    Input('proof.verifiedBy', 'Geprüft durch', 'Tested by'),
                    Input('proof.verifiedOn', 'Geprüft am', 'Tested on', kind: 'date'),
                    Input('proof.verification', 'Ergebnis der Prüfung', 'Review result', kind: 'long'),
                    Input('proof.baselineSnapshotId', 'Vorheriger Datenstand', 'Previous dataset'),
                    Input('proof.targetSnapshotId', 'Geprüfter Datenstand', 'Reviewed dataset'),
                    Input(
                      'remedied',
                      'Abhilfe nachweislich abgeschlossen',
                      'Remedy completion verified',
                      kind: 'bool',
                    ),
                  ]),
                ),
              ReportSectionStatus(
                key: anchors['assessment'],
                title: reportStepTitle('assessment', t),
                done: object(readiness['assessment'])['ready'] == true,
                missing: records(object(readiness['assessment'])['missing']),
                t: t,
                description: t(
                  'Separate Vollständigkeitsprüfung für die gemeinsame Bewertung nach Art. 10. Der Berichtsstatus allein bestätigt diese Unterlagen nicht.',
                  'Separate completeness check for the joint assessment under Article 10. Report status alone does not confirm this documentation.',
                ),
              ),
              for (final assessment in records(readiness['assessments']))
                NoticeBanner(
                  '${assessment['category']} · ${assessment['jointAssessmentRequired'] == true ? t('Gemeinsame Bewertung erforderlich', 'Joint assessment required') : t('Prüffrist laut Server', 'Server review deadline')}: ${assessment['deadline'] ?? t('Berichtsdatum ergänzen', 'Add reporting date')}',
                ),
              entryCard(
                context,
                t('Frühere Maßnahmen und gemeinsame Prüfung', 'Previous actions and joint review'),
                '',
                onTap: () => editSection('assessment', t('Gemeinsame Bewertung', 'Joint assessment'), const [
                  Input('previousMeasures', 'Wirkung früherer Maßnahmen', 'Impact of previous actions', kind: 'long'),
                  Input(
                    'jointReviewConfirmed',
                    'Gemeinsam mit der Vertretung geprüft',
                    'Reviewed with employee representatives',
                    kind: 'bool',
                  ),
                ]),
              ),
              for (final category in categories)
                entryCard(
                  context,
                  '${t('Rückkehr aus Urlaub', 'Return from leave')}: ${category['category']}',
                  '',
                  onTap: () async {
                    final assessment = object(workflow['assessment']);
                    final outcomes = object(assessment['leaveOutcomes']);
                    final name = category['category'].toString();
                    final result = await editData(
                      context,
                      title: name,
                      initial: object(outcomes[name]),
                      fields: const [
                        Input(
                          'applicable',
                          'Rückkehrende mit relevanten Verbesserungen vorhanden',
                          'Employees returning from leave with relevant improvements',
                          kind: 'bool',
                        ),
                        Input('note', 'Begründung / Hinweis', 'Reason or note', kind: 'long'),
                        Input('men.eligible', 'Männer · berechtigt', 'Eligible men', kind: 'number'),
                        Input('men.benefited', 'Männer · profitiert', 'Men who benefited', kind: 'number'),
                        Input('women.eligible', 'Frauen · berechtigt', 'Eligible women', kind: 'number'),
                        Input('women.benefited', 'Frauen · profitiert', 'Women who benefited', kind: 'number'),
                      ],
                      save: (value) async {
                        final next = copyData(workflow);
                        outcomes[name] = value;
                        assessment['leaveOutcomes'] = outcomes;
                        next['assessment'] = assessment;
                        await save(next);
                      },
                    );
                    if (result != null) reload();
                  },
                ),
              section(
                'approval',
                description: t(
                  'Änderungen an den Angaben können eine erneute Freigabe erfordern. Der Server prüft dies nach dem Speichern.',
                  'Changes may require renewed approval. The server checks this after saving.',
                ),
              ),
              entryCard(
                context,
                t('5 · Freigabe', '5 · Approval'),
                t('Verantwortliche und Konsultation bestätigen', 'Confirm responsibility and consultation'),
                onTap: () => editSection('approval', t('Freigabe', 'Approval'), const [
                  Input('manager', 'Geschäftsleitung', 'Management'),
                  Input(
                    'representatives',
                    'Arbeitnehmervertretung / Begründung',
                    'Employee representation or justification',
                    kind: 'long',
                  ),
                  Input(
                    'confirmed',
                    'Richtigkeit durch Geschäftsleitung bestätigt',
                    'Accuracy confirmed by management',
                    kind: 'bool',
                  ),
                  Input(
                    'consulted',
                    'Vertretung konsultiert und Zugang zur Methodik gewährt',
                    'Representatives consulted and given access to the methodology',
                    kind: 'bool',
                  ),
                ]),
              ),
              entryCard(
                context,
                t('Datum der Berichterstattung', 'Reporting date'),
                workflow['reportingDate']?.toString() ?? '',
                onTap: () async {
                  final result = await editData(
                    context,
                    title: t('Berichterstattung', 'Reporting'),
                    initial: {'reportingDate': workflow['reportingDate']},
                    fields: const [Input('reportingDate', 'Datum (YYYY-MM-DD)', 'Date (YYYY-MM-DD)', kind: 'date')],
                    save: (v) async {
                      final next = copyData(workflow);
                      next['reportingDate'] = v['reportingDate'];
                      await save(next);
                    },
                  );
                  if (result != null) reload();
                },
              ),
              const SizedBox(height: 20),
              NoticeBanner(
                readiness['ready'] == true
                    ? t(
                        'Die fünf Berichtsprüfungen sind abgeschlossen. Exportberechtigung, Empfänger und gemeinsame Bewertung werden separat geprüft. Ein Download ist keine automatische Einreichung.',
                        'All five report checks are complete. Export access, recipients and joint assessment are checked separately. Downloading does not submit a report.',
                      )
                    : t(
                        'Noch nicht vollständig: Entwürfe können geprüft werden. Ein vorbereiteter Bericht bleibt an dieselben Freigaben und Paketbedingungen wie im Web gebunden.',
                        'Incomplete: you can review drafts. Prepared reports require the same approvals and plan as on the web.',
                      ),
              ),
              entryCard(
                context,
                t('6 · Berichte exportieren', '6 · Export reports'),
                t('Empfänger, Format und Freigabestand wählen', 'Choose recipient, format and approval status'),
                onTap: () => context.push('/pay/exports'),
              ),
            ],
          ],
        );
      },
    );
  }
}
