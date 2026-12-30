import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/i18n.dart';
import '../../core/providers.dart';
import '../workspace/workspace_widgets.dart';

const documentStyleFields = [
  Input('accent', 'Akzentfarbe #RRGGBB', 'Accent colour #RRGGBB'),
  Input('design.textColor', 'Textfarbe #RRGGBB', 'Text colour #RRGGBB'),
  Input('design.surfaceColor', 'Flächenfarbe #RRGGBB', 'Background colour #RRGGBB'),
  Input(
    'design.template',
    'Vorlage',
    'Template',
    options: {'signature': 'Signature', 'minimal': 'Minimal', 'editorial': 'Editorial', 'business': 'Business'},
  ),
  Input('design.font', 'Schrift', 'Font', options: {'sans': 'Sans', 'serif': 'Serif', 'mono': 'Mono'}),
  Input(
    'design.density',
    'Abstände',
    'Spacing',
    options: {'comfortable': 'Großzügig', 'compact': 'Kompakt'},
  ),
  Input(
    'design.logoPosition',
    'Logo-Position',
    'Logo position',
    options: {'left': 'Links', 'right': 'Rechts'},
  ),
  Input('design.fontSize', 'Schriftgröße 9–13', 'Font size 9–13', kind: 'number'),
  Input('design.logoWidth', 'Logo-Breite 50–150', 'Logo width 50–150', kind: 'number'),
  Input('design.pageMargin', 'Seitenrand 30–60', 'Page margin 30–60', kind: 'number'),
  Input('design.titleSize', 'Titelgröße 18–36', 'Title size 18–36', kind: 'number'),
  Input(
    'design.titleAlign',
    'Titel-Ausrichtung',
    'Title alignment',
    options: {'left': 'Links', 'center': 'Mitte', 'right': 'Rechts'},
  ),
  Input(
    'design.tableStyle',
    'Tabellenstil',
    'Table style',
    options: {'soft': 'Soft', 'plain': 'Plain', 'contrast': 'Contrast'},
  ),
  Input(
    'design.columns',
    'Spalten und Reihenfolge',
    'Columns and order',
    kind: 'list',
    options: {
      'position': 'Position',
      'description': 'Beschreibung',
      'quantity': 'Menge',
      'unitPrice': 'Preis',
      'total': 'Gesamt',
      'rate': 'USt.',
      'discount': 'Rabatt',
    },
  ),
  Input('design.invoiceTitle', 'Rechnungstitel', 'Invoice title'),
  Input('design.offerTitle', 'Angebotstitel', 'Quote title'),
  Input('design.paymentQr', 'Zahlungs-QR anzeigen', 'Show payment QR code', kind: 'bool'),
  Input('design.qrPosition', 'QR-Position', 'QR position', options: {'left': 'Links', 'right': 'Rechts'}),
];

class PaymentQrAction extends ConsumerWidget {
  const PaymentQrAction({super.key, required this.draft});
  final Data Function() draft;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = trOf(ref);
    return AsyncAction(
      label: t('Zahlungs-QR prüfen', 'Check payment QR code'),
      action: () async {
        final result = await ref.read(apiClientProvider).postJson('/finance/qr-preview', draft());
        final qr = object(result['qr']);
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(t('Zahlungs-QR', 'Payment QR code')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (qr['image'] != null)
                  SizedBox(
                    width: 220,
                    height: 220,
                    child: SvgPicture.memory(base64Decode(qr['image'].toString().split(',').last)),
                  ),
                Text(
                  qr['testOnly'] == true
                      ? t('TEST · Kein Zahlungscode', 'TEST · Not a payment code')
                      : qr['image'] == null
                      ? t(
                          'QR im Design aktivieren und Bankdaten ergänzen.',
                          'Enable QR in design settings and enter bank details.',
                        )
                      : '${qr['format']}',
                ),
              ],
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
          ),
        );
      },
    );
  }
}
