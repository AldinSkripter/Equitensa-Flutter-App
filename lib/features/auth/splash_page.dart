import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  late final Timer _indicatorDelay;
  bool _showIndicator = false;

  @override
  void initState() {
    super.initState();
    _indicatorDelay = Timer(const Duration(milliseconds: 350), () {
      setState(() => _showIndicator = true);
    });
  }

  @override
  void dispose() {
    _indicatorDelay.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final loading = Tr.of(context)('Equitensa wird geladen', 'Loading Equitensa');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF111218),
        body: Semantics(
          label: loading,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const Center(
                child: CustomPaint(
                  size: Size.square(72),
                  painter: _LaunchMark(),
                ),
              ),
              if (_showIndicator)
                Align(
                  alignment: Alignment.center,
                  child: Transform.translate(
                    offset: const Offset(0, 60),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
                      builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
                      child: ExcludeSemantics(
                        child: SizedBox(
                          width: 88,
                          height: 3,
                          child: reduceMotion
                              ? const DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Color(0xFF51446B),
                                    borderRadius: BorderRadius.all(Radius.circular(3)),
                                  ),
                                )
                              : const LinearProgressIndicator(
                                  color: Color(0xFFAA98FC),
                                  backgroundColor: Color(0xFF2C273A),
                                  borderRadius: BorderRadius.all(Radius.circular(3)),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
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
