import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/theme.dart';

/// «يوم مع سكينة»: the README's slides, one per prayer, rendered at 2x (3200×1800).
/// Photos: docs/day/raw/v4_*.png (GPT Image, prompts in docs/day/raw/prompts and PROMPT_LOG.md),
/// each with a Galaxy S26 Ultra or Galaxy Watch9 whose screen is black. The real screens are laid on
/// those screens in perspective (corners found with tool/screen_quad.py), then lit like the photo.
/// Run: flutter test test/day_slides_test.dart --update-goldens  →  docs/day/*.png
const _w = 1600.0, _h = 900.0;

/// Where a photo sits on the slide: full width, centred (photos are 1536×1024 or 3072×2048).
class _Photo {
  const _Photo(this.file, {this.srcW = 1536, this.dy = 0});
  final String file;
  final double srcW;
  final double dy; // extra vertical shift, in slide pixels
  double get s => _w / srcW;
  double get top => -(srcW * 2 / 3 * s - _h) / 2 + dy;
  Offset map(Offset p) => Offset(p.dx * s, p.dy * s + top);
}

Widget _img(String path, {BoxFit fit = BoxFit.cover}) => Image.memory(File(path).readAsBytesSync(), fit: fit, filterQuality: FilterQuality.high);

Widget _photo(_Photo p) => Positioned(left: 0, top: p.top, width: _w, height: _w * 2 / 3, child: _img(p.file));

/// The projective map from a w×h box onto a quad (tl, tr, br, bl), as a Matrix4.
Matrix4 _homography(double w, double h, List<Offset> q) {
  final x0 = q[0].dx, y0 = q[0].dy, x1 = q[1].dx, y1 = q[1].dy, x2 = q[2].dx, y2 = q[2].dy, x3 = q[3].dx, y3 = q[3].dy;
  final dx1 = x1 - x2, dx2 = x3 - x2, dx3 = x0 - x1 + x2 - x3;
  final dy1 = y1 - y2, dy2 = y3 - y2, dy3 = y0 - y1 + y2 - y3;
  final den = dx1 * dy2 - dx2 * dy1;
  final g = (dx3 * dy2 - dx2 * dy3) / den, hh = (dx1 * dy3 - dx3 * dy1) / den;
  final a = x1 - x0 + g * x1, b = x3 - x0 + hh * x3, c = x0;
  final d = y1 - y0 + g * y1, e = y3 - y0 + hh * y3, f = y0;
  return Matrix4.identity()
    ..setEntry(0, 0, a / w)
    ..setEntry(0, 1, b / h)
    ..setEntry(0, 3, c)
    ..setEntry(1, 0, d / w)
    ..setEntry(1, 1, e / h)
    ..setEntry(1, 3, f)
    ..setEntry(3, 0, g / w)
    ..setEntry(3, 1, hh / h)
    ..setEntry(3, 3, 1);
}

/// A real screenshot as a lit screen: a touch dimmer than a lamp-lit room would let it glow,
/// a faint glass sheen, and the room's own light ([light]) falling across it.
Widget _lit(Widget shot, {required double radius, double dim = 0.1, Widget? light}) => ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(fit: StackFit.expand, children: [
        shot,
        ColoredBox(color: Colors.black.withValues(alpha: dim)),
        if (light != null) light,
        // glass: a soft diagonal sheen
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white.withValues(alpha: 0.07), Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.03)], stops: const [0, 0.45, 1]),
          ),
        ),
      ]),
    );

/// A phone screen on the quad [q] (slide coordinates).
Widget _phoneOn(List<Offset> q, String shot, {double dim = 0.1, Widget? light}) {
  const w = 600.0, h = 1332.0; // the screenshots' size
  return Positioned(
    left: 0,
    top: 0,
    child: Transform(
      transform: _homography(w, h, q),
      child: SizedBox(width: w, height: h, child: _lit(_img('docs/phone/$shot.jpg'), radius: 46, dim: dim, light: light)),
    ),
  );
}

/// A round watch screen on the ellipse (centre, width, height, angle in degrees).
Widget _watchOn(Offset c, double ew, double eh, double angle, Widget screen, {double dim = 0.08}) => Positioned(
      left: c.dx - ew / 2,
      top: c.dy - eh / 2,
      width: ew,
      height: eh,
      child: Transform.rotate(
        angle: angle * math.pi / 180,
        child: ClipOval(child: FittedBox(fit: BoxFit.fill, child: SizedBox(width: 230, height: 230, child: _lit(screen, radius: 115, dim: dim)))),
      ),
    );

