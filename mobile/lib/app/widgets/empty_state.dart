import 'package:material_ui/material_ui.dart';

import '../theme.dart';

enum EmptyArt { questions, notes, progress, cards, terms, search }

/// A friendly empty screen: a small drawn picture in the theme's colours, then one plain sentence.
/// The picture is drawn with code (no image files), so it follows every theme and costs nothing to ship.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.art, required this.message});
  final EmptyArt art;
  final String message;

  @override
  Widget build(BuildContext context) {
    final k = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ExcludeSemantics(child: CustomPaint(size: const Size(132, 108), painter: _ArtPainter(art, k))),
          const SizedBox(height: 16),
          Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
        ]),
      ),
    );
  }
}

class _ArtPainter extends CustomPainter {
  const _ArtPainter(this.art, this.k);
  final EmptyArt art;
  final ThemeTokens k;

  @override
  void paint(Canvas c, Size s) {
    final fill = Paint()..color = k.surface2;
    final line = Paint()
      ..color = k.borderStrong
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final accent = Paint()..color = k.accent;
    final soft = Paint()..color = k.accent.withValues(alpha: 0.18);
    RRect r(double x, double y, double w, double h, [double rad = 12]) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(rad));

    c.drawCircle(Offset(s.width * 0.5, s.height * 0.52), 50, soft);
    switch (art) {
      case EmptyArt.questions:
      case EmptyArt.search:
        final back = r(30, 22, 68, 74);
        c.save();
        c.translate(64, 60);
        c.rotate(-0.12);
        c.translate(-64, -60);
        c.drawRRect(back, fill);
        c.drawRRect(back, line);
        c.restore();
        c.drawRRect(r(36, 16, 68, 74), Paint()..color = k.surface1);
        c.drawRRect(r(36, 16, 68, 74), line);
        for (var i = 0; i < 3; i++) {
          c.drawLine(Offset(48, 34.0 + i * 14), Offset(92 - i * 10, 34.0 + i * 14), line);
        }
        c.drawCircle(const Offset(100, 84), 14, accent);
        final plus = Paint()
          ..color = k.accentContrast
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;
        c.drawLine(const Offset(100, 78), const Offset(100, 90), plus);
        c.drawLine(const Offset(94, 84), const Offset(106, 84), plus);
      case EmptyArt.notes:
        c.drawRRect(r(34, 16, 64, 78), Paint()..color = k.surface1);
        c.drawRRect(r(34, 16, 64, 78), line);
        for (var i = 0; i < 4; i++) {
          c.drawLine(Offset(46, 38.0 + i * 12), Offset(86, 38.0 + i * 12), line);
        }
        c.drawRRect(r(34, 16, 64, 14, 8), accent);
      case EmptyArt.progress:
        c.drawRRect(r(28, 20, 76, 72), Paint()..color = k.surface1);
        c.drawRRect(r(28, 20, 76, 72), line);
        final bars = [24.0, 40.0, 32.0, 52.0];
        for (var i = 0; i < bars.length; i++) {
          c.drawRRect(r(40 + i * 15, 84 - bars[i], 9, bars[i], 4), i == 3 ? accent : fill);
        }
      case EmptyArt.cards:
        c.save();
        c.translate(66, 58);
        c.rotate(0.14);
        c.translate(-66, -58);
        c.drawRRect(r(32, 26, 68, 50), fill);
        c.drawRRect(r(32, 26, 68, 50), line);
        c.restore();
        c.drawRRect(r(30, 32, 70, 52), Paint()..color = k.surface1);
        c.drawRRect(r(30, 32, 70, 52), line);
        c.drawCircle(const Offset(65, 58), 9, accent);
      case EmptyArt.terms:
        c.drawRRect(r(30, 20, 72, 74), Paint()..color = k.surface1);
        c.drawRRect(r(30, 20, 72, 74), line);
        c.drawLine(const Offset(44, 20), const Offset(44, 94), line);
        c.drawRRect(r(54, 36, 36, 10, 5), accent);
        c.drawLine(const Offset(54, 60), const Offset(90, 60), line);
        c.drawLine(const Offset(54, 72), const Offset(78, 72), line);
    }
  }

  @override
  bool shouldRepaint(_ArtPainter o) => o.art != art || o.k != k;
}
