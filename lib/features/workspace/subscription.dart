import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers.dart';
import '../../core/i18n.dart';
import '../../core/ui.dart';
import '../../data/api_client.dart';
import '../auth/contracts.dart';
import 'workspace_widgets.dart';

bool stripeDestination(Uri url) =>
    url.scheme == 'https' &&
    url.userInfo.isEmpty &&
    url.port == 443 &&
    const {'checkout.stripe.com', 'billing.stripe.com', 'invoice.stripe.com'}.contains(url.host);

class SubscriptionActions extends ConsumerStatefulWidget {
  const SubscriptionActions({
    super.key,
    required this.finance,
    required this.data,
    required this.order,
    required this.reload,
  });
  final bool finance;
  final Data data, order;
  final VoidCallback reload;
  @override
  ConsumerState<SubscriptionActions> createState() => _Actions();
}

class _Actions extends ConsumerState<SubscriptionActions> {
  String? id;
  bool busy = false, invoice = false;
  String interval = 'annual';
  int seats = 1;
  Data? contract;
  ApiClient get api => ref.read(apiClientProvider);
  bool get finance => widget.finance;
  List<Data> get plans => records(widget.data['plans']);
  Data? get choice => plans.where((p) => p['id'] == id).firstOrNull;
  String amount(num cents) => NumberFormat.currency(locale: 'de_DE', symbol: '€').format(cents / 100);
  String date(int seconds) =>
      DateFormat('dd.MM.yyyy').format(DateTime.fromMillisecondsSinceEpoch(seconds * 1000).toLocal());
  @override
  void initState() {
    super.initState();
    final saved = object(widget.data['pendingChoice']);
    id = saved['plan'] ?? api.selectedPlan;
    interval = finance ? saved['cycle'] ?? 'monthly' : 'annual';
    seats = saved['seats'] ?? choice?['includedSeats'] ?? 1;
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> stripe(dynamic value) async {
    final uri = Uri.tryParse(value?.toString() ?? '');
    if (uri == null || !stripeDestination(uri) || !await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) {
      throw const ApiException(502, 'CHECKOUT_UNAVAILABLE');
    }
  }

  Future<bool> confirm(Tr t, String description, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(t('Bestellung prüfen', 'Review order')),
          content: Text(description),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('Abbrechen', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
          ],
        ),
      ) ??
      false;
  Future<void> checkout(Tr t) async {
    final p = choice!;
    final company = ref.read(sessionProvider).value!.company.name;
    final selection = {'plan': id, 'interval': interval, if (finance) 'paidSeats': seats};
    final quote = finance
        ? await api.postJson('/finance/quote', selection)
        : <String, dynamic>{'chargeCents': p['annual'] * 100, 'minimumTotalCents': p['annual'] * 100};
    if (!mounted) return;
    final terms = await reviewContracts(context, api, purchase: true);
    if (terms == null || !mounted) return;
    final buyer = {
      'name': company,
      'country': 'DE',
      for (final k in ['street', 'postal', 'city']) k: terms[k],
    };
    final method = invoice
        ? t('Rechnung · 14 Tage', 'Invoice · 14 days')
        : t('Karte / SEPA über Stripe', 'Card / SEPA via Stripe');
    final period = interval == 'monthly' ? t('Monat', 'month') : t('Jahr', 'year');
    final description = [
      company,
      '${buyer['street']}, ${buyer['postal']} ${buyer['city']}, DE',
      '',
      '${finance ? 'Finance' : 'Pay'} · ${t.label(p['name'])}',
      if (finance) '${quote['paidSeats']} ${t('Plätze', 'seats')}',
      '${amount(quote['chargeCents'])} / $period',
      method,
      t('12 Monate Mindestlaufzeit · automatische Verlängerung', '12-month minimum term · automatic renewal'),
      '${t('Mindestbetrag', 'Minimum total')}: ${amount(quote['minimumTotalCents'])}',
      t('Endpreis. Gemäß § 19 UStG wird keine Umsatzsteuer berechnet.', 'Final price. No VAT charged under § 19 UStG.'),
    ].join('\n');
    if (!await confirm(
          t,
          description,
          invoice
              ? t('Zahlungspflichtig bestellen', 'Order with obligation to pay')
              : t('Weiter zu Stripe', 'Continue to Stripe'),
        ) ||
        !mounted) {
      return;
    }
    final result = await api.postJson(finance ? '/finance/checkout' : '/billing/checkout', {
      ...selection,
      ...terms,
      'country': 'DE',
      'legalAccepted': true,
      'accepted': true,
      if (!finance) 'contractVersion': widget.data['contractVersion'],
      if (invoice) 'invoice': buyer else 'buyer': buyer,
    });
    if (!mounted) return;
    if (result['paymentStatus'] == 'PENDING_PAYMENT') {
      showSnack(
        context,
        t('Rechnung angefordert. Zahlungsziel: 14 Tage.', 'Invoice requested. Payment due in 14 days.'),
      );
      ref.invalidate(financeProvider);
      widget.reload();
    } else {
      await stripe(result['url']);
    }
  }

