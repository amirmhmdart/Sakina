import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/theme.dart';
import 'package:sakina/widgets/ico.dart';

import 'notif_mock.dart';

/// Design preview of Sakina on the watch, v2: bigger type, the painted sky and glass on every page,
/// as on the phone. The real screens are Compose (android/wear) and get built to match this.
/// Each face is 230 dp, the size of a Galaxy Watch6 44 mm screen.
const _sky = 'android/wear/src/main/res/drawable-nodpi/sky_';
const _d = 230.0;

Widget _face(String label, Widget child, {String? sky, double dim = 0.3, bool system = false}) => Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: _d + 14,
        height: _d + 14,
        padding: const EdgeInsets.all(7),
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF26262C)),
        child: ClipOval(
          child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: system ? Colors.black : SK.bg),
            if (sky != null) Image.memory(File('$_sky$sky.jpg').readAsBytesSync(), fit: BoxFit.cover),
            if (sky != null) ColoredBox(color: SK.bg.withValues(alpha: dim)),
            child,
          ]),
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(width: _d + 40, child: Text(label, textAlign: TextAlign.center, style: SK.t(13.5, c: SK.text2, h: 1.4))),
    ]);

/// The phone's Glass, at watch scale.
Widget _glass(Widget child, {double r = 22, EdgeInsets p = const EdgeInsets.symmetric(horizontal: 14, vertical: 10), bool lit = false}) => Container(
      padding: p,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        border: Border.all(color: lit ? SK.lilac.withValues(alpha: 0.45) : Colors.white.withValues(alpha: 0.14)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: lit ? [SK.lilac.withValues(alpha: 0.28), SK.lilac.withValues(alpha: 0.12)] : [Colors.white.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0.05)],
        ),
      ),
      child: child,
    );

Widget _pill(String t, {bool on = false, double w = 130}) => Container(
      width: w,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? SK.candle : null,
        gradient: on ? null : LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0.06)]),
        borderRadius: BorderRadius.circular(20),
        border: on ? null : Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Text(t, style: SK.t(16, w: FontWeight.w600, c: on ? SK.ink : SK.pearl)),
    );

Widget _dots(int i) => Positioned(
      bottom: 9,
      left: 0,
      right: 0,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var k = 0; k < 5; k++)
            Container(width: k == i ? 7 : 5, height: k == i ? 7 : 5, margin: const EdgeInsets.symmetric(horizontal: 2.5), decoration: BoxDecoration(shape: BoxShape.circle, color: k == i ? SK.pearl : Colors.white30)),
        ]),
      ),
    );

Widget _splash() => Stack(alignment: Alignment.center, children: [
      Container(width: 160, height: 160, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [SK.candle.withValues(alpha: 0.35), SK.candle.withValues(alpha: 0)]))),
      Column(mainAxisSize: MainAxisSize.min, children: [
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [SK.pearl, SK.lilac]).createShader(r),
          child: Image.memory(File('assets/brand/logo.png').readAsBytesSync(), width: 150),
        ),
        const SizedBox(height: 6),
        Text('SAKINA', style: SK.t(11, w: FontWeight.w500, c: SK.lilac, ls: 5)),
      ]),
    ]);

Widget _home() => Stack(children: [
      Column(children: [
        const SizedBox(height: 26),
        Text('السبت ٢٨ نوفمبر', style: SK.t(14, c: SK.text2)),
        const SizedBox(height: 2),
        Text('العشاء', style: SK.t(20, c: SK.candle)),
        Text('6:17', style: SK.t(56, w: FontWeight.w200, h: 1.05)),
        _glass(Text('بعد ساعة و١٦ دقيقة', style: SK.t(15)), r: 18, p: const EdgeInsets.symmetric(horizontal: 14, vertical: 5)),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final d in [false, true, true, true, true])
            Container(width: 9, height: 9, margin: const EdgeInsets.symmetric(horizontal: 4), decoration: BoxDecoration(shape: BoxShape.circle, color: d ? SK.candle : Colors.white24, boxShadow: d ? [BoxShadow(color: SK.candle.withValues(alpha: 0.6), blurRadius: 6)] : null)),
        ]),
      ]),
      _dots(0),
    ]);

Widget _prayers() {
  final rows = [('الظهر', '11:43', true, false), ('العصر', '2:36', true, false), ('المغرب', '4:55', true, false), ('العشاء', '6:17', false, true)];
  return Stack(children: [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('صلوات النهارده', style: SK.t(15, c: SK.candle)),
        const SizedBox(height: 6),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2.5),
            child: _glass(
              Row(children: [
                Text(r.$1, style: SK.t(18, w: FontWeight.w600)),
                const Spacer(),
                Text(r.$2, style: SK.t(16, c: SK.text2)),
                const SizedBox(width: 10),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: r.$3 ? SK.candle : Colors.transparent, border: Border.all(color: r.$3 ? SK.candle : Colors.white38, width: 1.5)),
                  child: r.$3 ? const Center(child: Ico('check', size: 14, color: SK.ink)) : null,
                ),
              ]),
              r: 22,
              p: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              lit: r.$4,
            ),
          ),
      ]),
    ),
    _dots(1),
  ]);
}

