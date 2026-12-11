import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// The soft page background behind the tab screens: coloured light at the top for Default and Forest,
/// a star field for Space, nothing for AMOLED. Painted once, no blur, no animation.
class PageGlow extends StatelessWidget {
  const PageGlow({super.key});

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    return IgnorePointer(
      child: RepaintBoundary(child: CustomPaint(painter: _GlowPainter(look.theme, look.brightness), size: Size.infinite)),
    );
  }
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter(this.theme, this.brightness);
  final LearivoTheme theme;
  final Brightness brightness;

  void _radial(Canvas c, Size s, Offset center, double radius, Color color) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    c.drawRect(Offset.zero & s, Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)], stops: const [0, 1]).createShader(rect));
  }

  @override
  void paint(Canvas canvas, Size s) {
    final dark = brightness == Brightness.dark;
    switch (theme) {
      case LearivoTheme.defaultTheme:
        _radial(canvas, s, Offset(s.width * 0.12, -s.height * 0.02), s.width * 1.0, const Color(0xFF6366F1).withValues(alpha: dark ? 0.22 : 0.14));
        _radial(canvas, s, Offset(s.width, 0), s.width * 0.8, const Color(0xFF38BDF8).withValues(alpha: 0.10));
      case LearivoTheme.forest:
        _radial(canvas, s, Offset(s.width * 0.5, -s.height * 0.04), s.width * 1.1, (dark ? const Color(0xFFF2B84B) : const Color(0xFFD4A843)).withValues(alpha: dark ? 0.12 : 0.20));
        final green = (dark ? const Color(0xFF7BC47F) : const Color(0xFF2F6B3A)).withValues(alpha: dark ? 0.08 : 0.10);
        canvas.drawRect(
          Rect.fromLTWH(0, 0, s.width, s.height * 0.42),
          Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [green, green.withValues(alpha: 0)]).createShader(Rect.fromLTWH(0, 0, s.width, s.height * 0.42)),
        );
      case LearivoTheme.space:
        _radial(canvas, s, Offset(s.width * 0.8, s.height * 0.05), s.width * 0.9, const Color(0xFF7C5CFF).withValues(alpha: 0.16));
        var x = 12345;
        double next() {
          x = (x * 1664525 + 1013904223) & 0xFFFFFFFF;
          return x / 4294967296;
        }

        final p = Paint();
        for (var i = 0; i < 70; i++) {
          final a = 0.35 + next() * 0.6;
          p.color = (next() > 0.7 ? const Color(0xFFC8DCFF) : const Color(0xFFFFFFFF)).withValues(alpha: a);
          canvas.drawCircle(Offset(next() * s.width, next() * s.height), 0.5 + next() * math.sqrt(1.1), p);
        }
      case LearivoTheme.amoled:
        break;
    }
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.theme != theme || old.brightness != brightness;
}
