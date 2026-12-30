import '../../core/i18n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/providers.dart';
import '../../core/ui.dart';
import 'workspace_widgets.dart';

typedef Scenario = ({double? annual, double? hourly, int cents, bool? alert});

// Same unrounded comparison as shared/pay-scenario.js. No payroll rows are changed.
Scenario simulate(List<Data> rows, Map<String, int> raises) {
  final totals = {'M': 0.0, 'F': 0.0}, hours = {'M': 0.0, 'F': 0.0}, counts = {'M': 0, 'F': 0};
  var cents = 0;
  for (final row in rows) {
    final gender = row['gender'];
    final raise = raises[row['id']] ?? 0;
    if (raise < 0 || raise > 10000000000) throw ArgumentError('INVALID_RAISE');
    cents += raise;
    if (gender == 'O') continue;
    final value = (row['total'] as num) + raise / 100;
    final h = row['hours'] as num;
    if (h <= 0 || !value.isFinite || !h.isFinite || !counts.containsKey(gender)) throw ArgumentError('INVALID_ROW');
    totals[gender] = totals[gender]! + value;
    hours[gender] = hours[gender]! + value / h;
    counts[gender] = counts[gender]! + 1;
  }
  double? gap(Map<String, double> sums) => counts['F'] == 0 || counts['M'] == 0 || sums['M'] == 0
      ? null
      : 100 * (1 - sums['F']! / counts['F']! / (sums['M']! / counts['M']!));
  final annual = gap(totals), hourly = gap(hours);
  return (
    annual: annual,
    hourly: hourly,
    cents: cents,
    alert: annual == null || hourly == null ? null : annual.abs() + 1e-9 >= 5 || hourly.abs() + 1e-9 >= 5,
  );
}

class ScenarioPage extends ConsumerWidget {
  const ScenarioPage({super.key, required this.year});
  final int year;
  @override
  Widget build(BuildContext context, WidgetRef ref) => RemotePage(
    title: 'Simulation · $year',
    load: (ref) => ref.read(apiClientProvider).getJson('/pay-office/simulation?year=$year'),
    builder: (_, _, d, _) => _Editor(key: ObjectKey(d), rows: records(d['rows'])),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({super.key, required this.rows});
  final List<Data> rows;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  String? category;
  final raises = <String, int>{};
  final euro = NumberFormat.currency(locale: 'de_DE', symbol: '€');
  String pct(double? value) {
    if (value == null) return '—';
    if (value.abs() < 5 - 1e-9 && value.abs() >= 4.99995) return value < 0 ? '−5 % < Δ < 0' : '0 < Δ < 5 %';
    return '${value.toStringAsFixed(4).replaceAll('.', ',')} %';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.rows.isEmpty) return NoticeBanner(Tr.of(context)('Keine Jahresdaten vorhanden.', 'No annual data available.'));
    final groups = widget.rows.map((r) => r['category'] as String).toSet();
    final selected = category ?? groups.first;
    final rows = widget.rows.where((r) => r['category'] == selected).toList();
    final before = simulate(rows, {}), after = simulate(rows, raises);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NoticeBanner(Tr.of(context)('Nur Vorschau. Die Gehaltsdaten bleiben unverändert. Beim Verlassen oder Aktualisieren werden Änderungen verworfen.', 'Preview only. Pay data stays unchanged. Leaving or refreshing discards your changes.'),
        ),
        DropdownButton<String>(
          isExpanded: true,
          value: selected,
          items: [
            for (final name in groups)
              DropdownMenuItem(
                value: name,
                child: Text(name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() => category = v),
        ),
        entryCard(context, Tr.of(context)('Jahresentgelt', 'Annual pay'), '${pct(before.annual)} → ${pct(after.annual)}'),
        entryCard(context, Tr.of(context)('Stundenentgelt', 'Hourly pay'), '${pct(before.hourly)} → ${pct(after.hourly)}'),
        entryCard(
          context,
          Tr.of(context)('Mehrkosten pro Jahr · alle Kategorien', 'Additional annual cost · all categories'),
          euro.format(raises.values.fold<int>(0, (a, b) => a + b) / 100),
        ),
        NoticeBanner(
          after.alert == null
              ? Tr.of(context)('Keine Vergleichsgruppe', 'No comparison group')
              : after.alert!
              ? Tr.of(context)('Mindestens 5 % · Prüfung erforderlich', 'At least 5% · review required')
              : Tr.of(context)('Unter 5 %', 'Below 5%'),
        ),
        TextButton(onPressed: () => setState(raises.clear), child: Text(Tr.of(context)('Alle Anpassungen zurücksetzen', 'Reset all adjustments'))),
        for (final r in rows)
          entryCard(
            context,
            "${r['title']} · ${r['gender']}",
            "${r['id']}\n${euro.format(r['total'])} + ${euro.format((raises[r['id']] ?? 0) / 100)}",
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => editData(
              context,
              title: Tr.of(context)('Erhöhung pro Jahr', 'Annual increase'),
              fields: const [Input('amount', 'Betrag in €', 'Amount in €', required: true)],
              initial: {'amount': ((raises[r['id']] ?? 0) / 100).toStringAsFixed(2)},
              save: (v) async {
                final text = v['amount'].toString().trim().replaceAll(',', '.');
                if (!RegExp(r'^\d{1,9}(\.\d{1,2})?$').hasMatch(text) || double.parse(text) > 100000000) {
                  throw const FormatException('Ungültiger Betrag');
                }
                setState(() => raises[r['id']] = (double.parse(text) * 100).round());
              },
            ),
          ),
      ],
    );
  }
}
