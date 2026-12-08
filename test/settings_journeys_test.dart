import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/data/prayer.dart';
import 'package:sakina/data/prayer_reflections.dart';
import 'package:sakina/data/settings.dart';
import 'package:sakina/screens/about.dart';
import 'package:sakina/screens/more.dart';
import 'package:sakina/screens/settings_screen.dart';
import 'package:sakina/screens/today.dart';
import 'package:sakina/screens/whats_new.dart';
import 'package:sakina/services/notify.dart';
import 'package:sakina/services/updates.dart';
import 'package:sakina/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _mount(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(360, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: SK.theme(),
      builder: (_, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: Scaffold(body: page),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final plex = FontLoader('Plex');
    for (final weight in ['Regular', 'Medium', 'SemiBold']) {
      plex.addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'));
    }
    await plex.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Settings.I.load();
  });

  testWidgets(
    'More exposes Settings first and leads to the separate settings pages',
    (tester) async {
      await _mount(tester, const MoreTab());
      await _tap(tester, find.text('الإعدادات').first);
      await _tap(tester, find.text('الأذان').first);
      await _tap(tester, find.text('لكل صلاة'));
      expect(find.text('صوت أذان الفجر'), findsOneWidget);
      await _tap(tester, find.text('صوت أذان الفجر'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('settings recognizes Arabic search aliases and opens release history', (tester) async {
    await _mount(tester, const SettingsHome());
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, 'الأذان الشَّعراوي');
    await tester.pump();
    expect(find.text('الأذان والصوت'), findsOneWidget);
    await tester.enterText(field, '');
    await tester.pump();
    await _tap(tester, find.text('الجديد في سكينة'));
    expect(find.text('تفاصيل آخر ٣ إصدارات'), findsOneWidget);
    expect(find.textContaining('اللي قبلها'), findsOneWidget);
  });

  test('post-adhan dua starts disabled and can be enabled', () async {
    expect(Settings.I.playPostAdhanDua, isFalse);
    Settings.I.postAdhanDuaMode = 0;
    await Settings.I.save();
    await Settings.I.load();
    expect(Settings.I.postAdhanDuaMode, 0);
    expect(Settings.I.playPostAdhanDua, isTrue);
  });

  testWidgets('watch previews are circular and change on swipe', (tester) async {
    await _mount(tester, const WatchOverview());
    final pages = find.byType(PageView);
    await tester.ensureVisible(pages);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.ancestor(of: pages, matching: find.byType(ClipOval)), findsOneWidget);
    expect(find.text('الصلاة على معصمك'), findsOneWidget);
    await tester.drag(pages, const Offset(220, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('القرآن ومتابعة القراءة'), findsOneWidget);
  });

  testWidgets('Today opens adhan diagnosis directly', (tester) async {
    await _mount(tester, TodayTab(onGo: (_) {}));
    await _tap(tester, find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'حالة الأذان القادم'));
    expect(find.text('اختبر أذان الموبايل والشاشة مقفولة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'appearance and evening reminders have separate direct destinations',
    (tester) async {
      await _mount(tester, const SettingsHome());
      await _tap(tester, find.text('المظهر'));
      expect(find.text('تعتيم الخلفية'), findsOneWidget);
      expect(find.text('تحدّي الفجر'), findsNothing);
      Navigator.of(tester.element(find.text('تعتيم الخلفية'))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await _tap(tester, find.text('الإشعارات'));
      expect(find.text('أذكار المساء'), findsOneWidget);
      expect(find.text('هدف 10 صلوات في الورد'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a first-launch card opens its actual destination and is marked seen',
    (tester) async {
      await _mount(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => greetUpdates(context, (_) {}),
            child: const Text('ابدأ'),
          ),
        ),
      );
      await _tap(tester, find.text('ابدأ'));
      expect(find.textContaining('الجديد في سكينة'), findsOneWidget);
      await _tap(tester, find.text('الصوت والتحكم').first);
      expect(find.byType(AlertsSettings), findsOneWidget);
      expect(await Updates.firstRunOfVersion(), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  test('retired adhan recordings fall back without changing prayer alert mode', () async {
    SharedPreferences.setMockInitialValues({
      'sakina.settings.v1': '{"voice2":"adhan_hassan_ii","fajrVoice2":"adhan_muhammad_jazi_abdullah","alerts":{"asr":{"v":"adhan_hassan_ii","mode":2}}}',
    });
    final settings = Settings.I;
    final originalAlerts = settings.alerts;
    addTearDown(() => settings.alerts = originalAlerts);
    await settings.load();
    expect(settings.adhanVoice, 'adhan_alafasy');
    expect(settings.fajrVoice, 'fajr_makkah');
    expect(settings.alerts['asr']!.voice, isNull);
    expect(settings.alerts['asr']!.mode, 2);
  });

  test('file adoption sets full adhan globally and preserves other prayers on overrides', () {
    final settings = Settings.I;
    settings.alerts['fajr']!.mode = 2;
    settings.alerts['asr']!.voice = 'adhan_egypt';
    settings.customVoices.add(CustomVoice('my_test', 'test', '/private/adhan.mp3'));
    settings.useFullAdhan('my_test');
    for (final prayer in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) {
      expect(settings.alerts[prayer.name]!.mode, 3);
      expect(settings.alerts[prayer.name]!.voice, isNull);
      expect(Notify.soundFor(settings.adhanVoiceFor(prayer)), 'file:/private/adhan.mp3');
    }
    settings.useFullAdhan('adhan_makkah', prayer: Prayer.asr);
    expect(settings.adhanVoiceFor(Prayer.asr), 'adhan_makkah');
    expect(settings.adhanVoiceFor(Prayer.fajr), 'my_test');
  });

  test('past prayer edits survive reload without changing today', () async {
    final settings = Settings.I;
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final priorTotal = settings.totalPrayed;
    final today = settings.prayedOn('isha', now);

    settings.markPrayed('isha', true, date: yesterday);
    await settings.reload();
    expect(settings.prayedOn('isha', yesterday), isTrue);
    expect(settings.prayedOn('isha', now), today);
    expect(settings.totalPrayed, priorTotal + 1);

    settings.markPrayed('isha', false, date: yesterday);
    await settings.reload();
    expect(settings.prayedOn('isha', yesterday), isFalse);
    expect(settings.totalPrayed, priorTotal);
  });

  test('reading streak stays active through today and resets after a missed day', () {
    const days = {'2026-12-05', '2026-12-06', '2026-12-07'};
    expect(Settings.readingStreak(days, DateTime(2026, 12, 8))['count'], 3);
    expect(Settings.readingStreak(days, DateTime(2026, 12, 9))['count'], 0);
  });

  test('Duha uses the sunrise and Dhuhr margins and rejects inverted windows', () {
    final sunrise = DateTime(2026, 12, 8, 6, 30);
    expect(Duha.window({
      Prayer.sunrise: sunrise,
      Prayer.dhuhr: DateTime(2026, 12, 8, 12),
    }), (DateTime(2026, 12, 8, 6, 55), DateTime(2026, 12, 8, 11, 55)));
    expect(Duha.window({
      Prayer.sunrise: sunrise,
      Prayer.dhuhr: DateTime(2026, 12, 8, 6, 55),
    }), isNull);
  });

  test('Fajr wake time supports both anchors inside the prayer window', () {
    final fajr = DateTime(2026, 12, 6, 5);
    final sunrise = DateTime(2026, 12, 6, 6, 30);
    expect(fajrWakeTime(fajr, sunrise, 20, beforeSunrise: true), DateTime(2026, 12, 6, 6, 10));
    expect(fajrWakeTime(fajr, sunrise, 60, beforeSunrise: false), DateTime(2026, 12, 6, 6));
    expect(fajrWakeTime(fajr, sunrise, 90, beforeSunrise: false), isNull);
    expect(fajrWakeTime(fajr, sunrise, 100, beforeSunrise: true), isNull);
    expect(fajrWakeTime(fajr, sunrise, 0, beforeSunrise: true), isNull);
    expect(fajrWakeTime(fajr, sunrise, 20, beforeSunrise: false, beforeAdhan: true), DateTime(2026, 12, 6, 4, 40));
  });

  test('prayer reflections rotate by civil day and the adhan item uses the same entry', () {
    final first = DateTime(2026, 12, 6, 5);
    final later = DateTime(2026, 12, 6, 21);
    final tomorrow = DateTime(2026, 12, 7);
    for (final prayer in Prayer.values.where((p) => p != Prayer.sunrise)) {
      final reflection = prayerReflectionFor(prayer, first)!;
      expect(prayerReflectionFor(prayer, later), reflection);
      expect(prayerReflectionFor(prayer, tomorrow), isNot(reflection));
      expect(
        Notify.adhanItem(
          first,
          prayer.name,
          'الأذان',
          'الوقت',
          'adhan_alafasy',
        )['reflection'],
        startsWith(reflection.text),
      );
    }
    expect(prayerReflectionFor(Prayer.sunrise, first), isNull);
  });
}
