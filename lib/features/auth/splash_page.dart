import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';

/// Keep the same centre and 72 logical pixels as the native launch surfaces.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF111218),
    body: Center(
      child: Image.asset(
        'assets/brand/launch.png',
        width: 72,
        height: 72,
        semanticLabel: Tr.of(context)('Equitensa wird geladen', 'Loading Equitensa'),
      ),
    ),
  );
}
