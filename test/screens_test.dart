import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sakina/data/adhkar.dart';
import 'package:sakina/data/prayer.dart';
import 'package:sakina/screens/today.dart' show TodayTab;
import 'package:sakina/data/quran.dart';
import 'package:sakina/data/settings.dart';
import 'package:sakina/screens/about.dart';
import 'package:sakina/screens/adhan_screen.dart';
import 'package:sakina/screens/place_picker.dart';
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
import 'package:sakina/screens/tour.dart';
import 'package:sakina/theme.dart';
import 'package:sakina/services/updates.dart';
import 'package:sakina/widgets/backdrop.dart';
import 'package:sakina/widgets/live_sky.dart';
import 'package:sakina/widgets/sky_scenes.dart';

import 'package:sakina/data/mushaf.dart';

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
  await f('UthmanTN', ['UthmanTN1-Ver10.otf', 'UthmanTN1B-Ver10.otf']);
  // the printed mushaf's page fonts used by the previews (downloaded once into test/qcf)
  await Mushaf.index();
  await (FontLoader('QCF1')..addFont(rootBundle.load('assets/quran/qcf_p1.ttf'))).load();
  Mushaf.ready.add(1);
  for (final p in [2, 3, 50, 418, 458, 604]) {
    final file = File('test/qcf/p$p.ttf');
    if (file.existsSync()) {
      await (FontLoader('QCF$p')..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())))).load();
      Mushaf.ready.add(p);
    }
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Settings.I.load();
    await Updates.markSeen();
    Settings.I.onboarded = true;
    Settings.I.tourSeen = true;
    // SKY=<n>: render every screen under one sky (to see the app's colours follow it)
    GlassLook.style = int.tryParse(Platform.environment['GLASS'] ?? '') ?? 4;
    // DIM=0.35: «تعتيم الخلفية», for marketing shots where every word must read
    final dimEnv = double.tryParse(Platform.environment['DIM'] ?? '');
    if (dimEnv != null) Settings.I.dim = dimEnv;
    final forced = int.tryParse(Platform.environment['SKY'] ?? '');
    if (forced != null) {
      Settings.I.skyScene = forced;
      Sky.scene.value = forced;
    }
    Settings.I.city = 'البدرشين';
    Settings.I.lat = 29.852;
    Settings.I.lng = 31.277;
    const ch = ['dev.fluttercommunity.plus/sensors/method', 'dev.fluttercommunity.plus/sensors/accelerometer', 'hemanthraj/flutter_compass', 'sakina/files', 'sakina/adhan', 'sakina/wear', 'sakina/geo', 'xyz.luan/audioplayers', 'xyz.luan/audioplayers.global', 'xyz.luan/audioplayers.global/events'];
    for (final c in ch) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (_) async => null);
    }
    // the readers look for downloaded recitations in app storage
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => Directory.systemTemp.path);
  });

  final screens = <String, Widget Function()>{
    'a_welcome': () => const OnboardingFlow(),
    'x_adhan': () => const AdhanScreen(prayer: 'maghrib'),
    'b_today': () {
      if (Platform.environment['SKY'] == null) {
        Settings.I.skyScene = 0;
        Sky.scene.value = SkyScene.current();
      }
      return const HomeShell(initial: 0);
    },
    // five minutes before dhuhr: «وقت نهي» under the countdown, and the sunrise bell on
    'b_today_nahy': () {
      final d = PrayerEngine.forDate(DateTime.now()).times[Prayer.dhuhr]!;
      TodayTab.clock = () => d.subtract(const Duration(minutes: 5));
      Settings.I.sunriseAlert = true;
      return const HomeShell(initial: 0);
    },
    'c_quran': () {
      TodayTab.clock = DateTime.now;
      Settings.I.sunriseAlert = false;
      return const HomeShell(initial: 1);
    },
    'd_adhkar': () => const HomeShell(initial: 2),
    'e_qibla': () => const HomeShell(initial: 3),
    'f_more': () => const HomeShell(initial: 4),
    'g_profile': () => const ProfileScreen(),
    'h_voices': () => const AdhanVoicesScreen(),
    'i_surah': () => const MushafReader(page: 1),
    'j_dhikr': () {
      Settings.I.adhkarDayLight = Settings.I.adhkarNightDark = false;
      Settings.I..dhikrSize = 26..dhikrBold = false..dhikrLine = 2.0..showVirtue = true;
      return AdhkarReader(chapter: chapters[0]);
    },
    // a dhikr with its virtue (the hadith on it) under it
    'j_dhikr_virtue': () {
      final c = chapters.firstWhere((c) => c.title == 'أذكار الصباح');
      return AdhkarReader(chapter: c, start: c.items.indexWhere((d) => d.virtue != null && d.text.length < 200));
    },
    // «Aa»: larger and bold, airy lines
    'j_dhikr_bold': () {
      Settings.I..dhikrSize = 32..dhikrBold = true..dhikrLine = 2.4;
      final c = chapters.firstWhere((c) => c.title == 'أذكار الصباح');
      return AdhkarReader(chapter: c, start: c.items.indexWhere((d) => d.virtue != null && d.text.length < 200));
    },
    // the «Aa» sheet itself, open over the reader
    'j_dhikr_style': () {
      Settings.I..dhikrSize = 26..dhikrBold = false..dhikrLine = 2.0;
      return AdhkarReader(chapter: chapters.firstWhere((c) => c.title == 'أذكار الصباح'));
    },
    'j_dhikr_day': () {
      Settings.I.adhkarDayLight = true;
      return AdhkarReader(chapter: chapters.firstWhere((c) => c.title == 'أذكار الصباح'));
    },
    'j_dhikr_night': () {
      Settings.I.adhkarNightDark = true;
      return AdhkarReader(chapter: chapters.firstWhere((c) => c.title == 'أذكار المساء'));
    },
    'z_customize': () => const CustomizeSettings(),
    'y_tour': () => const TourScreen(),
    'k_alerts': () => const AlertsSettings(section: AdhanSection.sound),
    'k_settings_home': () => const SettingsHome(),
    'k_adhan_overview': () => const AlertsSettings(),
    'k_adhan_diagnosis': () => const AlertsSettings(section: AdhanSection.diagnosis),
    'l_calc': () => const CalcSettings(),
    'k2_notifytest': () => const NotifyPreviewScreen(),
    'n_falaq_qcf': () => const MushafReader(page: 604),
    'm_p418': () => const MushafReader(page: 418),
    'm_p002': () => const MushafReader(page: 2),
    'm_p001': () => const MushafReader(page: 1),
    'j_tasbih': () => const TasbihScreen(),
    'j_tasbih_mine': () {
      Settings.I.tasbihMine = [
        {'t': 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ', 'n': 100},
      ];
      return const TasbihScreen();
    },
    'o_ruqyah': () => AdhkarReader(chapter: chapters.firstWhere((c) => c.title == 'الرقية الشرعية')),
    'm_mushaf_vertical': () {
      Settings.I.mushafLight = false;
      Settings.I.mushafVertical = true;
      return const MushafReader(page: 3);
    },
    'm_mushaf': () {
      Settings.I.mushafLight = false;
      Settings.I.mushafVertical = false;
      return const MushafReader(page: 3);
    },
    'm_mushaf_day': () {
      Settings.I.mushafLight = true;
      return const MushafReader(page: 50);
    },
    'n_araf': () => const MushafReader(page: 151),
    'o_dua': () => AdhkarReader(chapter: chapters[2]),
    'q_khatma': () => const KhatmaScreen(),
    'r_saved': () => const SavedAyatScreen(),
    's_duas': () => const DuaScreen(),
    'v_about': () => const AboutScreen(),
    't_done': () => KhatmaDoneScreen(plan: KhatmaPlan(days: 30, started: DateTime.now().subtract(const Duration(days: 26)), intent: 'لروح جدتي', completed: 2)),
    'w_notify': () => const PhoneNotifMock(),
    'u_khatm': () => AdhkarReader(chapter: chapters.firstWhere((c) => c.title == 'دعاء ختم القرآن')),
    // «السما»: every scene on Today
    for (var i = 1; i < SkyScene.all.length; i++)
      'sky_${i.toString().padLeft(2, '0')}': () {
        Settings.I.skyScene = i;
        Sky.scene.value = i;
        return const HomeShell(initial: 0);
      },
    // «مكانك»: the place picker (browse, then a search and a governorate)
    'p_place': () => const Scaffold(backgroundColor: Color(0xFF160C24), body: SafeArea(child: PlacePicker())),
    // the alerts with «قبل الأذان» on, so Sakina's bell row shows (last: it changes the alerts)
    'k_alerts_bell': () {
      for (final p in ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']) {
        Settings.I.alerts[p]!.preMinutes = 10;
      }
      return const AlertsSettings(section: AdhanSection.prayers);
    },
  };
  // SIZES=P (with DPR=3): Google Play's phone screenshots, 1080×1920 (9:16; Play takes at most 2:1)
  final sizes = Platform.environment['SIZES'] == 'P' ? {'P': const Size(360, 640)} : {'L': const Size(412, 915), 'S': const Size(360, 740)};

  for (final sz in sizes.entries) {
    for (final s in screens.entries) {
      testWidgets('${s.key}_${sz.key}', (tester) async {
        final tallShots = {'w_notify': 2050.0, 'a_welcome': 915.0};
        // DPR=3 for sharper marketing shots
        final dpr = double.tryParse(Platform.environment['DPR'] ?? '') ?? 2;
        tester.view.physicalSize = (tallShots.containsKey(s.key) && sz.key == 'L' ? Size(412, tallShots[s.key]!) : sz.value) * dpr;
        tester.view.devicePixelRatio = dpr;
        // a real phone: status bar on top, the system's navigation bar at the bottom (the safe zones)
        tester.view.padding = const FakeViewPadding(top: 56, bottom: 96);
        tester.view.viewPadding = const FakeViewPadding(top: 56, bottom: 96);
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
        // the mushaf page settles its text size over a few frames
        if (s.key.startsWith('m_')) {
          for (var i = 0; i < 14; i++) {
            await tester.pump(const Duration(milliseconds: 50));
          }
        }
        tester.takeException();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_${sz.key}.png'));
        if (s.key == 'p_place' && sz.key == 'L') {
          await tester.tap(find.text('القاهرة').first);
          await tester.pump(const Duration(milliseconds: 400));
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_gov_${sz.key}.png'));
          await tester.enterText(find.byType(TextField), 'المعا');
          await tester.pump(const Duration(milliseconds: 400));
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_search_${sz.key}.png'));
          await tester.enterText(find.byType(TextField), 'جده');
          await tester.pump(const Duration(milliseconds: 400));
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_search2_${sz.key}.png'));
        }
        if (s.key == 'j_dhikr_style') {
          await tester.tap(find.text('Aa'));
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 300));
          }
          tester.takeException();
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_open_${sz.key}.png'));
        }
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
        // the vertical mushaf half-way between two pages, so the stream shows
        if (s.key == 'm_mushaf_vertical') {
          final h = tester.view.physicalSize.height / tester.view.devicePixelRatio;
          await tester.drag(find.byType(PageView).first, Offset(0, -h * 0.45));
          for (var i = 0; i < 3; i++) {
            await tester.pump(const Duration(milliseconds: 300));
          }
          tester.takeException();
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_between_${sz.key}.png'));
        }
        // your own dhikr in the tasbih, picked: it counts in its own round
        if (s.key == 'j_tasbih_mine') {
          await tester.dragUntilVisible(find.textContaining('وَبِحَمْدِهِ'), find.byType(ListView).first, const Offset(200, 0));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(find.textContaining('وَبِحَمْدِهِ').first);
          for (var i = 0; i < 3; i++) {
            await tester.pump(const Duration(milliseconds: 300));
          }
          for (var i = 0; i < 7; i++) {
            await tester.tapAt(Offset(sz.value.width / 2, sz.value.height * 0.6));
            await tester.pump(const Duration(milliseconds: 100));
          }
          await tester.pump(const Duration(milliseconds: 400));
          tester.takeException();
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${s.key}_picked_${sz.key}.png'));
        }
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