Widget _tasbih() => Stack(alignment: Alignment.center, children: [
      SizedBox(width: _d - 12, height: _d - 12, child: CircularProgressIndicator(value: 21 / 33, strokeWidth: 6, strokeCap: StrokeCap.round, color: SK.candle, backgroundColor: Colors.white12)),
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text('سُبْحَانَ اللَّه', style: const TextStyle(fontFamily: SK.dhikr, fontSize: 23, color: SK.lilacSoft)),
        Text('21', style: SK.t(68, w: FontWeight.w200, h: 1.05)),
        Text('من 33 · المجموع 487', style: SK.t(14, c: SK.text2)),
        const SizedBox(height: 4),
        Text('من الأول', style: SK.t(14, c: SK.lilac)),
      ]),
      _dots(2),
    ]);

Widget _adhkar() => Stack(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('الأذكار', style: SK.t(16, c: SK.candle)),
          const SizedBox(height: 6),
          for (final (t, ic, lit) in [('أذكار الصباح', 'sun', true), ('أذكار المساء', 'moon', false), ('أذكار النوم', 'moon', false)])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: _glass(
                Row(children: [
                  Ico(ic, size: 18, color: lit ? SK.candle : SK.lilacSoft),
                  const SizedBox(width: 10),
                  Text(t, style: SK.t(18, w: FontWeight.w600)),
                  const Spacer(),
                  if (lit) Text('وقتها', style: SK.t(14, c: SK.candle)),
                ]),
                p: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                r: 24,
              ),
            ),
        ]),
      ),
      _dots(3),
    ]);

Widget _reader() => Stack(alignment: Alignment.center, children: [
      SizedBox(width: _d - 12, height: _d - 12, child: CircularProgressIndicator(value: 0, strokeWidth: 6, color: SK.candle, backgroundColor: Colors.white10)),
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 22, 28, 0),
        child: Column(children: [
          Text('أذكار الصباح · ٣ من ١٥', style: SK.t(14, c: SK.candle)),
          const SizedBox(height: 2),
          Text('أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ',
              textAlign: TextAlign.center, style: const TextStyle(fontFamily: SK.dhikr, fontSize: 19, height: 1.7, color: SK.pearl)),
          Text('رواه مسلم', style: SK.t(13, c: SK.text2)),
          Text('اضغط للي بعده', style: SK.t(15, c: SK.lilacSoft)),
        ]),
      ),
    ]);

Widget _qibla() => Stack(alignment: Alignment.center, children: [
      Container(width: _d - 26, height: _d - 26, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 1.5))),
      for (var i = 0; i < 36; i++)
        Transform.rotate(
          angle: i * 10 * 3.14159 / 180,
          child: SizedBox(width: _d - 26, height: _d - 26, child: Align(alignment: Alignment.topCenter, child: Container(width: 1.5, height: i % 9 == 0 ? 9 : 4, color: Colors.white.withValues(alpha: i % 9 == 0 ? 0.6 : 0.25)))),
        ),
      Positioned(top: 4, child: CustomPaint(size: const Size(16, 11), painter: _Tri())),
      Positioned(
        top: 22,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(shape: BoxShape.circle, color: SK.candle.withValues(alpha: 0.22), boxShadow: [BoxShadow(color: SK.candle.withValues(alpha: 0.55), blurRadius: 18)]),
          child: Center(
            child: SizedBox(
              width: 18,
              height: 20,
              child: Stack(children: [
                Container(color: const Color(0xFF15101A)),
                Positioned(top: 4.8, left: 0, right: 0, child: Container(height: 2.8, color: SK.candle)),
                Positioned(bottom: 0, left: 6.8, child: Container(width: 4.4, height: 9, color: SK.candle.withValues(alpha: 0.7))),
              ]),
            ),
          ),
        ),
      ),
      Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 20),
        Text('2°', style: SK.t(48, w: FontWeight.w200, h: 1.1)),
        Text('إنت في اتجاه القبلة', style: SK.t(16, c: SK.candle)),
        Text('136° · 1287 كم', style: SK.t(14, c: SK.text2)),
      ]),
      _dots(4),
    ]);

class _Tri extends CustomPainter {
  @override
  void paint(Canvas c, Size s) => c.drawPath(Path()..moveTo(0, 0)..lineTo(s.width, 0)..lineTo(s.width / 2, s.height)..close(), Paint()..color = SK.candle);
  @override
  bool shouldRepaint(_) => false;
}

Widget _adhan() => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Text('حان الآن موعد', style: SK.t(15, c: SK.candle)),
      Text('أذان العشاء', style: SK.t(28, w: FontWeight.w300, h: 1.3)),
      Text('6:17 م', style: SK.t(15, c: SK.text2)),
      const SizedBox(height: 10),
      _pill('صلّيت', on: true),
      const SizedBox(height: 6),
      _pill('إيقاف'),
      const SizedBox(height: 20),
    ]);

