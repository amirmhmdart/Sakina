import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:material_ui/material_ui.dart';

import '../data/prayer.dart';
import '../theme.dart';
import 'home.dart';

class QiblaTab extends StatefulWidget {
  const QiblaTab({super.key});
  @override
  State<QiblaTab> createState() => _QiblaTabState();
}

class _QiblaTabState extends State<QiblaTab> {
  StreamSubscription<CompassEvent>? sub;
  double? heading;
  double? accuracy;
  bool wasAligned = false;

  @override
  void initState() {
    super.initState();
    sub = FlutterCompass.events?.listen((e) {
      if (!mounted || e.heading == null) return;
      setState(() {
        heading = e.heading;
        accuracy = e.accuracy;
      });
    });
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final qibla = PrayerEngine.qibla();
    final h = heading ?? 0;
    final diff = ((qibla - h) % 360 + 540) % 360 - 180;
    final aligned = heading != null && diff.abs() <= 4;
    if (aligned && !wasAligned) HapticFeedback.heavyImpact();
    wasAligned = aligned;
    final km = PrayerEngine.distanceToMakkah().round();

    return TabPage(
      image: 'assets/bg/qibla.jpg',
      sheetTop: 150,
      nearness: aligned ? 1 : 0.25,
      sheet: Column(children: [
        Row(children: [Text('القبلة', style: SK.t(26, w: FontWeight.w300)), const Spacer(), Text('${qibla.round()}° · $km كم لمكة', style: SK.t(12, c: SK.text3))]),
        const SizedBox(height: 16),
        AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          width: 280,
          height: 280,
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [if (aligned) BoxShadow(color: SK.candle.withValues(alpha: 0.45), blurRadius: 40)]),
          child: Glass(
            radius: 999,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: -h),
              duration: const Duration(milliseconds: 300),
              builder: (_, rot, __) => CustomPaint(painter: _Compass(rot, qibla, aligned)),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(heading == null ? '—' : '${diff.abs().round()}°', style: SK.t(44, w: FontWeight.w200)),
        const SizedBox(height: 6),
        aligned
            ? LilacGlass(radius: 999, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text('إنت في اتجاه القبلة', style: SK.t(14, c: SK.pearl)))
            : Glass(radius: 999, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text(heading == null ? 'البوصلة مش متاحة على الجهاز ده' : (diff > 0 ? 'لِف ناحية اليمين' : 'لِف ناحية الشمال'), style: SK.t(14))),
        const SizedBox(height: 14),
        if ((accuracy ?? 0) > 30) Text('حرّك الموبايل على شكل 8 عشان البوصلة تتظبط', style: SK.t(12, c: SK.candle)),
        Text('ابعد الموبايل عن المغناطيس والمعادن', style: SK.t(12, c: SK.text3)),
      ]),
    );
  }
}

class _Compass extends CustomPainter {
  _Compass(this.rotDeg, this.qibla, this.aligned);
  final double rotDeg, qibla;
  final bool aligned;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2 - 22;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rotDeg * math.pi / 180);
    final tick = Paint()..color = SK.pearl;
    for (var i = 0; i < 72; i++) {
      final a = i * 5 * math.pi / 180;
      final big = i % 6 == 0;
      tick.color = SK.pearl.withValues(alpha: big ? 0.9 : 0.4);
      canvas.drawCircle(Offset(r * math.sin(a), -r * math.cos(a)), big ? 2 : 1, tick);
    }
    const labels = ['ش', 'ق', 'ج', 'غ'];
    for (var i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      final tp = TextPainter(text: TextSpan(text: labels[i], style: SK.t(12, c: SK.text2)), textDirection: TextDirection.rtl)..layout();
      tp.paint(canvas, Offset((r - 22) * math.sin(a) - tp.width / 2, -(r - 22) * math.cos(a) - tp.height / 2));
    }
    // kaaba marker at the qibla bearing
    final qa = qibla * math.pi / 180;
    final m = Offset((r + 4) * math.sin(qa), -(r + 4) * math.cos(qa));
    canvas.drawCircle(m, 13, Paint()..color = SK.candle);
    final k = Paint()
      ..color = SK.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRect(Rect.fromCenter(center: m, width: 10, height: 10), k);
    canvas.restore();
    // needle (fixed, phone direction)
    final needle = Path()
      ..moveTo(c.dx, c.dy - r + 26)
      ..lineTo(c.dx + 6, c.dy)
      ..lineTo(c.dx - 6, c.dy)
      ..close();
    canvas.drawPath(needle, Paint()..color = aligned ? SK.candle : SK.pearl.withValues(alpha: 0.85));
    canvas.drawCircle(c, 6, Paint()..color = SK.pearl);
  }

  @override
  bool shouldRepaint(_Compass o) => o.rotDeg != rotDeg || o.aligned != aligned;
}
