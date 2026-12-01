import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/theme.dart';
import 'package:sakina/widgets/ico.dart';

/// The README cover (1920×1080): direction «B duo» from the private marketing folder (cover_v5_test.dart),
/// with no version number on it. The plate (docs/day/raw/cover_plate.png, not in git) already has the
/// real screens keyed in. Run: flutter test test/cover_test.dart --update-goldens  →  docs/cover.png
Future<void> _fonts() async {
  Future<void> f(String fam, List<String> files) async {
    final l = FontLoader(fam);
    for (final p in files) {
      l.addFont(rootBundle.load('assets/fonts/$p'));
    }
    await l.load();
  }

  await f('Plex', ['IBMPlexSansArabic-ExtraLight.ttf', 'IBMPlexSansArabic-Light.ttf', 'IBMPlexSansArabic-Regular.ttf', 'IBMPlexSansArabic-Medium.ttf', 'IBMPlexSansArabic-SemiBold.ttf']);
}

/// Liquid glass: a clear, strongly blurred pane with a bright top edge, turned in 3D to sit
/// in the same plane as the phone's screen.
class _Glass extends StatelessWidget {
  _Glass({required this.width, required this.child, this.turn = 0, this.accent = const Color(0xFFC9B6FF)});
  final double width, turn;
  final Color accent;
  final Widget child;
  @override
  Widget build(BuildContext context) => Transform(
        alignment: Alignment.centerLeft,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0011)
          ..rotateY(turn),
        child: Container(
          width: width,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: [
            BoxShadow(color: accent.withValues(alpha: 0.10), blurRadius: 40),
          ]),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.16), Colors.white.withValues(alpha: 0.05), const Color(0x22120A1C)]),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.20), width: 0.8),
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: LinearGradient(begin: Alignment.topLeft, end: const Alignment(0.2, -0.2), colors: [Colors.white.withValues(alpha: 0.10), Colors.white.withValues(alpha: 0)]),
                ),
                child: child,
              ),
            ),
          ),
        ),
      );
}

Widget _title(String t, String icon, Color c) => Row(children: [
      Ico(icon, size: 13, color: c),
      const SizedBox(width: 6),
      Text(t, style: SK.t(11.5, w: FontWeight.w500, c: SK.text2)),
    ]);

/// Google Play mark (the four-colour triangle), drawn as vectors.
class _PlayMark extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final o = Offset(w * 0.08, 0);
    Path tri(List<Offset> pts) => Path()..addPolygon(pts.map((p) => p + o).toList(), true);
    final top = Offset(0, 0), bottom = Offset(0, h), mid = Offset(w * 0.5, h * 0.5), tip = Offset(w * 0.9, h * 0.5);
    final upper = Offset(w * 0.66, h * 0.31), lower = Offset(w * 0.66, h * 0.69);
    c.drawPath(tri([top, mid, bottom]), Paint()..color = const Color(0xFF00A0FF));
    c.drawPath(tri([top, upper, mid]), Paint()..color = const Color(0xFF00D46A));
    c.drawPath(tri([bottom, mid, lower]), Paint()..color = const Color(0xFFFF3A44));
    c.drawPath(tri([upper, tip, lower, mid]), Paint()..color = const Color(0xFFFFC107));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

Widget _chip(String t, {Color? c, bool ltr = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: (c ?? Colors.white).withValues(alpha: c == null ? 0.05 : 0.14), border: Border.all(color: (c ?? Colors.white).withValues(alpha: c == null ? 0.18 : 0.5))),
      child: Text(t, textDirection: ltr ? TextDirection.ltr : null, style: SK.t(10.5, w: FontWeight.w500, c: c ?? SK.text2)),
    );

Widget _logo(Uint8List logo, double w) => ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [SK.pearl, SK.lilac]).createShader(r),
      child: Image.memory(logo, width: w, filterQuality: FilterQuality.high),
    );

