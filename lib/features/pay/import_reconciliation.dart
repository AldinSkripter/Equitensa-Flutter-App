import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/ui.dart';

class ImportReconciliation extends StatelessWidget {
  const ImportReconciliation({super.key, required this.totals});

  final Map<String, dynamic> totals;

  @override
  Widget build(BuildContext context) {
    final t = Tr.of(context);
    final locale = t.en ? 'en-IE' : 'de-DE';
    final euro = NumberFormat.simpleCurrency(locale: locale, name: 'EUR');
    final hours = NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: 2);
    final variablePay = totals['variablePayMapped'] == true
        ? euro.format((totals['variablePayCents'] as num) / 100)
        : t('Keine Spalte zugeordnet', 'No column mapped');
    return NoticeBanner(
      [
        t('Summen vor dem Import · mit der Abrechnung abgleichen', 'Totals before import · compare with payroll'),
        '${t('Beschäftigte', 'Employees')}: ${totals['employees']}',
        '${t('Grundvergütung', 'Base pay')}: ${euro.format((totals['basePayCents'] as num) / 100)}',
        '${t('Variable Vergütung', 'Variable pay')}: $variablePay',
        '${t('Bezahlte Stunden', 'Paid hours')}: ${hours.format(totals['paidHours'] as num)}',
      ].join('\n'),
    );
  }
}
