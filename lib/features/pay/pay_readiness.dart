import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../workspace/workspace_widgets.dart';

const reportSteps = ['data', 'profile', 'categories', 'reviews', 'approval'];

String reportStepTitle(String id, Tr t) => switch (id) {
  'data' => t('Gehaltsdaten', 'Pay data'),
  'profile' => t('Unternehmensprofil', 'Company profile'),
  'categories' => t('Kriterien & Arbeitsbewertung', 'Criteria and job evaluation'),
  'reviews' => t('Unterschiede & Maßnahmen', 'Gaps and actions'),
  'approval' => t('Freigabe & Konsultation', 'Approval and consultation'),
  _ => t('Gemeinsame Entgeltbewertung', 'Joint pay assessment'),
};

/// These are presentation labels for server requirements, never local legal checks.
String reportRequirement(Data item, Tr t) {
  final labels = <String, String>{
    'payroll': t('Jahresdaten importieren', 'Import annual data'),
    'currentSnapshot': t('Aktuellen Datenstand prüfen und speichern', 'Check and save current data status'),
    'snapshot': t('Aktuellen Datenstand prüfen und speichern', 'Check and save current data status'),
    'legalName': t('Rechtlichen Unternehmensnamen ergänzen', 'Add legal business names'),
    'headcount': t(
      'Beschäftigtenzahl prüfen: mindestens so viele wie im Datenbestand',
      'Headcount must cover everyone in the dataset',
    ),
    'payrollReference': t('Referenz der Lohnabrechnung', 'Payroll summary reference'),
    'payrollEmployees': t('Personenzahl laut Abrechnung', 'People covered'),
    'payrollBase': t('Grundvergütung laut Abrechnung', 'Base pay'),
    'payrollVariable': t('Zusätzliche Vergütung laut Abrechnung', 'Additional pay'),
    'payrollHours': t('Bezahlte Stunden laut Abrechnung', 'Paid hours'),
    'payrollComplete': t(
      'Alle Entgeltbestandteile und bezahlten Stunden bestätigen',
      'Confirm all pay components and paid hours',
    ),
    'criteriaAgreement': t(
      'Kriterienvereinbarung oder fehlende Vertretung dokumentieren',
      'Document the criteria agreement or absence of representation',
    ),
    'evaluation': t(
      'Bewertungsmethode und Nachweise vervollständigen',
      'Completion of assessment method and evidence',
    ),
    'classification': t('Alle vier Vergleichskriterien beschreiben', 'Describe all four comparison criteria'),
    'explanation': t(
      'Entgeltunterschied mit Belegen erklären, auch unter 5 %',
      'Explain the difference in remuneration with evidence, even below 5 %',
    ),
    'reasons': t('Gründe für Entgeltunterschiede dokumentieren', 'Document reasons for pay gaps'),
    'measures': t('Maßnahme, verantwortliche Person und Termin ergänzen', 'Add an action, owner and deadline'),
    'manager': t('Verantwortliche Person der Unternehmensleitung angeben', 'Specify responsible person of management'),
    'representatives': t(
      'Vertretung und Konsultation oder begründeten Ersatzprozess beschreiben',
      'Describe representation and consultation or justified replacement process',
    ),
    'confirmation': t('Richtigkeit durch die Unternehmensleitung bestätigen', 'Confirm correctness by management'),
    'consultation': t(
      'Konsultation und Zugang zur Methodik bestätigen',
      'Confirm consultation and access to methodology',
    ),
    'previousMeasures': t('Wirkung früherer Maßnahmen dokumentieren', 'Document the impact of previous actions'),
    'jointReview': t(
      'Gemeinsame Prüfung mit der Vertretung bestätigen',
      'Confirm joint review with employee representatives',
    ),
    'leaveOutcomes': t(
      'Rückkehr aus Urlaub prüfen und Ergebnisse erfassen',
      'Review returns from leave and record findings',
    ),
  };
  final details = <String, String>{
    'methodology': t('Methode', 'Method'),
    'reference': t('Belegreferenz', 'Document reference'),
    'assessedBy': t('Bewertende Person', 'Evaluator'),
    'assessedOn': t('Bewertungsdatum', 'Date of assessment'),
    'genderNeutralConfirmed': t('Geschlechtsneutrale Anwendung', 'Gender-neutral application'),
    'weights': t('Gewichte: zusammen 100 %', 'Weights must total 100%'),
  };
  final field = item['field']?.toString() ?? '';
  final detail = switch (item['detail']) {
    'sourceTotalRequired' => t('Gültige Angabe fehlt', 'A valid value is required'),
    'sourceTotalMismatch' => t('Weicht vom Import ab', 'Differs from imported data'),
    _ => item['category']?.toString(),
  };
  return '${labels[field] ?? t('Angabe prüfen', 'Check details')}${detail == null ? '' : ' · ${field == 'evaluation' ? details[detail] ?? detail : detail}'}';
}

