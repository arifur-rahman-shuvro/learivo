import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A round progress meter that fills smoothly. Honours "remove animations" on the phone.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.value, this.size = 84, this.stroke = 9, this.child});
  final double value;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final k = context.tokens;
    final instant = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
      duration: instant ? Duration.zero : Duration(milliseconds: k.motionBaseMs * 3),
      curve: const Cubic(0.2, 0.7, 0.2, 1),
      builder: (context, v, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(v, k.accent, k.surface3, stroke, k.ringRound),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.v, this.color, this.track, this.stroke, this.round);
  final double v;
  final Color color, track;
  final double stroke;
  final bool round;

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset(stroke / 2, stroke / 2) & Size(s.width - stroke, s.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = round ? StrokeCap.round : StrokeCap.butt;
    canvas.drawArc(rect, 0, math.pi * 2, false, p..color = track);
    if (v > 0) canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color || o.track != track;
}
