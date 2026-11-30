// The living sky on the five tabs at different times of day: `flutter test test/sky_test.dart --update-goldens`,
// then look at test/shots/sky/. The sheet must start at the same pixel on every tab.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sakina/data/prayer.dart';
import 'package:sakina/data/settings.dart';
import 'package:sakina/screens/home.dart';
import 'package:sakina/theme.dart';
import 'package:sakina/widgets/live_sky.dart';

Future<void> _fonts() async {
  Future<void> f(String fam, List<String> files) async {
    final l = FontLoader(fam);
    for (final p in files) {
      l.addFont(rootBundle.load('assets/fonts/$p'));
    }
    await l.load();
  }
  await f('Plex', ['IBMPlexSansArabic-ExtraLight.ttf', 'IBMPlexSansArabic-Light.ttf', 'IBMPlexSansArabic-Regular.ttf', 'IBMPlexSansArabic-Medium.ttf', 'IBMPlexSansArabic-SemiBold.ttf']);
  await f('Naskh', ['NotoNaskhArabic.ttf']);
  await f('UthmanTN', ['UthmanTN1-Ver10.otf', 'UthmanTN1B-Ver10.otf']);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Settings.I.load();
    Settings.I.onboarded = true;
    Settings.I.city = 'البدرشين';
    Settings.I.lat = 29.852;
    Settings.I.lng = 31.277;
    const ch = ['dev.fluttercommunity.plus/sensors/method', 'dev.fluttercommunity.plus/sensors/accelerometer', 'hemanthraj/flutter_compass', 'sakina/files', 'sakina/adhan', 'sakina/wear'];
    for (final c in ch) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (_) async => null);
    }
  });

  final day = DateTime(2026, 11, 28);
  final t = PrayerEngine.forDate(day).times;
  final moments = <String, DateTime Function()>{
    '1_night': () => DateTime(2026, 11, 28, 23, 40),
    '2_fajr': () => t[Prayer.fajr]!.add(const Duration(minutes: 25)),
    '3_sunrise': () => t[Prayer.sunrise]!.add(const Duration(minutes: 14)),
    '4_dhuhr': () => t[Prayer.dhuhr]!.add(const Duration(minutes: 40)),
    '5_asr': () => t[Prayer.asr]!.add(const Duration(minutes: 30)),
    '6_maghrib': () => t[Prayer.maghrib]!.add(const Duration(minutes: 2)),
  };
  for (final m in moments.entries) {
    for (var tab = 0; tab < 5; tab++) {
      testWidgets('${m.key}_$tab', (tester) async {
        Sky.now = m.value;
        tester.view.physicalSize = const Size(412, 915) * 2;
        tester.view.devicePixelRatio = 2;
        await tester.runAsync(_fonts);
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: SK.theme(),
          builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
          home: HomeShell(initial: tab),
        ));
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(() async {
            for (final e in find.byType(Image).evaluate()) {
              try {
                await precacheImage((e.widget as Image).image, e);
              } catch (_) {}
            }
            await Future<void>.delayed(const Duration(milliseconds: 120));
          });
          await tester.pump(const Duration(milliseconds: 300));
        }
        tester.takeException();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/sky/${m.key}_$tab.png'));
      });
    }
  }
}
