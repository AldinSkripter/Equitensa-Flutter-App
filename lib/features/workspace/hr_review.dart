import '../../core/i18n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../data/pay_upload.dart';
import '../pay/pay_modules.dart' show payAction;
import 'workspace_widgets.dart';

const fields = {
  'internal_id': 'Personalnummer',
  'gender': 'Geschlecht (M/F/O)',
  'job_title': 'Position',
  'worker_category': 'Vergleichsgruppe',
  'base_annual': 'Grundgehalt / Jahr',
  'bonuses_annual': 'Zulagen / Jahr',
  'paid_hours_annual': 'Bezahlte Jahresstunden',
  'hours_per_week': 'Wochenstunden',
};
List<Data> mergeAnnual(List<Data> staff, List<Data> annual) {
  final index = {for (final row in annual) row['internal_id']: row};
  if (index.length != annual.length ||
      index.length != staff.length ||
      staff.map((r) => r['internal_id']).toSet().length != staff.length ||
      staff.any((r) => !index.containsKey(r['internal_id']) || (r['internal_id'] ?? '').toString().trim().isEmpty)) {
    throw const FormatException('Personalnummern stimmen nicht eindeutig überein.');
  }
  return [
    for (final row in staff)
      {
        ...row,
        for (final e in index[row['internal_id']]!.entries)
          if (fields.containsKey(e.key) && e.value != null && e.value.toString().trim().isNotEmpty) e.key: e.value,
      },
  ];
}

class HrReview extends ConsumerStatefulWidget {
  const HrReview({super.key, required this.name, required this.path, required this.rows, required this.year});
  final String name, path;
  final List<Data> rows;
  final int year;
  @override
  ConsumerState<HrReview> createState() => _Review();
}

class _Review extends ConsumerState<HrReview> {
  late List<Data> rows = [...widget.rows];
  bool busy = false;
  bool missing(Data row) => fields.keys.any((key) => (row[key] ?? '').toString().trim().isEmpty);
  Future<void> run(bool stage) async {
    if (busy) return;
    final api = ref.read(apiClientProvider);
    setState(() => busy = true);
    await payAction(context, () async {
      if (stage) {
        if (!await confirmAction(
              context,
              Tr.of(context)('Zur Importprüfung übernehmen?', 'Send to import review?'),
              Tr.of(context)('${rows.length} Datensätze · ${widget.year}. Die endgültige Freigabe erfolgt im Import.', '${rows.length} records · ${widget.year}. Confirm the final data during import.'),
            ) ||
            !mounted) {
          return;
        }
        final data = await api.postJson('${widget.path}/stage', {
          'year': widget.year,
          'records': [
            for (final row in rows) {for (final k in fields.keys) k: row[k].toString().trim()},
          ],
        });
        if (mounted) Navigator.pop(context, data['batch']['id'] as String);
        return;
      }
      final file = await FilePicker.pickFile();
      if (file == null || !mounted) return;
      final size = await file.length();
      if (size == null || !mounted) return;
      final upload = PayUpload(api);
      try {
        final id = await upload.transfer(file.name, size, file.readAsByteStream(), (_) {});
        await upload.process('annual', {'headerRow': 1});
        if (!mounted) return;
        final data = await api.postJson('${widget.path}/annual', {
          'year': widget.year,
          'file': {'name': file.name, 'uploadId': id},
        });
        final next = mergeAnnual(rows, records(data['records']));
        if (mounted &&
            await confirmAction(
              context,
              Tr.of(context)('Jahreswerte übernehmen?', 'Apply annual values?'),
              Tr.of(context)('Alle Personalnummern stimmen überein. Ausgefüllte Dateifelder ersetzen die Angaben in dieser Vorschau.', 'All employee IDs match. Non-empty file fields will replace values in this preview.'),
            ) &&
            mounted) {
          rows = next;
        }
      } finally {
        await upload.discard();
      }
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final count = rows.where(missing).length;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.name} · ${widget.year}')),
      body: SafeArea(
        child: ListView.builder(
          itemCount: rows.length + 1,
          padding: const EdgeInsets.all(16),
          itemBuilder: (context, i) {
            if (i == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NoticeBanner(
                    Tr.of(context)('Vorschau · ${rows.length} Datensätze · $count unvollständig. Zeile antippen oder Jahresdatei ergänzen.', 'Preview · ${rows.length} records · $count incomplete. Tap a row or add an annual file.'),
                  ),
                  OutlinedButton(
                    onPressed: busy || rows.isEmpty ? null : () => run(false),
                    child: Text(Tr.of(context)('Jahresdatei ergänzen', 'Add annual file')),
                  ),
                  EqButton(
                    label: Tr.of(context)('Weiter zur Importprüfung', 'Continue to import review'),
                    busy: busy,
                    onPressed: busy || rows.isEmpty || count != 0 ? null : () => run(true),
                  ),
                ],
              );
            }
            final row = rows[i - 1];
            return ListTile(
              title: Text("${row['internal_id'] ?? '—'} · ${row['job_title'] ?? '—'}"),
              subtitle: Text("${row['worker_category'] ?? '—'} · ${row['base_annual'] ?? '—'} €"),
              trailing: Icon(missing(row) ? Icons.warning_amber : Icons.edit_outlined),
              onTap: busy
                  ? null
                  : () => editData(
                      context,
                      title: Tr.of(context)('Datensatz $i', 'Record $i'),
                      fields: [for (final e in fields.entries) Input(e.key, e.value, const Tr('en').label(e.value), required: true)],
                      initial: {for (final k in fields.keys) k: (row[k] ?? '').toString()},
                      save: (v) async {
                        if (mounted) setState(() => rows[i - 1] = {...row, ...v});
                      },
                    ),
            );
          },
        ),
      ),
    );
  }
}