/// Hard sun through blinds, laid over a screen in the screen's own coordinates.
Widget _stripes({required double angle, required double period, double strength = 0.55}) => Transform.rotate(
      angle: angle * math.pi / 180,
      child: OverflowBox(
        maxWidth: 4000,
        maxHeight: 4000,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment(0, -1 + 2 * period / 4000),
              tileMode: TileMode.repeated,
              colors: [Colors.black.withValues(alpha: strength), Colors.black.withValues(alpha: strength), Colors.transparent, Colors.transparent],
              stops: const [0, 0.48, 0.56, 1],
            ),
          ),
          child: const SizedBox(width: 4000, height: 4000),
        ),
      ),
    );

/// A light veil on the empty side, so the words read; the photos leave that side empty already.
Widget _veil({required bool right, double strength = 0.55}) => Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: right ? Alignment.centerRight : Alignment.centerLeft,
            end: right ? Alignment.centerLeft : Alignment.centerRight,
            colors: [const Color(0xFF120A1C).withValues(alpha: strength), const Color(0x00120A1C)],
            stops: const [0, 0.55],
          ),
        ),
      ),
    );

/// The words: the prayer, a headline, one paragraph, and where we are in the day.
Widget _words(int n, String prayer, String time, String head, String body, {bool right = true, double width = 560, double? top}) => Positioned(
      right: right ? 96 : null,
      left: right ? null : 96,
      top: top ?? 0,
      bottom: top == null ? 0 : null,
      width: width,
      child: Column(mainAxisAlignment: top == null ? MainAxisAlignment.center : MainAxisAlignment.start, mainAxisSize: top == null ? MainAxisSize.max : MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, color: SK.candle, boxShadow: [BoxShadow(color: SK.candle.withValues(alpha: 0.7), blurRadius: 10)])),
          const SizedBox(width: 12),
          Text(prayer, style: SK.t(24, c: SK.candle)),
          const SizedBox(width: 12),
          Text(time, style: SK.t(20, c: SK.text3)),
        ]),
        const SizedBox(height: 16),
        Text(head, style: SK.t(52, w: FontWeight.w300, h: 1.3)),
        const SizedBox(height: 18),
        Text(body, style: SK.t(21, c: SK.text2, h: 1.7)),
        const SizedBox(height: 28),
        Row(children: [
          Text('يوم مع سكينة', style: SK.t(15, c: SK.text3)),
          const SizedBox(width: 12),
          for (var i = 1; i <= 5; i++)
            Container(width: i == n ? 22 : 6, height: 6, margin: const EdgeInsets.only(left: 6), decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: i == n ? SK.candle : Colors.white24)),
        ]),
      ]),
    );

/// The watch's fajr adhan, as built (Alerts.kt · AdhanScreen).
Widget _fajrAdhan() => Stack(fit: StackFit.expand, alignment: Alignment.center, children: [
      _img('android/wear/src/main/res/drawable-nodpi/sky_fajr.jpg'),
      ColoredBox(color: SK.bg.withValues(alpha: 0.35)),
      Center(child: Container(width: 196, height: 196, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: SK.candle.withValues(alpha: 0.14))))),
      Center(child: Container(width: 160, height: 160, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: SK.candle.withValues(alpha: 0.2))))),
      Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const SizedBox(height: 6),
        Text('حان الآن موعد', style: SK.t(14, c: SK.candle)),
        Text('أذان الفجر', style: SK.t(30, w: FontWeight.w300, h: 1.25)),
        Text('الصلاة خيرٌ من النوم', style: SK.t(15, c: SK.text2, h: 1.3)),
        const SizedBox(height: 10),
        Container(width: 128, height: 38, alignment: Alignment.center, decoration: BoxDecoration(color: SK.candle, borderRadius: BorderRadius.circular(19)), child: Text('صلّيت', style: SK.t(15.5, w: FontWeight.w600, c: SK.ink))),
        const SizedBox(height: 6),
        Container(
          width: 128,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(19), color: Colors.white.withValues(alpha: 0.1), border: Border.all(color: Colors.white.withValues(alpha: 0.16))),
          child: Text('إيقاف', style: SK.t(15.5, w: FontWeight.w600)),
        ),
      ]),
    ]);

Widget _slide(List<Widget> layers) => SizedBox(width: _w, height: _h, child: ClipRect(child: Stack(clipBehavior: Clip.hardEdge, children: layers)));

List<Offset> _quad(_Photo p, List<double> xy) => [for (var i = 0; i < 8; i += 2) p.map(Offset(xy[i], xy[i + 1]))];

// ---- the photos with their screens already laid on (tool/day_composite.py) ----
const fajr = _Photo('docs/day/raw/comp_fajr.png', srcW: 3072);
const dhuhr = _Photo('docs/day/raw/comp_dhuhr.png', srcW: 3072);
const asr = _Photo('docs/day/raw/comp_asr.png', srcW: 3072, dy: -60);
const maghrib = _Photo('docs/day/raw/comp_maghrib.png', srcW: 3072, dy: 64);
const isha = _Photo('docs/day/raw/comp_isha.png', srcW: 3072, dy: -40);