/// What the phone's adhkar reminder looks like when the watch mirrors it: Samsung draws it (black,
/// system font); Sakina controls the text, the icon and the buttons.
Widget _bridged() => Padding(
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 0),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(width: 18, height: 18, decoration: const BoxDecoration(shape: BoxShape.circle, color: SK.candle), child: const Center(child: Ico('sun', size: 11, color: SK.ink))),
          const SizedBox(width: 6),
          Text('سكينة', style: SK.t(12.5, c: Colors.white70)),
        ]),
        const SizedBox(height: 4),
        Text('أذكار الصباح', style: SK.t(17, w: FontWeight.w600)),
        const SizedBox(height: 4),
        Text('اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ ۚ لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ…', textAlign: TextAlign.center, style: SK.t(14, c: Colors.white, h: 1.5)),
        const SizedBox(height: 8),
        Container(
          width: 150,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0xFF2E2E34), borderRadius: BorderRadius.circular(19)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [Text('قريت', style: SK.t(15, w: FontWeight.w600)), const SizedBox(width: 6), const Ico('check', size: 15)]),
        ),
      ]),
    );

Widget _tile() => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Text('سكينة', style: SK.t(13, c: SK.lilac)),
      const SizedBox(height: 2),
      Text('العشاء  6:17', style: SK.t(21, w: FontWeight.w500)),
      Text('1:16', style: SK.t(48, w: FontWeight.w200, c: SK.candle, h: 1.1)),
      Text('الفجر بكرة 4:58', style: SK.t(15, c: SK.text2)),
      const SizedBox(height: 8),
      _glass(Text('صلّيت ٤ من ٥', style: SK.t(14)), r: 16, p: const EdgeInsets.symmetric(horizontal: 14, vertical: 5)),
    ]);

Widget _complication() => Stack(alignment: Alignment.center, children: [
      Positioned(top: 52, child: Text('5:01', style: SK.t(54, w: FontWeight.w300))),
      Positioned(
        bottom: 24,
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08), border: Border.all(color: SK.candle, width: 3)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('العشاء', style: SK.t(12)),
            Text('6:17', style: SK.t(15, w: FontWeight.w600)),
          ]),
        ),
      ),
    ]);

void main() {
  testWidgets('watch preview', (tester) async {
    tester.view.physicalSize = const Size(1000, 1340) * 2;
    tester.view.devicePixelRatio = 2;
    await tester.runAsync(() async {
      final l = FontLoader('Plex');
      for (final f in ['ExtraLight', 'Light', 'Regular', 'Medium', 'SemiBold']) {
        l.addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-$f.ttf'));
      }
      await l.load();
      final u = FontLoader('UthmanTN')..addFont(rootBundle.load('assets/fonts/UthmanTN1-Ver10.otf'));
      await u.load();
    });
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
              Text('سكينة على الساعة · بعد النقد والتصليح', style: SK.t(24, w: FontWeight.w300)),
              Text('أصغر خط ١٤، مود ليل واحد في كل الصفحات، صفوف أكبر للصباع، قراءة الذكر بحلقة عدّ زي التسبيح، وكعبة أوضح. مقاس Galaxy Watch6 الحقيقي.', style: SK.t(13, c: SK.text3)),
              const SizedBox(height: 22),
              Wrap(spacing: 26, runSpacing: 26, alignment: WrapAlignment.center, children: [
                _face('٠ · افتتاحية: اللوجو بيظهر بنور هادي (ثانية واحدة)', _splash(), sky: 'isha', dim: 0.45),
                _face('١ · الصلاة الجاية', _home(), sky: 'isha', dim: 0.2),
                _face('٢ · صلوات النهارده («صلّيت»)', _prayers(), sky: 'isha', dim: 0.62),
                _face('٣ · التسبيح (اضغط أو لِف الإطار)', _tasbih(), sky: 'isha', dim: 0.72),
                _face('٤ · الأذكار', _adhkar(), sky: 'isha', dim: 0.62),
                _face('٥ · قراءة الذكر (اضغط يعدّ · لِف الإطار للنص الطويل)', _reader(), sky: 'fajr', dim: 0.8),
                _face('٦ · القبلة', _qibla(), sky: 'isha', dim: 0.5),
                _face('٧ · الأذان على الساعة (من سكينة)', _adhan(), sky: 'isha', dim: 0.3),
                _face('٨ · تذكير الأذكار من الموبايل\n(Samsung بترسمه بالأسود، إحنا بنتحكم في النص والزرار)', _bridged(), system: true),
                _face('٩ · التايل (اسحب من وش الساعة)', _tile(), sky: 'isha', dim: 0.55),
                _face('١٠ · على وش الساعة (Complication)', _complication(), system: true),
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
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/x_watch.png'));
  });

  testWidgets('watch notifications', (tester) async {
    tester.view.physicalSize = const Size(860, 1300) * 2;
    tester.view.devicePixelRatio = 2;
    await tester.runAsync(() async {
      final l = FontLoader('Plex');
      for (final f in ['ExtraLight', 'Light', 'Regular', 'Medium', 'SemiBold']) {
        l.addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-$f.ttf'));
      }
      await l.load();
    });
    await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: SK.theme(), home: const Directionality(textDirection: TextDirection.rtl, child: WatchNotifMock())));
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/x_watch_notify.png'));
  });
}
