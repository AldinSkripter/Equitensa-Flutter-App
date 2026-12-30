import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../domain/models.dart';
import 'providers.dart';

/// German / English inline translation like the web app's `L(de, en)`.
class Tr {
  const Tr(this.lang);
  final String lang;
  factory Tr.of(BuildContext context) => Tr(Localizations.localeOf(context).languageCode);
  String label(String value) => en ? _labels[value] ?? value : value;
  dynamic localized(Map data) => data[lang] ?? data['de'];
  bool get en => lang == 'en';
  String call(String de, String enText) => en ? enText : de;
}

Tr trOf(WidgetRef ref) => Tr(ref.watch(languageProvider));

/// Locale used for number/date formatting; follows the company country, like the web.
class Fmt {
  const Fmt(this.country);
  final Country country;

  String money(int cents) => NumberFormat.simpleCurrency(
    locale: country.locale,
    name: 'EUR',
  ).format(cents / 100);

  String moneyShort(int cents) => NumberFormat.compactSimpleCurrency(
    locale: country.locale,
    name: 'EUR',
    decimalDigits: 0,
  ).format(cents / 100);

  String number(num v, {int digits = 2}) => NumberFormat.decimalPatternDigits(
    locale: country.locale,
    decimalDigits: digits,
  ).format(v);

  String percent(num v) => '${number(v)} %';

  static String today() => DateTime.now().toIso8601String().substring(0, 10);
}

Fmt fmtOf(WidgetRef ref) => Fmt(ref.watch(countryProvider));

const _labels = <String, String>{
  'Großzügig': 'Spacious',
  'Kompakt': 'Compact',
  'Links': 'Left',
  'Rechts': 'Right',
  'Mitte': 'Centre',
  'Position': 'Item',
  'Beschreibung': 'Description',
  'Menge': 'Quantity',
  'Preis': 'Price',
  'Gesamt': 'Total',
  'USt.': 'VAT',
  'Rabatt': 'Discount',
  'Büro': 'Office',
  'Reisen': 'Travel',
  'Dienstleistungen': 'Services',
  'Sonstiges': 'Other',
  'Monatlich': 'Monthly',
  'Quartalsweise': 'Quarterly',
  'Jährlich': 'Annually',
  'Einleitung': 'Introduction',
  'Nach Positionen': 'After items',
  'Abschluss': 'Closing',
  'Vorbereitet': 'Prepared',
  'Extern versandt': 'Sent externally',
  'Angenommen': 'Accepted',
  'Abgelehnt': 'Rejected',
  '7 Tage': '7 days',
  '30 Tage': '30 days',
  '90 Tage': '90 days',
  'Dokumente': 'Documents',
  'Zahlungen': 'Payments',
  'Ausgaben': 'Expenses',
  'Kontakte': 'Contacts',
  'Artikel': 'Items',
  'Personalnummer': 'Employee ID',
  'Geschlecht': 'Gender',
  'Tätigkeit': 'Job',
  'Gleichwertige Kategorie': 'Equal-value category',
  'KV-Stufe': 'Collective agreement grade',
  'Jahresgrundvergütung': 'Annual base pay',
  'Variable Jahresvergütung': 'Annual variable pay',
  'Bezahlte Jahresstunden': 'Annual paid hours',
  'Wochenstunden': 'Weekly hours',
  'Erster Monat': 'First month',
  'Letzter Monat': 'Last month',
  'Buchungs-ID': 'Transaction ID',
  'Monat YYYY-MM': 'Month YYYY-MM',
  'Entgeltart': 'Pay type',
  'Bruttobetrag': 'Gross amount',
  'Währung': 'Currency',
  'Bezahlte Stunden': 'Paid hours',
  'Korrektur-Referenz': 'Correction reference',
  'Arbeitsblatt': 'Worksheet',
  'Datensatzpfad': 'Record path',
  'ZIP-Datei': 'ZIP file',
  'Beschäftigte': 'Employees',
  'Vertretung': 'Representatives',
  'Gleichbehandlungsstelle': 'Equality body',
  'Arbeitsaufsicht': 'Labour inspectorate',
  'Entgeltinformation': 'Pay information',
  'Klarstellung': 'Clarification',
  'Anwendungsbereich': 'Scope',
  'Einstellung': 'Recruitment',
  'Kriterienzugang': 'Access to criteria',
  'Entgelt-Geheimhaltung': 'Pay confidentiality',
  'Barrierefreiheit': 'Accessibility',
  'Berichtszustellung': 'Report delivery',
  'Datenschutz': 'Privacy',
  'Sozialer Dialog': 'Social dialogue',
  'Rechtsdurchsetzung': 'Enforcement',
  'Öffentliche Aufträge': 'Public procurement',
  'Benachteiligungsschutz': 'Protection against retaliation',
  'Nationale Regeln': 'National rules',
  'Offen': 'Open',
  'Nachweis erfasst': 'Evidence recorded',
  'Nicht anwendbar': 'Not applicable',
  '3 Jahre': '3 years',
  '5 Jahre': '5 years',
  'Grundvergütung': 'Base pay',
  'Variabel': 'Variable',
  'Ausgeschlossen': 'Excluded',
  'Management & Vertretung': 'Management and representatives',
  'Meldestelle': 'Reporting body',
  'Öffentlich': 'Public',
  'Entgeltbericht': 'Pay report',
  'Gemeinsame Entgeltbewertung': 'Joint pay assessment',
  'Bis 99 Mitarbeitende': 'Up to 99 employees',
  '100–149 Mitarbeitende': '100–149 employees',
  '150–249 Mitarbeitende': '150–249 employees',
  '250–999 Mitarbeitende': '250–999 employees',
  'Ab 1.000 Mitarbeitende': '1,000+ employees',
  '1 Nutzer · Angebote & Rechnungen': '1 user · quotes and invoices',
  '2 Nutzer · Bank & Ausgaben': '2 users · banking and expenses',
  '3 Nutzer · Wiederkehrende Entwürfe': '3 users · recurring drafts',
  'Rechnungen': 'Invoices',
  'Bearbeitung': 'Editor',
  'Buchhaltung': 'Accounting',
  'Betriebsrat': 'Works council',
  'Unternehmensgruppe': 'Company group',
  'Inland': 'Domestic',
  'Kleinunternehmer': 'Small business',
  'Inländische USt. bei Auslandskunden': 'Domestic VAT for foreign customers',
  'Innergemeinschaftliche Lieferung': 'Intra-Community supply',
  'Ausfuhrlieferung': 'Export supply',
  'Leistungsort und B2B-Grundregel geprüft': 'Place of supply and general B2B rule verified',
  'Prüfdatum': 'Review date',
  'Nachweis / Referenz': 'Evidence or reference',
  'Inländische Besteuerung geprüft': 'Domestic taxation verified',
  'Kleinunternehmerbefreiung bestätigt': 'Small business exemption confirmed',
  'Liefervoraussetzungen geprüft': 'Supply conditions verified',
  'Bestimmungsland (ISO-Code)': 'Destination country (ISO code)',
  'Transportnachweis': 'Transport evidence',
  'Meldepflicht geprüft': 'Reporting obligation checked',
  'Nachweis der Unternehmereigenschaft': 'Proof of business status',
  'Grundentgelt': 'Base pay',
  'Geschlecht (M/F/O)': 'Gender (M/F/O)',
  'Vergleichsgruppe': 'Comparison group',
  'Grundgehalt / Jahr': 'Annual base pay',
  'Zulagen / Jahr': 'Annual allowances',
};