final slides = <String, Widget Function()>{
  '1_fajr': () => _slide([
        _photo(fajr),
        _veil(right: true),
        _words(1, 'الفجر', '4:57 ص', 'الأذان على إيدك،\nحتى لو الموبايل بعيد.', 'الساعة بتحسب المواقيت لوحدها،\nوبتنبّهك بنبضة على إيقاع «الله أكبر».\nتحسّها من غير ما تبص.', width: 520, top: 70),
      ]),
  '2_dhuhr': () => _slide([
        _photo(dhuhr),
        _veil(right: true),
        _words(2, 'الظهر', '11:46 ص', 'وقت الصلاة،\nالموبايل بيسكت لوحده.', 'وبيرجع زي ما كان أول ما الصلاة تخلص.\nوالصلاة الجاية دايمًا قدامك، في الأبلكيشن\nوفي 10 ويدجتس على الشاشة الرئيسية.'),
      ]),
  '3_asr': () => _slide([
        _photo(asr),
        _veil(right: true),
        _words(3, 'العصر', '2:37 م', 'مصحف المدينة،\nصفحة ورا صفحة.', '604 صفحة بخط مجمع الملك فهد، تقلّبها زي الورقي.\nوختمة بتحسب وِردك من قرايتك، وبتفتكر\nإنت وقفت عند أنهي آية.'),
      ]),
  '4_maghrib': () => _slide([
        _photo(maghrib),
        _veil(right: false, strength: 0.35),
        _words(4, 'المغرب', '4:58 م', 'الأذكار،\nوكل ذكر جنبه مصدره.', 'من حصن المسلم والقرآن، ومفيش ذكر\nمن غير مصدر. والعداد تحت صباعك،\nعلى الموبايل وعلى الساعة.', right: false, width: 520),
      ]),
  '5_isha': () => _slide([
        _photo(isha),
        _veil(right: true),
        _words(5, 'العشاء', '6:19 م', 'آخر اليوم،\nآية بآية لحد ما تنام.', 'تلاوة بأكتر من قارئ، بسرعة وتكرار،\nومؤقّت نوم بيقفل لوحده. وبكرة يرجّعك\nللآية اللي وقفت عندها بالظبط.'),
      ]),
  '6_free': () => _slide([
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(center: Alignment(0, 1.25), radius: 1.1, colors: [Color(0xFFB4532E), Color(0xFF5A1F3E), Color(0xFF1E0F2C), Color(0xFF0E0816)], stops: [0, 0.32, 0.62, 1]),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 210,
          child: Column(children: [
            ColorFiltered(colorFilter: const ColorFilter.mode(Color(0xFFF5F1FA), BlendMode.srcIn), child: SizedBox(width: 300, child: _img('assets/brand/logo.png', fit: BoxFit.contain))),
            const SizedBox(height: 44),
            Text('مجاني. من غير إعلانات. من غير تتبّع.', style: SK.t(52, w: FontWeight.w300)),
            const SizedBox(height: 18),
            Text('سكينة للموبايل وللساعة. المواقيت بتتحسب على جهازك، وموقعك مبيخرجش منه.', style: SK.t(22, c: SK.text2)),
            const SizedBox(height: 40),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final t in ['أندرويد 8 وأحدث', 'Wear OS 3 وأحدث', 'نسخة 1.0.5', 'كود مفتوح GPL-3.0'])
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), color: Colors.white.withValues(alpha: 0.08), border: Border.all(color: Colors.white.withValues(alpha: 0.18))),
                  child: Text(t, style: SK.t(18, c: SK.pearl)),
                ),
            ]),
          ]),
        ),
      ]),
};

void main() {
  for (final e in slides.entries) {
    testWidgets('slide ${e.key}', (tester) async {
      // 2x: crisp type and screens on retina screens
      tester.view.physicalSize = const Size(_w * 2, _h * 2);
      tester.view.devicePixelRatio = 2;
      await tester.runAsync(() async {
        final l = FontLoader('Plex');
        for (final f in ['ExtraLight', 'Light', 'Regular', 'Medium', 'SemiBold']) {
          l.addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-$f.ttf'));
        }
        await l.load();
      });
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: SK.theme(),
        home: Directionality(textDirection: TextDirection.rtl, child: Material(color: SK.bg, child: e.value())),
      ));
      await tester.runAsync(() async {
        for (final el in find.byType(Image).evaluate()) {
          await precacheImage((el.widget as Image).image, el);
        }
      });
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('../docs/day/${e.key == '6_free' ? '0_sakina' : e.key}.png'));
    });
  }
}
