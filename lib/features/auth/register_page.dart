import 'contracts.dart';
import 'google_button.dart';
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
      _errors['company'] = t('Bitte Unternehmensnamen eingeben.', 'Enter your company name.');
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim())) {
      _errors['email'] = t('Bitte eine gültige E-Mail eingeben.', 'Enter a valid email address.');
    }
    if (_password.text.length < 12) {
      _errors['password'] = t('Mindestens 12 Zeichen.', 'At least 12 characters.');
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
      final acceptance = await reviewContracts(context, ref.read(apiClientProvider));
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
            const SizedBox(height: 6),
            Text(
              t('Paket wählen', 'Choose a plan'),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: context.eq.ink,
                fontWeight: FontWeight.w700,
                letterSpacing: -.9,
              ),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, icon: Icon(LucideIcons.chartNoAxesColumn, size: 17), label: Text('Pay')),
                ButtonSegment(value: true, icon: Icon(LucideIcons.wallet, size: 17), label: Text('Finance')),
              ],
              style: SegmentedButton.styleFrom(
                backgroundColor: context.eq.surface,
                selectedBackgroundColor: context.eq.violetSoft,
                selectedForegroundColor: context.eq.accent,
                foregroundColor: context.eq.muted,
                side: BorderSide(color: context.eq.line),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              selected: {_finance},
              onSelectionChanged: (v) => setState(() => _finance = v.single),
            ),
            const SizedBox(height: 12),
            Text(
              _finance
                  ? t('12 Monate Mindestlaufzeit', '12-month minimum term')
                  : t('Jährliche Zahlung im Voraus', 'Billed annually in advance'),
              style: TextStyle(color: context.eq.muted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            for (final p in plans)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _RegistrationPlanCard(
                  name: t.label(p.$2),
                  detail: t.label(p.$3),
                  amount: p.$4,
                  interval: _finance ? t('pro Monat', 'per month') : t('pro Jahr', 'per year'),
                  badge: p.$1 == 'growth' ? t('Am beliebtesten', 'Most popular') : null,
                  onSelected: () => setState(() => _plan = p.$1),
                ),
              ),
            const SizedBox(height: 6),
            Text(
              t(
                'Die Registrierung ist kostenlos. Sie bestätigen den Kauf separat.',
                'Registration is free. You confirm your purchase separately.',
              ),
              style: TextStyle(color: context.eq.muted, fontSize: 13, height: 1.45),
            ),
            TextButton(
              onPressed: () => context.go('/login'),
              child: Text(t('Bereits registriert? Anmelden', 'Already registered? Sign in')),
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
            label: Text(t('Zurück', 'Back')),
          ),
          const SizedBox(height: 18),
          if (_plan != null)
            TextButton.icon(
              onPressed: _busy ? null : () => setState(() => _plan = null),
              icon: const Icon(Icons.edit_outlined),
              label: Text(
                [
                  _finance ? 'Finance' : 'Pay',
                  t.label(plans.firstWhere((p) => p.$1 == _plan).$2),
                  plans.firstWhere((p) => p.$1 == _plan).$4,
                ].join(' · '),
              ),
            ),
          Kicker(t('IHR EQUITENSA-KONTO', 'YOUR EQUITENSA ACCOUNT'), color: context.eq.accent),
          const SizedBox(height: 12),
          Text(
            t('Konto erstellen', 'Create account'),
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
              'Create one company account for the app and the web.',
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
                      label: t('Unternehmensname', 'Company name'),
                      controller: _company,
                      icon: LucideIcons.building2,
                      maxLength: 255,
                      autofillHints: const [AutofillHints.organizationName],
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      error: _errors['company'],
                    ),
                    const SizedBox(height: 18),
                    if (native) GoogleButton(plan: _plan, company: _company, disabled: _busy),
                    AuthField(
                      label: t('Geschäftliche E-Mail', 'Work email'),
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
                      label: t('Passwort', 'Password'),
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
                      t('Land Ihres Unternehmens (Berichtsland)', 'Company country'),
                      style: TextStyle(color: context.eq.ink, fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(LucideIcons.building2),
                      title: Text(t('Deutschland', 'Germany')),
                      trailing: Text('DE · EUR'),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      t(
                        'Für Unternehmen mit Sitz in Deutschland.',
                        'For companies based in Germany.',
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
                      label: t('Konto erstellen & weiter', 'Create account and continue'),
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
                t('Schon ein Konto? Anmelden', 'Already have an account? Sign in'),
                style: TextStyle(color: context.eq.accent, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RegistrationPlanCard extends StatelessWidget {
  const _RegistrationPlanCard({
    required this.name,
    required this.detail,
    required this.amount,
    required this.interval,
    required this.badge,
    required this.onSelected,
  });

  final String name;
  final String detail;
  final String amount;
  final String interval;
  final String? badge;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.eq;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: badge == null ? colors.line : colors.accent.withValues(alpha: .50)),
    );

    return Material(
      color: badge == null ? colors.surface : Color.alphaBlend(colors.accent.withValues(alpha: .07), colors.surface),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onSelected,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final identity = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (badge case final label?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text(
                        label,
                        style: TextStyle(color: colors.accent, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                  Text(
                    name,
                    style: TextStyle(color: colors.ink, fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(detail, style: TextStyle(color: colors.muted, fontSize: 12, height: 1.35)),
                ],
              );
              final price = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          amount,
                          textAlign: TextAlign.end,
                          style: TextStyle(color: colors.ink, fontSize: 18, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          interval,
                          textAlign: TextAlign.end,
                          style: TextStyle(color: colors.muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(LucideIcons.chevronRight, color: colors.accent, size: 16),
                ],
              );
              if (constraints.maxWidth < 220 || MediaQuery.textScalerOf(context).scale(18) > 25) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    identity,
                    const SizedBox(height: 10),
                    Align(alignment: Alignment.centerRight, child: price),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(flex: 3, child: identity),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 2,
                    child: Align(alignment: Alignment.centerRight, child: price),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
