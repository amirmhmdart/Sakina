import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/theme.dart';

/// Design preview of Sakina's watch face (Watch Face Format on Galaxy Watch6, 230 dp round).
/// Two directions, each across the five prayers, plus the always-on (ambient) look.
const _sky = 'android/wear/src/main/res/drawable-nodpi/sky_';
const _d = 230.0;

class _P {
  final String key, name, at, clock, left;
  final double progress;
  const _P(this.key, this.name, this.at, this.clock, this.left, this.progress);
}

const _prayers = [
  _P('fajr', 'الفجر', '4:57', '4:21', 'بعد 36 دقيقة', 0.93),
  _P('dhuhr', 'الظهر', '11:46', '9:12', 'بعد 2 س و34 د', 0.46),
  _P('asr', 'العصر', '2:37', '2:05', 'بعد 32 دقيقة', 0.82),
  _P('maghrib', 'المغرب', '4:58', '4:17', 'بعد 41 دقيقة', 0.71),
  _P('isha', 'العشاء', '6:19', '6:11', 'بعد 8 دقيقة', 0.94),
];

/// The bezel ring: from the last prayer to the coming one, filling in candle gold.
class _Ring extends CustomPainter {
  final double v;
  final bool ambient;
  _Ring(this.v, {this.ambient = false});
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromLTWH(7, 7, s.width - 14, s.height - 14);
    c.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: ambient ? 0.10 : 0.12));
    // counter-clockwise from 12, the way Arabic reads
    final sweep = -math.pi * 2 * v;
    c.drawArc(r, -math.pi / 2, sweep, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ambient ? 2 : 3
      ..strokeCap = StrokeCap.round
      ..color = ambient ? SK.candle.withValues(alpha: 0.55) : SK.candle);
    if (!ambient) {
      final a = -math.pi / 2 + sweep;
      final o = Offset(s.width / 2 + math.cos(a) * r.width / 2, s.height / 2 + math.sin(a) * r.height / 2);
      c.drawCircle(o, 9, Paint()..color = SK.candle.withValues(alpha: 0.25)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      c.drawCircle(o, 4, Paint()..color = SK.candle);
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

Widget _round(String label, Widget child, {String? sky, bool ambient = false}) => Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: _d + 14,
        height: _d + 14,
        padding: const EdgeInsets.all(7),
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF26262C)),
        child: ClipOval(
          child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: ambient ? Colors.black : SK.bg),
            if (sky != null && !ambient) Image.memory(File('$_sky$sky.jpg').readAsBytesSync(), fit: BoxFit.cover),
            if (sky != null && !ambient)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
                    SK.bg.withValues(alpha: 0.5),
                    SK.bg.withValues(alpha: 0.1),
                    SK.bg.withValues(alpha: 0.45),
                  ]),
                ),
              ),
            child,
          ]),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(width: _d + 20, child: Text(label, textAlign: TextAlign.center, style: SK.t(13, c: SK.text2, h: 1.4))),
    ]);

/// A · «الساعة أولًا»: the hour is the hero, the adhan sits under it like a caption.
Widget _a(_P p, {bool ambient = false}) => Stack(children: [
      Positioned.fill(child: CustomPaint(painter: _Ring(p.progress, ambient: ambient))),
      Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 6),
          Text(p.clock, style: SK.t(64, w: ambient ? FontWeight.w200 : FontWeight.w200, h: 1.0, c: ambient ? SK.pearl.withValues(alpha: 0.8) : SK.pearl)),
          const SizedBox(height: 8),
          Text('أذان ${p.name}', style: SK.t(21, w: FontWeight.w600, c: ambient ? SK.candle.withValues(alpha: 0.75) : SK.candle, h: 1.2)),
          Text('${p.left} · ${p.at}', style: SK.t(14, c: ambient ? SK.text3 : SK.text2, h: 1.3)),
        ]),
      ),
    ]);

/// B · «الأذان أولًا»: the words are the face; the hour is small on top.
Widget _b(_P p, {bool ambient = false}) => Stack(children: [
      Positioned.fill(child: CustomPaint(painter: _Ring(p.progress, ambient: ambient))),
      Positioned(top: 34, left: 0, right: 0, child: Center(child: Text(p.clock, style: SK.t(22, w: FontWeight.w300, c: ambient ? SK.text2 : SK.pearl)))),
      Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 14),
          Text('أذان', style: SK.t(17, w: FontWeight.w300, c: ambient ? SK.text3 : SK.text2, h: 1.0)),
          Text(p.name, style: SK.t(44, w: FontWeight.w300, c: ambient ? SK.candle.withValues(alpha: 0.8) : SK.candle, h: 1.15)),
        ]),
      ),
      Positioned(
        bottom: 36,
        left: 0,
        right: 0,
        child: Center(
          child: ambient
              ? Text('${p.left} · ${p.at}', style: SK.t(14, c: SK.text3))
              : Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.13), Colors.white.withValues(alpha: 0.05)]),
                  ),
                  child: Text('${p.left} · ${p.at}', style: SK.t(14)),
                ),
        ),
      ),
    ]);

Widget _row(String title, String note, List<Widget> faces) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: SK.t(22, w: FontWeight.w400, c: SK.candle)),
      Text(note, style: SK.t(13, c: SK.text3)),
      const SizedBox(height: 14),
      Wrap(spacing: 18, runSpacing: 18, alignment: WrapAlignment.center, children: faces),
      const SizedBox(height: 30),
    ]);

void main() {
  testWidgets('watch face preview', (tester) async {
    tester.view.physicalSize = const Size(1720, 1260) * 2;
    tester.view.devicePixelRatio = 2;
    await tester.runAsync(() async {
      final l = FontLoader('Plex');
      for (final f in ['ExtraLight', 'Light', 'Regular', 'Medium', 'SemiBold']) {
        l.addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-$f.ttf'));
      }
      await l.load();
    });
    final m = _prayers[3];
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: SK.theme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF0B0612),
          body: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('وش ساعة سكينة · اتجاهين', style: SK.t(26, w: FontWeight.w300)),
              Text('الحلقة الدهبي حوالين الإطار بتتملى من الصلاة اللي فاتت لحد الأذان الجاي، والسما بتتغير مع كل صلاة. مقاس Galaxy Watch6 الحقيقي.', style: SK.t(13, c: SK.text3)),
              const SizedBox(height: 22),
              _row('أ · الساعة الأول', 'الوقت هو البطل، والأذان تحته زي التعليق.', [for (final p in _prayers) _round(p.name, _a(p), sky: p.key)]),
              _row('ب · الأذان الأول', 'اسم الصلاة هو الوش نفسه، والساعة صغيرة فوق.', [for (final p in _prayers) _round(p.name, _b(p), sky: p.key)]),
              _row('الشاشة الدايمة (Always-on)', 'أسود، خط أخف، من غير سما ولا نور، عشان البطارية.', [
                _round('أ · دايمة', _a(m, ambient: true), ambient: true),
                _round('ب · دايمة', _b(m, ambient: true), ambient: true),
              ]),
            ]),
          ),
        ),
      ),
    ));
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/x_watchface.png'));
  });
}