class ReportProgress extends StatelessWidget {
  const ReportProgress({super.key, required this.readiness, required this.t, required this.onStep});
  final Data readiness;
  final Tr t;
  final ValueChanged<String> onStep;

  @override
  Widget build(BuildContext context) {
    final checks = records(readiness['checks']);
    final done = checks.where((c) => c['done'] == true).length;
    final ready = readiness['ready'] == true;
    final percent = ((readiness['percent'] as num?) ?? 0).clamp(0, 100).toInt();
    final next = reportSteps.where((id) => !checks.any((c) => c['id'] == id && c['done'] == true)).firstOrNull;
    return EqCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: context.eq.violetSoft, borderRadius: BorderRadius.circular(16)),
                child: Icon(ready ? Icons.task_alt : Icons.fact_check_outlined, color: context.eq.accent, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('IHR BERICHTSSTATUS', 'YOUR REPORT STATUS'),
                      style: TextStyle(
                        color: context.eq.muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      ready
                          ? t('Für den Bericht vorbereitet', 'Ready for reporting')
                          : t('Schritt für Schritt zur Freigabe', 'Steps to approval'),
                      style: TextStyle(color: context.eq.ink, fontSize: 20, fontWeight: FontWeight.w700, height: 1.25),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  t(
                    '$done von ${checks.length} Prüfungen abgeschlossen',
                    '$done of ${checks.length} checks complete',
                  ),
                  style: TextStyle(color: context.eq.muted, fontSize: 12),
                ),
              ),
              Text(
                '$percent %',
                style: TextStyle(color: context.eq.accent, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: percent / 100,
              minHeight: 7,
              backgroundColor: context.eq.lineSoft,
              color: context.eq.accent,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            t(
              'Status des gespeicherten Datenstands · gleiche Prüfungen wie im Web.',
              'Saved data status · same checks as on the web.',
            ),
            style: TextStyle(color: context.eq.muted, fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 12),
          for (final id in reportSteps) ...[
            Builder(
              builder: (context) {
                final complete = checks.any((c) => c['id'] == id && c['done'] == true);
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    complete ? Icons.check_circle_outline : Icons.radio_button_unchecked,
                    color: complete ? context.eq.accent : context.eq.faint,
                  ),
                  title: Text(
                    reportStepTitle(id, t),
                    style: TextStyle(fontSize: 13, color: context.eq.ink, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    complete ? t('Abgeschlossen', 'Completed') : t('Noch offen', 'Still open'),
                    style: TextStyle(color: context.eq.muted, fontSize: 11),
                  ),
                  trailing: Icon(Icons.chevron_right, color: context.eq.faint, size: 18),
                  onTap: () => onStep(id),
                );
              },
            ),
          ],
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => onStep(ready ? 'export' : next ?? 'profile'),
            icon: Icon(ready ? Icons.download_outlined : Icons.arrow_forward, size: 18),
            label: Text(
              ready ? t('Zu den Exporten', 'Go to exports') : t('Nächsten Schritt bearbeiten', 'Continue to next step'),
            ),
          ),
        ],
      ),
    );
  }
}

class ReportSectionStatus extends StatelessWidget {
  const ReportSectionStatus({
    super.key,
    required this.title,
    required this.done,
    required this.missing,
    required this.t,
    this.description,
  });
  final String title;
  final bool done;
  final List<Data> missing;
  final Tr t;
  final String? description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              title,
              style: TextStyle(color: context.eq.ink, fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Pill(
              done ? t('Abgeschlossen', 'Completed') : t('Noch offen', 'Still open'),
              color: context.eq.accent,
              icon: done ? Icons.check_circle_outline : Icons.schedule,
            ),
          ],
        ),
        if (description != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(description!, style: TextStyle(color: context.eq.muted, fontSize: 12, height: 1.5)),
          ),
        if (missing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: EqCard(
              color: context.eq.bg,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t('Noch zu ergänzen', 'Still required'),
                    style: TextStyle(color: context.eq.ink, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  for (final item in missing)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.arrow_right, color: context.eq.accent, size: 18),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  reportRequirement(item, t),
                                  style: TextStyle(color: context.eq.ink, fontSize: 12, height: 1.5),
                                ),
                                if (item['article'] != null)
                                  Text(
                                    'Art. ${item['article']}',
                                    style: TextStyle(color: context.eq.muted, fontSize: 10, height: 1.7),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