  Future<void> manage(Tr t) async {
    final info = await api.getJson(finance ? '/finance/contract' : '/billing/cancellation');
    if (!mounted) return;
    if (finance) {
      final current = object(info['current']);
      setState(() {
        contract = info;
        id = current['plan'];
        interval = current['interval'];
        seats = current['paidSeats'];
      });
      return;
    }
    final end = DateFormat('dd.MM.yyyy').format(DateTime.parse(info['cancelAt']).toLocal());
    if (info['scheduled'] == true) {
      showSnack(context, t('Gekündigt zum $end', 'Cancellation scheduled for $end'));
      return;
    }
    if (await confirmAction(
          context,
          t('Zum $end kündigen?', 'Cancel on $end?'),
          t('Bis dahin bleiben Zahlungen fällig.', 'Payments remain due until then.'),
        ) &&
        mounted) {
      await api.postJson('/billing/cancellation', {'orderId': info['orderId'], 'confirm': true});
      widget.reload();
    }
  }

  Future<void> update(Tr t, String action, String title) async {
    final info = contract!;
    final body = <String, dynamic>{'version': info['version'], 'confirm': true, 'action': action};
    var details = title;
    if (action == 'cancel') {
      body['at'] = info['end'];
      details += ' · ${date(info['end'])}';
    }
    if (action == 'change') {
      final current = object(info['current']);
      final next = await api.postJson('/finance/quote', {'plan': id, 'paidSeats': seats, 'interval': interval});
      final lower =
          plans.indexWhere((p)=>p['id']==id) < plans.indexWhere((p) => p['id'] == current['plan']) ||
          next['paidSeats'] < current['paidSeats'] ||
          next['chargeCents'] < current['chargeCents'];
      final at = info[lower ? 'end' : 'period'];
      body.addAll({'at': at, 'amount': next['chargeCents'], 'plan': id, 'seats': next['paidSeats']});
      details =
          '${t.label(choice!['name'])} · ${next['paidSeats']} ${t('Plätze', 'seats')}\n${amount(next['chargeCents'])} / ${interval == 'annual' ? t('Jahr', 'year') : t('Monat', 'month')} · ${date(at)}';
    }
    if (mounted && await confirmAction(context, title, details) && mounted) {
      await api.postJson('/finance/contract', body);
      if (mounted) {
        ref.invalidate(financeProvider);
        widget.reload();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = trOf(ref);
    final data = widget.data;
    final order = widget.order;
    final existing = finance
        ? data['existingContract'] == true || data['needsSubscription'] != true
        : order.isNotEmpty && !['canceled', 'cancelled', 'incomplete_expired'].contains(order['status']);
    final info = contract;
    final change =
        info != null &&
        info['active'] == true &&
        info['external'] != true &&
        info['cancel'] == null &&
        info['pending'] == null;
    final buy = !existing && data['demo'] != true && data['mode'] != 'sandbox' && data['mode'] != 'unconfigured';
    Widget button(String title, Future<void> Function() task) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: FilledButton(onPressed: busy ? null : () => run(task), child: Text(title)),
    );
    Widget action(String key, String title) => button(title, () => update(t, key, title));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (busy) const LinearProgressIndicator(),
        if (data['mode'] == 'unconfigured')
          NoticeBanner(t('Buchung derzeit nicht verfügbar.', 'Checkout is currently unavailable.')),
        if (data['invoiceUrl'] != null) button(t('Rechnung öffnen', 'Open invoice'), () => stripe(data['invoiceUrl'])),
        if (existing && order['mode'] == 'stripe')
          button(
            t('Zahlungsmittel verwalten', 'Manage payment methods'),
            () async => stripe((await api.postJson('/billing/portal', {}))['url']),
          ),
        if (existing &&
            ((finance && data['demo'] != true && order['manualUntil'] == null) ||
                (!finance && order['mode'] == 'stripe' && order['contract'] != null)))
          button(
            finance
                ? t('Vertrag verwalten', 'Manage contract')
                : t('Kündigungstermin prüfen', 'Review cancellation date'),
            () => manage(t),
          ),
        if (info != null) ...[
          if (info['url'] != null) button(t('Rechnung öffnen', 'Open invoice'), () => stripe(info['url'])),
          if (info['external'] == true)
            NoticeBanner(t('Externe Vertragsverwaltung', 'Externally managed contract'))
          else if (info['pending'] != null)
            action('undo', t('Änderung zurücknehmen', 'Undo scheduled change'))
          else if (info['cancel'] != null)
            action('resume', t('Kündigung zurücknehmen', 'Resume subscription'))
          else
            action('cancel', t('Vertrag kündigen', 'Cancel subscription')),
        ],
        if (plans.isNotEmpty)
          SectionTitle(
            finance ? t('Monatliche Grundpreise', 'Monthly base prices') : t('Jährliche Abrechnung', 'Annual billing'),
          ),
        for (final p in plans)
          entryCard(
            context,
            t.label(p['name']),
            finance
                ? '${amount(p['monthlyCents'])} · ${p['includedSeats']} ${t('Plätze inkl.', 'seats included')}'
                : '${amount(p['annual'] * 100)} / ${t('Jahr', 'year')}',
            trailing: Icon(
              (buy || change ? id : order['plan']) == p['id'] ? Icons.check_circle : Icons.circle_outlined,
            ),
            onTap: busy || !(buy || change)
                ? null
                : () => setState(() {
                    id = p['id'];
                    seats = p['includedSeats'] ?? 1;
                  }),
          ),
        if ((buy || change) && choice != null) ...[
          if (finance && buy)
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'monthly', label: Text(t('Monatlich', 'Monthly'))),
                ButtonSegment(value: 'annual', label: Text(t('Jährlich', 'Annual'))),
              ],
              selected: {interval},
              onSelectionChanged: busy ? null : (v) => setState(() => interval = v.first),
            ),
          if (finance && id != 'finance_start')
            Row(
              children: [
                Expanded(child: Text('${t('Plätze', 'Seats')}: $seats')),
                IconButton(
                  onPressed: busy || seats <= choice!['includedSeats'] ? null : () => setState(() => seats--),
                  icon: const Icon(Icons.remove),
                ),
                IconButton(
                  onPressed: busy || seats >= 1000 ? null : () => setState(() => seats++),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          if (change)
            action('change', t('Vertragsänderung prüfen', 'Review contract change'))
          else ...[
            if (data['invoiceAvailable'] == true)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('Kauf auf Rechnung · 14 Tage', 'Pay by invoice · 14 days')),
                value: invoice,
                onChanged: busy ? null : (v) => setState(() => invoice = v),
              ),
            button(t('Bestellung prüfen', 'Review order'), () => checkout(t)),
          ],
        ],
      ],
    );
  }
}
