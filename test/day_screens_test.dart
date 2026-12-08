import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/theme.dart';

/// The watch's fajr adhan (Alerts.kt · AdhanScreen) as a 690 px image, laid on the watch in
/// docs/day/raw/v4_fajr.png by tool/day_composite.py.
Widget _img(String path) => Image.memory(File(path).readAsBytesSync(), fit: BoxFit.cover);

void main() {
  Future<void> shoot(WidgetTester tester, String sky, String name, String line, String out) async {
    tester.view.physicalSize = const Size(690, 690);
    tester.view.devicePixelRatio = 3;
    await tester.runAsync(() async {
      final l = FontLoader('Plex');
      for (final f in ['ExtraLight', 'Light', 'Regular', 'Medium', 'SemiBold']) {
        l.addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-$f.ttf'));
      }
      await l.load();
    });
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Material(color: SK.bg, child: Stack(fit: StackFit.expand, children: [
          _img('android/wear/src/main/res/drawable-nodpi/sky_$sky.jpg'),
          ColoredBox(color: SK.bg.withValues(alpha: 0.35)),
          Center(child: Container(width: 196, height: 196, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: SK.candle.withValues(alpha: 0.14))))),
          Center(child: Container(width: 160, height: 160, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: SK.candle.withValues(alpha: 0.2))))),
          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SizedBox(height: 6),
            Text('حان الآن موعد', style: SK.t(14, c: SK.candle)),
            Text('أذان $name', style: SK.t(30, w: FontWeight.w300, h: 1.25)),
            Text(line, style: SK.t(15, c: SK.text2, h: 1.3)),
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
        ])),
      ),
    ));
    await tester.runAsync(() async {
      for (final el in find.byType(Image).evaluate()) {
        await precacheImage((el.widget as Image).image, el);
      }
    });
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../docs/day/raw/$out'));
  }

  testWidgets('watch fajr adhan', (t) => shoot(t, 'fajr', 'الفجر', 'الصلاة خيرٌ من النوم', 'screen_watch_fajr.png'));
  testWidgets('watch maghrib adhan', (t) => shoot(t, 'maghrib', 'المغرب', '4:55 م', 'screen_watch_maghrib.png'));
  testWidgets('watch asr adhan', (t) => shoot(t, 'asr', 'العصر', '2:36 م', 'screen_watch_asr.png'));

  // the watch's home face (MainActivity · Home) counting down to fajr, for covers whose phone shows the
  // Today screen ~8½ hours before fajr (docs/day/raw/shot_today.png): both devices tell the same moment
  testWidgets('watch fajr home', (tester) async {
    tester.view.physicalSize = const Size(690, 690);
    tester.view.devicePixelRatio = 3;
    await tester.runAsync(() async {
      final l = FontLoader('Plex');
      for (final f in ['ExtraLight', 'Light', 'Regular', 'Medium', 'SemiBold']) {
        l.addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-$f.ttf'));
      }
      await l.load();
    });
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Material(color: SK.bg, child: Stack(fit: StackFit.expand, children: [
          _img('android/wear/src/main/res/drawable-nodpi/sky_fajr.jpg'),
          ColoredBox(color: SK.bg.withValues(alpha: 0.45)),
          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('الثلاثاء 1 ديسمبر', style: SK.t(14, c: SK.text2)),
            const SizedBox(height: 2),
            Text('الفجر', style: SK.t(19, c: SK.candle)),
            Text('4:59', style: SK.t(54, w: FontWeight.w200, h: 1.1)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), color: Colors.white.withValues(alpha: 0.1), border: Border.all(color: Colors.white.withValues(alpha: 0.16))),
              child: Text('بعد 8 س 32 د', style: SK.t(14.5, c: SK.text2)),
            ),
          ]),
        ])),
      ),
    ));
    await tester.runAsync(() async {
      for (final el in find.byType(Image).evaluate()) {
        await precacheImage((el.widget as Image).image, el);
      }
    });
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../docs/day/raw/screen_watch_fajr_home.png'));
  });
}
