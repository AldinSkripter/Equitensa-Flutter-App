import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api_client.dart';
import '../../domain/models.dart';

/// Same merge order as the web composer: defaults < company design < document appearance.
DocDesign designFor(FinanceState s, FinDoc? d) => DocDesign.merge([
  s.profile.design,
  d?.appearance == null ? null : (d!.appearance!['design'] as Map?)?.cast<String, dynamic>(),
]);

String accentFor(FinanceState s, FinDoc? d) {
  final a = d?.appearance?['accent'];
  return a is String && a.isNotEmpty ? a : s.profile.accent;
}

({String label, Color color}) statusOf(Tr t, FinDoc d) {
  final today = Fmt.today();
  if (d.isDraft) return (label: t('Entwurf', 'Draft'), color: Eq.muted);
  if (d.isOffer) return (label: t('Angebot', 'Quote'), color: Eq.violet);
  if (d.isOverdue(today)) return (label: t('Überfällig', 'Overdue'), color: Eq.danger);
  if (d.isUnpaid) return (label: t('Offen', 'Open'), color: Eq.warning);
  return (label: t('Bezahlt', 'Paid'), color: Eq.success);
}

/// Top bar for pushed screens: web look on the light page background.
class SubPage extends StatelessWidget {
  const SubPage({
    super.key,
    required this.title,
    required this.child,
    this.actions,
    this.bottom,
    this.kicker,
  });
  final String title;
  final String? kicker;
  final Widget child;
  final List<Widget>? actions;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.eq.page,
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Row(
              children: [
                _RoundBtn(
                  icon: LucideIcons.arrowLeft,
                  onTap: () => context.canPop() ? context.pop() : context.go('/finance'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (kicker != null) Kicker(kicker!),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: context.eq.ink2,
                        ),
                      ),
                    ],
                  ),
                ),
                ...?actions,
              ],
            ),
          ),
          Expanded(child: child),
          if (bottom != null)
            Container(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                12 + MediaQuery.paddingOf(context).bottom,
              ),
              decoration: BoxDecoration(
                color: context.eq.surface,
                border: Border(top: BorderSide(color: context.eq.line)),
              ),
              child: bottom,
            ),
        ],
      ),
    ),
  );
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: context.eq.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: context.eq.line),
      ),
      child: Icon(icon, size: 18, color: context.eq.ink2),
    ),
  );
}

/// Conflict handling required by the contract: reload, explain, never overwrite silently.
Future<void> showConflict(BuildContext context, WidgetRef ref) async {
  final t = trOf(ref);
  await ref.read(financeProvider.notifier).reload();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(LucideIcons.refreshCw, color: Eq.warning, size: 30),
      title: Text(
        t('Daten wurden geändert', 'Data has changed'),
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
      ),
      content: Text(
        t(
          'Jemand hat diese Daten im Web oder in der App geändert. Ihre Eingaben bleiben erhalten; prüfen Sie den aktuellen Stand und speichern Sie erneut.',
          'Someone edited this data in the app or on the web. Your changes are still here. Review the latest version and save again.',
        ),
        textAlign: TextAlign.center,
        style: TextStyle(color: context.eq.muted, height: 1.5),
      ),
      actions: [
        EqButton(
          label: t('Verstanden', 'Got it'),
          onPressed: () => Navigator.pop(ctx),
        ),
      ],
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
    ),
  );
}

/// Runs a mutation and maps failures to the contract's UX states. Returns null when it failed.
Future<T?> guarded<T>(
  BuildContext context,
  WidgetRef ref,
  Future<T> Function() run,
) async {
  try {
    return await run();
  } on ApiException catch (e) {
    if (!context.mounted) return null;
    if (e.isConflict) {
      await showConflict(context, ref);
    } else {
      showApiError(context, e);
    }
    return null;
  }
}

String issueProblemLabel(Tr t, String code) => switch (code) {
  'country' => t(
    'Land der Firma bestätigen (Firma & Design)',
    'Confirm company country in Company and design',
  ),
  'issuer.name' => t('Firmenname fehlt', 'Missing company name'),
  'issuer.address' => t('Firmenadresse fehlt', 'Missing company address'),
  'issuer.postalCode' => t(
    'Firmen-PLZ fehlt',
    'Missing company postcode',
  ),
  'issuer.city' => t('Firmenort fehlt', 'Missing company city'),
  'issuer.iban' => t('IBAN fehlt', 'Missing IBAN'),
  'issuer.vatId' => t('USt-IdNr. fehlt', 'Missing VAT ID'),
  'issuer.vatId_format' => t(
    'USt-IdNr. hat ein ungültiges Format',
    'Invalid VAT ID format',
  ),
  'customer.name' => t('Kundenname fehlt', 'Missing customer name'),
  'customer.address' => t('Kundenadresse fehlt', 'Missing customer address'),
  'customer.postalCode' => t(
    'Kunden-PLZ fehlt',
    'Missing customer postcode',
  ),
  'customer.city' => t('Kundenort fehlt', 'Missing customer city'),
  'customer.vatId' => t(
    'USt-IdNr. des Kunden fehlt',
    'Missing customer VAT ID',
  ),
  'customer.vatId_format' => t(
    'USt-IdNr. des Kunden ungültig',
    'Invalid customer VAT ID',
  ),
  'cross_border_not_supported' => t(
    'Grenzüberschreitend wird nicht unterstützt',
    'Cross-border transactions are unsupported',
  ),
  'private_domestic_b2b_only' => t(
    'Nur inländische B2B-Kunden (privat)',
    'Domestic private-sector B2B customers only',
  ),
  'future_issue_date' => t(
    'Rechnungsdatum liegt in der Zukunft',
    'Invoice date is in the future',
  ),
  'already_issued' => t('Bereits ausgestellt', 'Already issued'),
  'structured_einvoice_not_yet_validated' => t(
    'Strukturierte E-Rechnung noch nicht validiert',
    'Structured e-invoice not yet validated',
  ),
  'validator_unavailable' => t(
    'Validator nicht verfügbar',
    'Validator unavailable',
  ),
  _ => code,
};

/// Shows finance data states (loading, errors) for every Finance screen.
class FinanceView extends ConsumerWidget {
  const FinanceView({super.key, required this.builder, this.loading});
  final Widget Function(BuildContext, FinanceSnapshot) builder;
  final Widget? loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView<FinanceSnapshot>(
    value: ref.watch(financeProvider),
    onRefresh: () => ref.read(financeProvider.notifier).reload(),
    loading: loading,
    builder: (context,snap)=>snap.needsSubscription?Center(child:Padding(padding:const EdgeInsets.all(24),child:EqButton(label:trOf(ref)('Finance-Paket auswählen','Choose a Finance plan'),onPressed:()=>context.push('/finance/plans')))):builder(context,snap),
  );
}

String kindLabel(Tr t, String kind) => kind == 'offer' ? t('Angebot', 'Quote') : t('Rechnung', 'Invoice');
