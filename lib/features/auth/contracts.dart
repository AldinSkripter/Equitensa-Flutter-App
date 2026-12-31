import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../data/api_client.dart';

Future<Map<String, String>?> reviewContracts(BuildContext context, ApiClient api, {bool purchase = false}) async {
  final terms = await api.account.getJson('/contracts/DE');
  if (!context.mounted) return null;
  final docs = terms['docs'];
  if (terms['version'] is! String ||
      docs is! Map ||
      ['/agb', '/datenschutz', '/avv'].any((k) => docs[k] is! String || (docs[k] as String).trim().isEmpty)) {
    throw const ApiException(409, 'LEGAL_ACCEPTANCE_REQUIRED');
  }
  return showDialog<Map<String, String>>(
    context: context,
    builder: (_) => _Contracts(docs: docs, version: terms['version'], purchase: purchase),
  );
}

class _Contracts extends StatefulWidget {
  const _Contracts({required this.purchase, required this.docs, required this.version});
  final bool purchase;
  final Map docs;
  final String version;
  @override
  State<_Contracts> createState() => _ContractState();
}

class _ContractState extends State<_Contracts> {
  final values = <String, String>{};
  bool accepted = false;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(Tr.of(context)('Vertragsunterlagen · DE', 'Contract documents · DE')),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final field in {
          'signer': Tr.of(context)('Vor- und Nachname', 'Full name'),
          'street': Tr.of(context)('Straße und Hausnummer', 'Street and house number'),
          'postal': Tr.of(context)('PLZ', 'Postcode'),
          'city': Tr.of(context)('Ort', 'City'),
        }.entries)
          TextField(
            maxLength: 200,
            decoration: InputDecoration(labelText: field.value, counterText: ''),
            onChanged: (v) => setState(() => values[field.key] = v.trim()),
          ),
        for (final entry in {
          '/agb': Tr.of(context)('AGB', 'Terms (AGB)'),
          '/datenschutz': Tr.of(context)('Datenschutz', 'Privacy policy'),
          '/avv': Tr.of(context)('AVV', 'Data processing agreement (AVV)'),
        }.entries)
          ExpansionTile(title: Text(entry.value), children: [SelectableText(widget.docs[entry.key] as String)]),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: accepted,
          onChanged: (v) => setState(() => accepted = v == true),
          title: Text(
            Tr.of(context)(
              'Ich akzeptiere AGB und AVV und habe die Datenschutzhinweise zur Kenntnis genommen.',
              'I accept the terms and data processing agreement and acknowledge the privacy notice.',
            ),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(Tr.of(context)('Abbrechen', 'Cancel'))),
      FilledButton(
        onPressed: accepted && values.length == 4 && values.values.every((v) => v.isNotEmpty)
            ? () => Navigator.pop(context, {...values, 'legalVersion': widget.version})
            : null,
        child: Text(
          widget.purchase
              ? Tr.of(context)('Zur Bestellübersicht', 'Review order')
              : Tr.of(context)('Verbindlich registrieren', 'Confirm registration'),
        ),
      ),
    ],
  );
}
