import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// The Sakina mark (v2): one continuous arch — a dome, a doorway, a mihrab — and a single
/// orb of light rising inside it. Two shapes, no ornament.
/// [draw] 0..1 traces the arch from both feet up to the crown; [rise] 0..1 lifts the orb; [glow] 0..1 blooms it.
class SakinaMark extends StatelessWidget {
  const SakinaMark({super.key, this.size = 120, this.draw = 1, this.rise = 1, this.glow = 1, this.tile = false});
  final double size;
  final double draw;
  final double rise;
  final double glow;
  final bool tile; // draw on the app-icon tile

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(size: Size.square(size), painter: MarkPainter(draw.clamp(0, 1), rise.clamp(0, 1), glow.clamp(0, 1), tile)),
      );
}

class MarkPainter extends CustomPainter {
  MarkPainter(this.draw, this.rise, this.glow, this.tile);
  final double draw, rise, glow;
  final bool tile;

  static Path arch(double w) {
    // feet at y .80, crown at y .17; soft ogee crown
    Offset p(double x, double y) => Offset(x * w, y * w);
    return Path()
      ..moveTo(p(.25, .80).dx, p(.25, .80).dy)
      ..lineTo(p(.25, .47).dx, p(.25, .47).dy)
      ..cubicTo(p(.25, .31).dx, p(.25, .31).dy, p(.38, .23).dx, p(.38, .23).dy, p(.5, .17).dx, p(.5, .17).dy)
      ..cubicTo(p(.62, .23).dx, p(.62, .23).dy, p(.75, .31).dx, p(.75, .31).dy, p(.75, .47).dx, p(.75, .47).dy)
      ..lineTo(p(.75, .80).dx, p(.75, .80).dy);
  }

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    if (tile) {
      final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(w * 0.23));
      canvas.drawRRect(r, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2E1A4A), Color(0xFF120A1C)]).createShader(Offset.zero & s));
    }
    final stroke = w * 0.075;
    final cx = w / 2;
    final orbR = w * 0.125;
    final cy = w * (0.80 - 0.02) - (w * 0.19) * Curves.easeOutCubic.transform(rise);

    // halo
    if (glow > 0) {
      canvas.drawCircle(
        Offset(cx, cy),
        orbR * 3.4,
        Paint()
          ..shader = RadialGradient(colors: [const Color(0xFFFFC48A).withValues(alpha: 0.55 * glow), const Color(0xFFE2647A).withValues(alpha: 0.16 * glow), Colors.transparent], stops: const [0, .42, 1])
              .createShader(Rect.fromCircle(center: Offset(cx, cy), radius: orbR * 3.4)),
      );
    }
    // orb, clipped to the arch's inner opening so it seems to rise from the threshold
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(w * .25 + stroke / 2, 0, w * .75 - stroke / 2, w * .80));
    canvas.drawCircle(
      Offset(cx, cy),
      orbR,
      Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE6C4), Color(0xFFFFB27A), Color(0xFFE6708A)]).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: orbR)),
    );
    canvas.restore();

    // the arch, traced from both feet toward the crown
    final path = arch(w);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = ui.Gradient.linear(Offset(0, w * .15), Offset(0, w * .82), [const Color(0xFFF5F1FA), const Color(0xFFC9B6FF)]);
    if (draw >= 1) {
      canvas.drawPath(path, paint);
    } else if (draw > 0) {
      final m = path.computeMetrics().first;
      final half = m.length / 2;
      canvas.drawPath(m.extractPath(0, half * draw), paint);
      canvas.drawPath(m.extractPath(m.length - half * draw, m.length), paint);
    }
    // a hairline threshold under the feet
    if (draw > 0.6) {
      final a = ((draw - 0.6) / 0.4).clamp(0.0, 1.0);
      canvas.drawLine(
        Offset(w * (0.5 - 0.30 * a), w * .80 + stroke * 0.9),
        Offset(w * (0.5 + 0.30 * a), w * .80 + stroke * 0.9),
        Paint()
          ..strokeWidth = math.max(1, w * 0.012)
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFC9B6FF).withValues(alpha: 0.55 * a),
      );
    }
  }

  @override
  bool shouldRepaint(MarkPainter o) => o.draw != draw || o.rise != rise || o.glow != glow || o.tile != tile;
}