Widget _badges() => Row(children: [
      Container(
        height: 40,
        padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
        decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white.withValues(alpha: 0.3))),
        child: Row(children: [
          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('قريبًا على', style: SK.t(9, c: SK.text2, h: 1.1)),
            Text('Google Play', textDirection: TextDirection.ltr, style: SK.t(14.5, w: FontWeight.w500, h: 1.15)),
          ]),
          const SizedBox(width: 8),
          SizedBox(width: 20, height: 22, child: CustomPaint(painter: _PlayMark())),
        ]),
      ),
      const SizedBox(width: 8),
      Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), color: SK.candle.withValues(alpha: 0.08), border: Border.all(color: SK.candle.withValues(alpha: 0.45))),
        child: Row(children: [
          Container(width: 6, height: 6, decoration: const BoxDecoration(shape: BoxShape.circle, color: SK.candle)),
          const SizedBox(width: 7),
          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('متاح دلوقتي', style: SK.t(9, c: SK.candle, h: 1.1)),
            Text('على GitHub', style: SK.t(12, w: FontWeight.w500, h: 1.2)),
          ]),
        ]),
      ),
    ]);

/// The copy column (logo, chips, headline, one line, badges).
Widget _copy(Uint8List logo, {double logoW = 112, String? body, Widget? extra, double head = 24}) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      _logo(logo, logoW),
      const SizedBox(height: 14),
      Row(children: [_chip('مجاني', c: const Color(0xFF6EE7A8)), const SizedBox(width: 6), _chip('للموبايل والساعة')]),
      const SizedBox(height: 22),
      Text('الصلاة والقرآن والأذكار،', style: SK.t(head, w: FontWeight.w300, h: 1.4)),
      Text('من غير دوشة.', style: SK.t(head, w: FontWeight.w400, c: SK.lilacSoft, h: 1.4)),
      if (body != null) ...[const SizedBox(height: 12), Text(body, style: SK.t(12.5, c: SK.text2, h: 1.75))],
      if (extra != null) ...[const SizedBox(height: 16), extra],
      const SizedBox(height: 26),
      _badges(),
    ]);

Future<void> _shoot(WidgetTester tester, String plate, String out, Widget Function(Uint8List logo) over) async {
  tester.view.physicalSize = const Size(3840, 2160);
  tester.view.devicePixelRatio = 4;
  await tester.runAsync(_fonts);
  final bg = File('docs/day/raw/$plate').readAsBytesSync();
  final logo = File('assets/brand/logo.png').readAsBytesSync();
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: SK.theme(),
    home: Material(
      color: SK.bg,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Stack(children: [
          Positioned.fill(child: Image.memory(bg, fit: BoxFit.fill, filterQuality: FilterQuality.high)),
          over(logo),
        ]),
      ),
    ),
  ));
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pump();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('../docs/$out'));
}

const _body = 'مواقيت بالدقيقة بتتحسب على جهازك،\nومصحف المدينة صفحة صفحة، وأذكار كل يوم.';

/// A small watch glyph (band, case, face): the same one the old cover used.
Widget _watchGlyph() => SizedBox(
      width: 20,
      height: 26,
      child: Stack(alignment: Alignment.center, children: [
        Container(width: 9, height: 26, decoration: BoxDecoration(color: SK.lilac.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(3))),
        Container(width: 19, height: 19, decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), color: SK.bg, border: Border.all(color: SK.lilac, width: 1.5))),
        Container(width: 5, height: 5, decoration: const BoxDecoration(shape: BoxShape.circle, color: SK.candle)),
      ]),
    );

/// One promise: an icon, a short bold lead, the rest in a lighter voice.
Widget _proof(Widget icon, String lead, String rest) => Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(children: [
        SizedBox(width: 22, child: Center(child: icon)),
        const SizedBox(width: 9),
        Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: lead, style: SK.t(12.5, w: FontWeight.w600, c: SK.lilacSoft)), TextSpan(text: rest, style: SK.t(12.5, c: SK.text2))]))),
      ]),
    );

void main() {
  testWidgets('cover', (tester) => _shoot(tester, 'cover_plate.png', 'cover.png', (logo) {
        return Stack(children: [
          Positioned(
            right: 84,
            top: 0,
            bottom: 0,
            width: 318,
            child: Center(
              child: _copy(logo,
                  body: _body,
                  extra: Column(children: [
                    _proof(_watchGlyph(), 'على ساعتك: ', 'الأذان في وقته، والموبايل بعيد'),
                    _proof(Ico('shield', size: 17, color: SK.lilac), 'بمصادرها: ', 'مفيش ذكر من غير مصدر'),
                    _proof(Ico('lock', size: 16, color: SK.lilac), 'ليك لوحدك: ', 'من غير إعلانات ولا تتبّع'),
                  ])),
            ),
          ),
        ]);
      }));
}
