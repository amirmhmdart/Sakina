import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sakina/data/adhkar.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/data/settings.dart';
import 'package:sakina/screens/about.dart';
import 'package:sakina/screens/adhan_voices.dart';
import 'package:sakina/screens/features.dart';
import 'package:sakina/screens/more.dart';
import 'package:sakina/screens/hisn.dart';
import 'package:sakina/screens/home.dart';
import 'package:sakina/screens/onboarding.dart';
import 'package:sakina/screens/profile.dart';
import 'package:sakina/screens/quran_reader.dart';
import 'package:sakina/screens/quran_screens.dart';
import 'package:sakina/screens/settings_screen.dart';
import 'package:sakina/theme.dart';

import 'notif_mock.dart';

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
  await f('AmiriQuran', ['AmiriQuran-Regular.ttf']);
  await f('Hafs', ['UthmanicHafs1Ver18.ttf']);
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

  final screens = <String, Widget Function()>{
    'a_welcome': () => const OnboardingFlow(),
    'b_today': () => const HomeShell(initial: 0),
    'c_quran': () => const HomeShell(initial: 1),
    'd_adhkar': () => const HomeShell(initial: 2),
    'e_qibla': () => const HomeShell(initial: 3),
    'f_more': () => const HomeShell(initial: 4),
    'g_profile': () => const ProfileScreen(),
    'h_voices': () => const AdhanVoicesScreen(),
    'i_surah': () => const SurahReader(n: 1),
    'j_dhikr': () => AdhkarReader(chapter: chapters[0]),
    'k_alerts': () => const AlertsSettings(),
    'l_calc': () => const CalcSettings(),
    'k2_notifytest': () => const NotifyPreviewScreen(),
    'm_mushaf': () => const MushafReader(page: 3),
    'n_araf': () => const SurahReader(n: 7),
    'o_dua': () => AdhkarReader(chapter: chapters[2]),
    'q_khatma': () => const KhatmaScreen(),
    'r_saved': () => const SavedAyatScreen(),
    's_duas': () => const DuaScreen(),
    'v_about': () => const AboutScreen(),
    't_done': () => KhatmaDoneScreen(plan: KhatmaPlan(days: 30, started: DateTime.now().subtract(const Duration(days: 26)), intent: 'لروح جدتي', completed: 2)),
    'w_notify': () => const PhoneNotifMock(),
    'u_khatm': () => AdhkarReader(chapter: chapters.firstWhere((c) => c.title == 'دعاء ختم القرآن')),
  };
  final sizes = {'L': const Size(412, 915), 'S': const Size(360, 740)};

  for (final sz in sizes.entries) {
    for (final s in screens.entries) {
      testWidgets('${s.key}_${sz.key}', (tester) async {
        final tallShots = {'w_notify': 2050.0, 'a_welcome': 915.0};
        tester.view.physicalSize = (tallShots.containsKey(s.key) && sz.key == 'L' ? Size(412, tallShots[s.key]!) : sz.value) * 2;
        tester.view.devicePixelRatio = 2;
        await tester.runAsync(_fonts);
        await tester.runAsync(() async {
          await ReadMark.save(7, 24);
          if (await KhatmaPlan.load() == null) {
            final n = DateTime.now();
            final k = KhatmaPlan(days: 30, started: n.subtract(const Duration(days: 4)), dayKey: '${n.year}-${n.month}-${n.day}', dayStartPage: 147, dayTarget: 16, intent: 'لروح جدتي', streak: 5, completed: 1, history: [{'at': n.subtract(const Duration(days: 40)).millisecondsSinceEpoch, 'days': 29, 'intent': 'لوالديّ'}]);
            await k.save();
          }
          Settings.I.ayahBookmarks.addAll({'2:255', '7:23', '18:10'});
        });
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: SK.theme(),
          builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
          home: s.value(),
        ));
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(() async {
            for (final e in find.byType(Image).evaluate()) {
              try {
                await precacheImage((e.widget as Image).image, e);
              } catch (_) {}
            }
            await Future<void>.delayed(const Duration(milliseconds: 150));
          });
          await tester.pump(const Duration(milliseconds: 300));
        }
        tester.takeException();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_${sz.key}.png'));
        // Settings: the new sections further down (adhan volume, reminders, quiet hours)
        if (sz.key == 'L' && s.key == 'k_alerts') {
          for (var k = 1; k <= 4; k++) {
            await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
            for (var i = 0; i < 3; i++) {
              await tester.pump(const Duration(milliseconds: 300));
            }
            tester.takeException();
            await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_part${k}_${sz.key}.png'));
          }
        }
        // Reader states: mid-scroll (bars hidden) and with an ayah tapped (action bar).
        if (sz.key == 'L' && (s.key == 'n_araf' || s.key == 'm_mushaf')) {
          await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
          for (var i = 0; i < 3; i++) {
            await tester.pump(const Duration(milliseconds: 300));
          }
          tester.takeException();
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_scrolled_${sz.key}.png'));
          await tester.tapAt(const Offset(206, 470));
          for (var i = 0; i < 3; i++) {
            await tester.pump(const Duration(milliseconds: 300));
          }
          tester.takeException();
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_tapped_${sz.key}.png'));
          if (s.key == 'n_araf') {
            await tester.tap(find.text('القارئ').first);
            for (var i = 0; i < 4; i++) {
              await tester.pump(const Duration(milliseconds: 300));
            }
            tester.takeException();
            await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_reciters_${sz.key}.png'));
          }
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
        tester.takeException();
      });
    }
  }
}