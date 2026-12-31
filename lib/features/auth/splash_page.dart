import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tr.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    const mark = CustomPaint(size: Size.square(72), painter: _LaunchMark());

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF111218),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 440 || MediaQuery.textScalerOf(context).scale(13) > 20;
            final attribution = Text.rich(
              TextSpan(
                text: t('Ein Produkt von ', 'A product by '),
                children: const [
                  TextSpan(
                    text: 'JDAxis',
                    style: TextStyle(color: Color(0xFFF1EAFB), fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFABA0C1), fontSize: 12),
            );
            final details = Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Equitensa',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1,
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: 144,
                    height: 3,
                    child: reduceMotion
                        ? const DecoratedBox(
                            decoration: BoxDecoration(
                              color: Color(0xFF655592),
                              borderRadius: BorderRadius.all(Radius.circular(3)),
                            ),
                          )
                        : const LinearProgressIndicator(
                            color: Color(0xFFAE9BFF),
                            backgroundColor: Color(0xFF352D48),
                            borderRadius: BorderRadius.all(Radius.circular(3)),
                          ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    t('Arbeitsbereich wird geladen', 'Loading your workspace'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFCBC2DF), fontSize: 13),
                  ),
                ],
              ),
            );

            return Stack(
              fit: StackFit.expand,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -.06),
                      radius: .72,
                      colors: [Color(0xFF392760), Color(0xFF1E1830), Color(0xFF111218)],
                      stops: [0, .56, 1],
                    ),
                  ),
                ),
                if (compact)
                  SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            mark,
                            const SizedBox(height: 18),
                            details,
                            const SizedBox(height: 24),
                            attribution,
                          ],
                        ),
                      ),
                    ),
                  )
                else ...[
                  for (final diameter in [112.0, 156.0, 202.0])
                    Center(
                      child: Container(
                        width: diameter,
                        height: diameter,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFFAA93FF).withValues(alpha: .10)),
                        ),
                      ),
                    ),
                  const Center(child: mark),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: SafeArea(
                      top: false,
                      minimum: const EdgeInsets.only(bottom: 26),
                      child: attribution,
                    ),
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.only(top: constraints.maxHeight / 2 + 70),
                      child: details,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Matches the native launch artwork and paints on the first frame.
class _LaunchMark extends CustomPainter {
  const _LaunchMark();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final tile = Path()
      ..moveTo(24, 0)
      ..lineTo(76, 0)
      ..quadraticBezierTo(100, 0, 100, 24)
      ..lineTo(100, 76)
      ..quadraticBezierTo(100, 100, 76, 100)
      ..lineTo(24, 100)
      ..quadraticBezierTo(0, 100, 0, 76)
      ..lineTo(0, 24)
      ..quadraticBezierTo(0, 0, 24, 0)
      ..close();
    canvas.drawPath(tile, Paint()..color = const Color(0xFF7053F6));

    final mark = Path()
      ..moveTo(26, 51)
      ..lineTo(42, 35)
      ..lineTo(54, 44)
      ..lineTo(76, 22)
      ..moveTo(26, 65)
      ..lineTo(26, 78)
      ..moveTo(42, 55)
      ..lineTo(42, 78)
      ..moveTo(58, 60)
      ..lineTo(58, 78)
      ..moveTo(74, 44)
      ..lineTo(74, 78);
    canvas.drawPath(
      mark,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LaunchMark oldDelegate) => false;
}
