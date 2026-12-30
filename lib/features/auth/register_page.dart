import '../../core/theme.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../data/api_client.dart';
import '../../domain/models.dart';
import 'auth_widgets.dart';

/// The same fields, ordering and registration contract as the web AccountForm.
class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});
  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _company = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final _errors = <String, String>{};
  bool _busy = false;
  bool _finance = false;
  String? _plan;
  static const _pay = [
    ('starter', 'Starter', 'Bis 99 Mitarbeitende', '790 €'),
    ('prepare', 'Prepare', '100–149 Mitarbeitende', '3.490 €'),
    ('growth', 'Growth', '150–249 Mitarbeitende', '6.490 €'),
    ('scale', 'Scale', '250–999 Mitarbeitende', '9.890 €'),
    ('enterprise', 'Enterprise', 'Ab 1.000 Mitarbeitende', '15.890 €'),
  ];
  static const _billing = [
    ('finance_start', 'Rechnungen', '1 Nutzer · Angebote & Rechnungen', '7,99 €'),
    ('finance_business', 'Business', '2 Nutzer · Bank & Ausgaben', '19,99 €'),
    ('finance_pro', 'Pro', '3 Nutzer · Wiederkehrende Entwürfe', '29,99 €'),
  ];
  String? _error;

  @override
  void dispose() {
    _company.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final t = trOf(ref);
    _errors.clear();
    if (_company.text.trim().isEmpty) {
      _errors['company'] = t('Bitte Unternehmensnamen eingeben.', 'Vnesite ime podjetja.');
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim())) {
      _errors['email'] = t('Bitte eine gültige E-Mail eingeben.', 'Vnesite veljaven e-poštni naslov.');
    }
    if (_password.text.length < 12) {
      _errors['password'] = t('Mindestens 12 Zeichen.', 'Vsaj 12 znakov.');
    }
    setState(() => _error = null);
    if (_errors.isNotEmpty) {
      // Bring the first invalid field into view when the keyboard covers the form.
      final formContext = _formKey.currentContext;
      if (formContext != null) {
        await Scrollable.ensureVisible(formContext, duration: const Duration(milliseconds: 250));
      }
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    try {
      final terms = await ref.read(apiClientProvider).account.getJson('/contracts/DE');
      if (!mounted) return;
      final docs = terms['docs'];
      if (terms['version'] is! String ||
          docs is! Map ||
          ['/agb', '/datenschutz', '/avv'].any((k) => docs[k] is! String || (docs[k] as String).trim().isEmpty)) {
        setState(() => _error = 'Die Vertragsunterlagen sind derzeit nicht verfügbar.');
        return;
      }
      final acceptance = await showDialog<Map<String, String>>(
        context: context,
        builder: (_) => _Contracts(docs: docs, version: terms['version']),
      );
      if (!mounted || acceptance == null) return;
      ref.read(apiClientProvider).selectedPlan = _plan;
      await ref
          .read(sessionProvider.notifier)
          .register(
            companyName: _company.text.trim(),
            email: _email.text.trim(),
            password: _password.text,
            country: Country.de,
            acceptance: acceptance,
          );
      if (mounted) {
        TextInput.finishAutofillContext();
        HapticFeedback.mediumImpact();
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = errorMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = trOf(ref);
    final native = ref.read(apiClientProvider).mobile != null;
    final plans = _finance ? _billing : _pay;
    if (native && _plan == null) {
      return SingleChildScrollView(
        key: const ValueKey('plans'),
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: BackButton(onPressed: () => context.go('/welcome')),
            ),
            Kicker('EQUITENSA  /  DE', color: context.eq.accent),
            const SizedBox(height: 10),
            Text(
              t('Paket wählen', 'Izberite paket'),
              style: TextStyle(color: context.eq.ink, fontSize: 32, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Pay')),
                ButtonSegment(value: true, label: Text('Finance')),
              ],
              selected: {_finance},
              onSelectionChanged: (v) => setState(() => _finance = v.first),
            ),
            const SizedBox(height: 16),
            Text(
              _finance
                  ? t('Pro Monat · 12 Monate Mindestlaufzeit', 'Na mesec · najmanj 12 mesecev')
                  : t('Jährliche Zahlung im Voraus', 'Letno plačilo vnaprej'),
            ),
            const SizedBox(height: 10),
            for (final p in plans)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: context.eq.accent.withValues(alpha: .06),
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => setState(() => _plan = p.$1),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(p.$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                              ),
                              Text(
                                p.$4,
                                style: TextStyle(color: context.eq.accent, fontWeight: FontWeight.w700, fontSize: 17),
                              ),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(p.$3, style: TextStyle(color: context.eq.muted)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Text(
              t(
                'Die Auswahl ist unverbindlich. Mit der Registrierung entsteht noch kein kostenpflichtiges Abo.',
                'Izbira je informativna. Z registracijo še ne sklenete plačljive naročnine.',
              ),
            ),
            TextButton(
              onPressed: () => context.go('/login'),
              child: Text(t('Bereits registriert? Anmelden', 'Že imate račun? Prijava')),
            ),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: _busy ? null : () => native ? setState(() => _plan = null) : context.go('/welcome'),
            style: TextButton.styleFrom(foregroundColor: context.eq.muted, padding: EdgeInsets.zero),
            icon: const Icon(LucideIcons.arrowLeft, size: 16),
            label: Text(t('Zurück', 'Nazaj')),
          ),
          const SizedBox(height: 18),
          if (_plan != null)
            TextButton.icon(
              onPressed: _busy ? null : () => setState(() => _plan = null),
              icon: const Icon(Icons.edit_outlined),
              label: Text(
                [
                  _finance ? 'Finance' : 'Pay',
                  plans.firstWhere((p) => p.$1 == _plan).$2,
                  plans.firstWhere((p) => p.$1 == _plan).$4,
                ].join(' · '),
              ),
            ),
          Kicker(t('IHR EQUITENSA-KONTO', 'VAŠ RAČUN EQUITENSA'), color: context.eq.accent),
          const SizedBox(height: 12),
          Text(
            t('Konto erstellen', 'Ustvari račun'),
            style: TextStyle(
              color: context.eq.ink,
              fontSize: 34,
              letterSpacing: -1.2,
              height: 1.12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            t(
              'Zuerst Ihr Unternehmenskonto. Ein Zugang für die App und das Web.',
              'Najprej račun vašega podjetja. En dostop za aplikacijo in splet.',
            ),
            style: TextStyle(color: context.eq.muted, fontSize: 14, height: 1.6),
          ),
          const SizedBox(height: 24),
          GlassCard(
            child: AutofillGroup(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AuthField(
                      label: t('Unternehmensname', 'Ime podjetja'),
                      controller: _company,
                      icon: LucideIcons.building2,
                      maxLength: 255,
                      autofillHints: const [AutofillHints.organizationName],
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      error: _errors['company'],
                    ),
                    const SizedBox(height: 18),
                    AuthField(
                      label: t('Geschäftliche E-Mail', 'Poslovna e-pošta'),
                      controller: _email,
                      icon: LucideIcons.mail,
                      maxLength: 255,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      error: _errors['email'],
                    ),
                    const SizedBox(height: 18),
                    AuthField(
                      label: t('Passwort', 'Geslo'),
                      controller: _password,
                      icon: LucideIcons.keyRound,
                      obscure: true,
                      maxLength: 128,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.newPassword],
                      error: _errors['password'],
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _submit(),
                    ),
                    StrengthMeter(password: _password.text, t: t),
                    const SizedBox(height: 26),
                    Text(
                      t('Land Ihres Unternehmens (Berichtsland)', 'Država vašega podjetja (država poročanja)'),
                      style: TextStyle(color: context.eq.ink, fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 12),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(LucideIcons.building2),
                      title: Text('Deutschland'),
                      trailing: Text('DE · EUR'),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      t(
                        'Für Unternehmen mit Sitz in Deutschland.',
                        'Za podjetja s sedežem v Nemčiji.',
                      ),
                      style: TextStyle(color: context.eq.muted, fontSize: 11, height: 1.6),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            _error!,
                            style: TextStyle(color: context.eq.error, fontSize: 13, height: 1.5),
                          ),
                        ),
                      ),
                    const SizedBox(height: 26),
                    EqButton(
                      label: t('Konto erstellen & weiter', 'Ustvarite račun in nadaljujte'),
                      trailingIcon: LucideIcons.arrowRight,
                      busy: _busy,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: TextButton(
              onPressed: () => context.go('/login'),
              child: Text(
                t('Schon ein Konto? Anmelden', 'Že imate račun? Prijava'),
                style: TextStyle(color: context.eq.accent, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Contracts extends StatefulWidget {
  const _Contracts({required this.docs, required this.version});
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
    title: const Text('Vertragsunterlagen · DE'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final field in const {
          'signer': 'Vor- und Nachname',
          'street': 'Straße und Hausnummer',
          'postal': 'PLZ',
          'city': 'Ort',
        }.entries)
          TextField(
            maxLength: 200,
            decoration: InputDecoration(labelText: field.value, counterText: ''),
            onChanged: (v) => setState(() => values[field.key] = v.trim()),
          ),
        for (final entry in const {'/agb': 'AGB', '/datenschutz': 'Datenschutz', '/avv': 'AVV'}.entries)
          ExpansionTile(title: Text(entry.value), children: [SelectableText(widget.docs[entry.key] as String)]),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: accepted,
          onChanged: (v) => setState(() => accepted = v == true),
          title: const Text('Ich akzeptiere AGB und AVV und habe die Datenschutzhinweise zur Kenntnis genommen.'),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
      FilledButton(
        onPressed: accepted && values.length == 4 && values.values.every((v) => v.isNotEmpty)
            ? () => Navigator.pop(context, {...values, 'legalVersion': widget.version})
            : null,
        child: const Text('Verbindlich registrieren'),
      ),
    ],
  );
}
